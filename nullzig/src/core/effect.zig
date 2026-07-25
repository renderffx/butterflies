const std = @import("std");
const testing = std.testing;

pub const EffectId = u32;
const MAX_EFFECTS: u32 = 2048;
const MAX_DEPS: u16 = 32;
const CACHE_LINE: usize = 64;
const BENCH_ITERS = 8;

pub const EffectState = enum(u8) { clean, dirty, disposed };

pub const Dep = packed struct {
    signal_id: u32,
    version: u64,
};

pub const Effect = struct {
    id: EffectId,
    state: EffectState = .clean,
    deps: [MAX_DEPS]Dep align(CACHE_LINE) = undefined,
    dep_count: u16 = 0,
    on_dispose: ?*const fn (EffectId) void = null,
};

const MAX_SIGNALS: u32 = 256;
const MAX_EFFECTS_PER_SIGNAL: u32 = 16;

const SignalEffects = struct {
    effect_ids: [MAX_EFFECTS_PER_SIGNAL]EffectId = undefined,
    count: u32 = 0,
};

pub const EffectSystem = struct {
    const Self = @This();

    effects: [MAX_EFFECTS]Effect align(CACHE_LINE) = undefined,
    count: u16 = 0,
    schedule_buf: [MAX_EFFECTS]EffectId align(CACHE_LINE) = undefined,
    schedule_count: u16 = 0,

    signal_effects: [MAX_SIGNALS]SignalEffects align(CACHE_LINE) = undefined,

    pub fn init() Self {
        var self = Self{
            .effects = undefined,
            .count = 0,
            .schedule_buf = undefined,
            .schedule_count = 0,
            .signal_effects = undefined,
        };
        var i: u32 = 0;
        while (i < MAX_EFFECTS) : (i += 1) {
            self.effects[i] = Effect{ .id = i };
        }
        return self;
    }

    pub fn initPtr(self: *Self) void {
        self.count = 0;
        self.schedule_count = 0;
        @memset(&self.signal_effects, .{});
        var i: u32 = 0;
        while (i < MAX_EFFECTS) : (i += 1) {
            self.effects[i] = Effect{ .id = i };
        }
    }

    pub fn create(self: *Self) EffectId {
        if (self.count >= MAX_EFFECTS) return std.math.maxInt(EffectId);
        const id = self.count;
        self.effects[id] = Effect{ .id = id };
        self.count += 1;
        return id;
    }

    pub fn dispose(self: *Self, id: EffectId) void {
        if (id >= self.count) return;
        const e = &self.effects[id];
        if (e.state == .disposed) return;
        if (e.on_dispose) |fnPtr| fnPtr(id);
        var d: u16 = 0;
        while (d < e.dep_count) : (d += 1) {
            const sig_id = e.deps[d].signal_id;
            if (sig_id < MAX_SIGNALS) {
                const se = &self.signal_effects[sig_id];
                var j: u32 = 0;
                while (j < se.count) : (j += 1) {
                    if (se.effect_ids[j] == id) {
                        se.count -= 1;
                        se.effect_ids[j] = se.effect_ids[se.count];
                        break;
                    }
                }
            }
        }
        e.state = .disposed;
        e.dep_count = 0;
    }

    pub fn track(self: *Self, eff_id: EffectId, sig_id: u32, ver: u64) void {
        if (eff_id >= self.count) return;
        const e = &self.effects[eff_id];
        if (e.state == .disposed) return;
        var d: u16 = 0;
        while (d < e.dep_count) : (d += 1) {
            if (e.deps[d].signal_id == sig_id) {
                e.deps[d].version = ver;
                return;
            }
        }
        if (e.dep_count >= MAX_DEPS) return;
        e.deps[e.dep_count] = .{ .signal_id = sig_id, .version = ver };
        e.dep_count += 1;

        if (sig_id < MAX_SIGNALS) {
            const se = &self.signal_effects[sig_id];
            if (se.count < MAX_EFFECTS_PER_SIGNAL) {
                se.effect_ids[se.count] = eff_id;
                se.count += 1;
            }
        }
    }

    pub inline fn notify(self: *Self, sig_id: u32, ver: u64) void {
        if (self.count == 0) return;
        if (sig_id < MAX_SIGNALS) {
            const se = &self.signal_effects[sig_id];
            var i: u32 = 0;
            while (i < se.count) : (i += 1) {
                const eff_id = se.effect_ids[i];
                if (eff_id >= self.count) continue;
                const e = &self.effects[eff_id];
                if (e.state == .disposed) continue;

                var j: u16 = 0;
                while (j < e.dep_count) : (j += 1) {
                    if (e.deps[j].signal_id == sig_id and e.deps[j].version != ver) {
                        if (e.state != .dirty) {
                            e.state = .dirty;
                            if (self.schedule_count < MAX_EFFECTS) {
                                self.schedule_buf[self.schedule_count] = e.id;
                                self.schedule_count +|= 1;
                            }
                        }
                        break;
                    }
                }
            }
        } else {
            var i: u16 = 0;
            while (i < self.count) : (i += 1) {
                const e = &self.effects[i];
                if (e.state == .disposed or e.state == .dirty) continue;
                var j: u16 = 0;
                while (j < e.dep_count) : (j += 1) {
                    if (e.deps[j].signal_id == sig_id and e.deps[j].version != ver) {
                        e.state = .dirty;
                        if (self.schedule_count < MAX_EFFECTS) {
                            self.schedule_buf[self.schedule_count] = e.id;
                            self.schedule_count +|= 1;
                        }
                        break;
                    }
                }
            }
        }
    }

    pub fn flush(self: *Self) u16 {
        const n = self.schedule_count;
        if (n > 1) {
            insertionSortEffectIds(self.schedule_buf[0..n]);
        }
        var i: u16 = 0;
        while (i < n) : (i += 1) {
            self.effects[self.schedule_buf[i]].state = .clean;
        }
        self.schedule_count = 0;
        return n;
    }

    fn insertionSortEffectIds(buf: []EffectId) void {
        var i: u16 = 1;
        while (i < buf.len) : (i += 1) {
            const key = buf[i];
            var j = i;
            while (j > 0 and buf[j - 1] > key) : (j -= 1) {
                buf[j] = buf[j - 1];
            }
            buf[j] = key;
        }
    }

    pub fn state(self: *const Self, id: EffectId) EffectState {
        if (id >= MAX_EFFECTS or id >= self.count) return .disposed;
        return self.effects[id].state;
    }

    pub fn depCount(self: *const Self, id: EffectId) u16 {
        if (id >= MAX_EFFECTS or id >= self.count) return 0;
        return self.effects[id].dep_count;
    }
};

test "init" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    try testing.expectEqual(@as(u16, 0), sys.count);
}

test "create returns sequential ids" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    try testing.expectEqual(@as(EffectId, 0), sys.create());
    try testing.expectEqual(@as(EffectId, 1), sys.create());
    try testing.expectEqual(@as(EffectId, 2), sys.create());
    try testing.expectEqual(@as(u16, 3), sys.count);
}

test "effect starts clean" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    try testing.expectEqual(EffectState.clean, sys.state(id));
}

test "dispose marks disposed" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.dispose(id);
    try testing.expectEqual(EffectState.disposed, sys.state(id));
}

test "dispose calls callback" {
    const Ctx = struct {
        var count: u32 = 0;
    };
    Ctx.count = 0;
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.effects[id].on_dispose = struct {
        fn cb(_: EffectId) void {
            Ctx.count += 1;
        }
    }.cb;
    sys.dispose(id);
    try testing.expectEqual(@as(u32, 1), Ctx.count);
}

test "track records dependency" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 100, 42);
    try testing.expectEqual(@as(u16, 1), sys.depCount(id));
}

test "track multiple deps" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.track(id, 2, 5);
    sys.track(id, 3, 10);
    try testing.expectEqual(@as(u16, 3), sys.depCount(id));
}

test "track dedup same signal updates version" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.track(id, 1, 5);
    try testing.expectEqual(@as(u16, 1), sys.depCount(id));
}

test "track overflow capped" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    var i: u32 = 0;
    while (i < 200) : (i += 1) sys.track(id, i, 0);
    try testing.expectEqual(@as(u16, MAX_DEPS), sys.depCount(id));
}

test "notify marks dirty" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.notify(1, 1);
    try testing.expectEqual(EffectState.dirty, sys.state(id));
}

test "notify same version noop" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 5);
    sys.notify(1, 5);
    try testing.expectEqual(EffectState.clean, sys.state(id));
}

test "notify wrong signal_id noop" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.notify(99, 1);
    try testing.expectEqual(EffectState.clean, sys.state(id));
}

test "notify multiple effects" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id1 = sys.create();
    const id2 = sys.create();
    sys.track(id1, 1, 0);
    sys.track(id2, 1, 0);
    sys.notify(1, 1);
    try testing.expectEqual(EffectState.dirty, sys.state(id1));
    try testing.expectEqual(EffectState.dirty, sys.state(id2));
}

test "notify skips disposed" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.dispose(id);
    sys.notify(1, 1);
    try testing.expectEqual(EffectState.disposed, sys.state(id));
}

test "notify schedules" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.notify(1, 1);
    try testing.expectEqual(@as(u16, 1), sys.schedule_count);
}

test "flush clears" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.notify(1, 1);
    const n = sys.flush();
    try testing.expectEqual(@as(u16, 1), n);
    try testing.expectEqual(@as(u16, 0), sys.schedule_count);
}

test "flush marks clean" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    sys.notify(1, 1);
    _ = sys.flush();
    try testing.expectEqual(EffectState.clean, sys.state(id));
}

test "flush empty returns 0" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    try testing.expectEqual(@as(u16, 0), sys.flush());
}

test "integration: signal + effect" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 0, 0);
    sys.notify(0, 1);
    try testing.expectEqual(EffectState.dirty, sys.state(id));
    try testing.expectEqual(@as(u16, 1), sys.flush());
}

test "notify fallback for signal_id >= MAX_SIGNALS" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 300, 0);
    sys.notify(300, 1);
    try testing.expectEqual(EffectState.dirty, sys.state(id));
}

test "dispose cleans reverse index" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.track(id, 1, 0);
    try testing.expectEqual(@as(u32, 1), sys.signal_effects[1].count);
    sys.dispose(id);
    try testing.expectEqual(@as(u32, 0), sys.signal_effects[1].count);
}

test "perf: create+dispose 2K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var sys: EffectSystem = undefined;
        sys.initPtr();
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < MAX_EFFECTS) : (i += 1) {
            const id = sys.create();
            sys.track(id, i, 0);
            sys.dispose(id);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 50_000_000);
}

test "perf: notify 1K effects" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var sys: EffectSystem = undefined;
        sys.initPtr();
        var i: u32 = 0;
        while (i < 1000) : (i += 1) {
            const id = sys.create();
            sys.track(id, 1, 0);
        }
        var timer = try std.time.Timer.start();
        sys.notify(1, 1);
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        _ = sys.flush();
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 5_000_000);
}

test "perf: flush 1K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var sys: EffectSystem = undefined;
        sys.initPtr();
        var i: u32 = 0;
        while (i < 1000) : (i += 1) {
            const id = sys.create();
            sys.track(id, 1, 0);
        }
        sys.notify(1, 1);
        var timer = try std.time.Timer.start();
        _ = sys.flush();
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 5_000_000);
}

test "perf: notify 2K effects" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var sys: EffectSystem = undefined;
        sys.initPtr();
        var i: u32 = 0;
        while (i < MAX_EFFECTS) : (i += 1) {
            const id = sys.create();
            sys.track(id, @as(u32, i % 128), 0);
        }
        var timer = try std.time.Timer.start();
        var sig: u32 = 0;
        while (sig < 128) : (sig += 1) {
            sys.notify(sig, 1);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        _ = sys.flush();
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 50_000_000);
}

test "perf: track 32 deps x2K effects" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var sys: EffectSystem = undefined;
        sys.initPtr();
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < MAX_EFFECTS) : (i += 1) {
            const id = sys.create();
            comptime var d: u16 = 0;
            inline while (d < MAX_DEPS) : (d += 1) {
                sys.track(id, d, 0);
            }
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 500_000_000);
}

test "perf: mixed create/notify/flush cycle 2K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var sys: EffectSystem = undefined;
        sys.initPtr();
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < MAX_EFFECTS) : (i += 1) {
            const id = sys.create();
            sys.track(id, i % 64, 0);
            if (i % 32 == 0) {
                sys.notify(i % 64, 1);
                _ = sys.flush();
            }
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 200_000_000);
}

test "regression: track invalid effect id is no-op" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    sys.track(9999, 1, 0);
    sys.track(std.math.maxInt(EffectId), 1, 0);
    try testing.expectEqual(@as(u16, 0), sys.count);
}

test "regression: dispose invalid id is no-op" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    sys.dispose(9999);
    sys.dispose(std.math.maxInt(EffectId));
}

test "regression: state invalid id returns disposed" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    try testing.expectEqual(EffectState.disposed, sys.state(9999));
    try testing.expectEqual(EffectState.disposed, sys.state(std.math.maxInt(EffectId)));
}

test "regression: depCount invalid id returns 0" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    try testing.expectEqual(@as(u16, 0), sys.depCount(9999));
    try testing.expectEqual(@as(u16, 0), sys.depCount(std.math.maxInt(EffectId)));
}

test "regression: track after dispose is ignored" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.dispose(id);
    sys.track(id, 1, 0);
    try testing.expectEqual(@as(u16, 0), sys.depCount(id));
}

test "regression: dispose on already disposed is no-op" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    sys.dispose(id);
    sys.dispose(id);
    try testing.expectEqual(EffectState.disposed, sys.state(id));
}

test "regression: overflow cap on deps" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    const id = sys.create();
    var i: u32 = 0;
    while (i < 200) : (i += 1) {
        sys.track(id, i, 0);
    }
    try testing.expectEqual(MAX_DEPS, sys.depCount(id));
}

test "perf: notify 2K effects 100 iterations" {
    var sys: EffectSystem = undefined;
    sys.initPtr();
    var i: u32 = 0;
    while (i < MAX_EFFECTS) : (i += 1) {
        const id = sys.create();
        sys.track(id, 0, 0);
    }
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 100) : (j += 1) {
        sys.notify(0, @as(u64, j) + 1);
        _ = sys.flush();
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

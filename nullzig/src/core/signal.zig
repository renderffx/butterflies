const std = @import("std");
const testing = std.testing;

pub const SignalId = u32;
pub const SubscriberId = u32;
pub const MAX_SUBS: u16 = 64;
const CACHE_LINE: usize = 64;
const BENCH_ITERS = 8;

pub fn Signal(comptime T: type) type {
    return struct {
        const Self = @This();

        value: T align(CACHE_LINE),
        version: u64 align(CACHE_LINE) = 0,
        subs_bits: u64 align(CACHE_LINE) = 0,
        sub_count: u16 = 0,

        pub fn init(v: T) Self {
            return .{ .value = v };
        }

        pub inline fn get(self: *const Self) T {
            @branchHint(.likely);
            @prefetch(&self.value, .{ .cache = .data, .rw = .read, .locality = 3 });
            return self.value;
        }

        pub inline fn ver(self: *const Self) u64 {
            return self.version;
        }

        pub fn sub(self: *Self, id: SubscriberId) void {
            if (id >= 64) return;
            const bit = @as(u64, 1) << @intCast(id);
            if (self.subs_bits & bit != 0) return;
            self.subs_bits |= bit;
            self.sub_count += 1;
        }

        pub fn unsub(self: *Self, id: SubscriberId) void {
            if (id >= 64) return;
            const bit = @as(u64, 1) << @intCast(id);
            if (self.subs_bits & bit == 0) return;
            self.subs_bits &= ~bit;
            self.sub_count -= 1;
        }

        pub inline fn set(self: *Self, v: T) void {
            @branchHint(.likely);
            const changed = !std.meta.eql(self.value, v);
            self.value = v;
            if (changed) {
                self.version +%= 1;
            }
        }

        pub fn setAndNotify(self: *Self, v: T, ctx: anytype, comptime fnPtr: fn (@TypeOf(ctx), SubscriberId) void) void {
            const changed = !std.meta.eql(self.value, v);
            self.value = v;
            if (changed) {
                self.version +%= 1;
                self.forEach(ctx, fnPtr);
            }
        }

        pub inline fn has(self: *const Self, id: SubscriberId) bool {
            @branchHint(.likely);
            if (id >= 64) return false;
            return self.subs_bits & (@as(u64, 1) << @intCast(id)) != 0;
        }

        pub inline fn forEach(self: *const Self, ctx: anytype, comptime fnPtr: fn (@TypeOf(ctx), SubscriberId) void) void {
            var bits = self.subs_bits;
            while (bits != 0) {
                const id: SubscriberId = @intCast(@ctz(bits));
                fnPtr(ctx, id);
                bits &= bits -% 1;
            }
        }
    };
}

test "init and get" {
    var s = Signal(i32).init(42);
    try testing.expectEqual(@as(i32, 42), s.get());
}

test "set updates value" {
    var s = Signal(i32).init(0);
    s.set(100);
    try testing.expectEqual(@as(i32, 100), s.get());
}

test "version increments on change" {
    var s = Signal(u32).init(0);
    try testing.expectEqual(@as(u64, 0), s.ver());
    s.set(1);
    try testing.expectEqual(@as(u64, 1), s.ver());
    s.set(2);
    try testing.expectEqual(@as(u64, 2), s.ver());
}

test "version stays on same value" {
    var s = Signal(u32).init(5);
    const v0 = s.ver();
    s.set(5);
    try testing.expectEqual(v0, s.ver());
}

test "subscribe and unsubscribe" {
    var s = Signal(i32).init(0);
    s.sub(10);
    s.sub(20);
    s.sub(30);
    try testing.expect(s.has(10));
    try testing.expect(s.has(20));
    try testing.expect(s.has(30));
    try testing.expect(!s.has(99));
    s.unsub(20);
    try testing.expect(!s.has(20));
    try testing.expect(s.has(10));
    try testing.expect(s.has(30));
}

test "unsubscribe non-existent noop" {
    var s = Signal(i32).init(0);
    s.sub(1);
    s.unsub(999);
    try testing.expectEqual(@as(u16, 1), s.sub_count);
}

test "unsubscribe all" {
    var s = Signal(i32).init(0);
    s.sub(1);
    s.sub(2);
    s.sub(3);
    s.unsub(1);
    s.unsub(2);
    s.unsub(3);
    try testing.expectEqual(@as(u16, 0), s.sub_count);
}

test "overflow capped" {
    var s = Signal(i32).init(0);
    var i: u16 = 0;
    while (i < 70) : (i += 1) s.sub(i);
    try testing.expectEqual(@as(u16, MAX_SUBS), s.sub_count);
}

test "setAndNotify" {
    const Ctx = struct { count: u32 = 0 };
    var s = Signal(i32).init(0);
    var ctx = Ctx{};
    s.sub(1);
    s.sub(2);
    s.sub(3);
    s.setAndNotify(10, &ctx, struct {
        fn cb(c: *Ctx, _: SubscriberId) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 3), ctx.count);
    try testing.expectEqual(@as(i32, 10), s.get());
}

test "setAndNotify no change noop" {
    const Ctx = struct { count: u32 = 0 };
    var s = Signal(i32).init(42);
    var ctx = Ctx{};
    s.sub(1);
    s.setAndNotify(42, &ctx, struct {
        fn cb(c: *Ctx, _: SubscriberId) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 0), ctx.count);
}

test "forEach" {
    const Ctx = struct { sum: u32 = 0 };
    var s = Signal(i32).init(0);
    var ctx = Ctx{};
    s.sub(10);
    s.sub(20);
    s.sub(30);
    s.forEach(&ctx, struct {
        fn cb(c: *Ctx, id: SubscriberId) void {
            c.sum +|= id;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 60), ctx.sum);
}

test "types: bool" {
    var s = Signal(bool).init(false);
    try testing.expect(!s.get());
    s.set(true);
    try testing.expect(s.get());
}

test "types: f64" {
    var s = Signal(f64).init(3.14);
    try testing.expect(s.get() > 3.13 and s.get() < 3.15);
}

test "types: optional" {
    var s = Signal(?u32).init(null);
    try testing.expectEqual(@as(?u32, null), s.get());
    s.set(42);
    try testing.expectEqual(@as(?u32, 42), s.get());
}

test "edge: min/max int" {
    var s = Signal(i64).init(std.math.minInt(i64));
    try testing.expectEqual(std.math.minInt(i64), s.get());
    s.set(std.math.maxInt(i64));
    try testing.expectEqual(std.math.maxInt(i64), s.get());
}

test "edge: 1000 overwrites" {
    var s = Signal(i32).init(0);
    var i: i32 = 0;
    while (i < 1000) : (i += 1) s.set(i);
    try testing.expectEqual(@as(i32, 999), s.get());
    try testing.expectEqual(@as(u64, 999), s.ver());
}

test "edge: version wrap" {
    var s = Signal(u64).init(0);
    s.version = std.math.maxInt(u64);
    s.set(1);
    try testing.expectEqual(@as(u64, 0), s.ver());
}

test "size: Signal(u64) <= 1024" {
    try testing.expect(@sizeOf(Signal(u64)) <= 1024);
}

test "perf: 1M set+get" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var s = Signal(u64).init(0);
        var timer = try std.time.Timer.start();
        var i: u64 = 0;
        while (i < 1_000_000) : (i += 1) {
            s.set(i);
            _ = s.get();
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 50_000_000);
}

test "perf: 10K sub/unsub" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var s = Signal(i32).init(0);
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < 10_000) : (i += 1) {
            s.sub(i);
            s.unsub(i);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 20_000_000);
}

test "perf: version check 10M" {
    var min_ns: u64 = std.math.maxInt(u64);
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var s = Signal(u64).init(0);
        var dummy: u64 = 0;
        var timer = try std.time.Timer.start();
        var i: u64 = 0;
        while (i < 10_000_000) : (i += 1) {
            if (s.ver() != 0) dummy +|= 1;
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        std.mem.doNotOptimizeAway(dummy);
    }
    try testing.expect(min_ns < 200_000_000);
}

test "perf: forEach 64 subs x100K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var s = Signal(u32).init(0);
        var i: u16 = 0;
        while (i < MAX_SUBS) : (i += 1) s.sub(i);
        const Ctx = struct { dummy: u64 = 0 };
        var ctx = Ctx{};
        var timer = try std.time.Timer.start();
        var j: u32 = 0;
        while (j < 100_000) : (j += 1) {
            s.forEach(&ctx, struct {
                fn cb(c: *Ctx, id: SubscriberId) void {
                    c.dummy +|= id;
                }
            }.cb);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        std.mem.doNotOptimizeAway(ctx.dummy);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 200_000_000);
}

test "perf: setAndNotify 64 subs x100K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var s = Signal(u32).init(0);
        var i: u16 = 0;
        while (i < MAX_SUBS) : (i += 1) s.sub(i);
        const Ctx = struct { count: u32 = 0 };
        var ctx = Ctx{};
        var timer = try std.time.Timer.start();
        var j: u32 = 0;
        while (j < 100_000) : (j += 1) {
            s.setAndNotify(j, &ctx, struct {
                fn cb(c: *Ctx, _: SubscriberId) void {
                    c.count += 1;
                }
            }.cb);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 200_000_000);
}

test "perf: has 64 subs x1M" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var s = Signal(u32).init(0);
        var i: u16 = 0;
        while (i < MAX_SUBS) : (i += 1) s.sub(i);
        var found: u64 = 0;
        var timer = try std.time.Timer.start();
        var j: u32 = 0;
        while (j < 1_000_000) : (j += 1) {
            if (s.has(j % MAX_SUBS)) found +|= 1;
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        std.mem.doNotOptimizeAway(found);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 1_000_000_000);
}

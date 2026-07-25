const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub const DirtyState = enum(u8) { clean, pending, flushing };

pub const DirtyTracker = struct {
    const Self = @This();
    const MAX_ENTRIES: usize = 1 << 14;

    dirty_bits: [MAX_ENTRIES / 64]u64 align(CACHE_LINE) = [_]u64{0} ** (MAX_ENTRIES / 64),
    states: [MAX_ENTRIES]DirtyState = [_]DirtyState{.clean} ** MAX_ENTRIES,
    flush_queue: [MAX_ENTRIES]u32 = undefined,
    flush_count: u32 = 0,
    overall_dirty: bool = false,
    pending_count: u32 = 0,

    pub fn init() Self {
        return .{ .overall_dirty = false, .pending_count = 0 };
    }

    pub fn markDirty(self: *Self, id: u32) void {
        if (id >= MAX_ENTRIES) return;
        if (self.states[id] != .pending) {
            self.states[id] = .pending;
            self.pending_count +|= 1;
        }
        const word = id / 64;
        const bit: u64 = @as(u64, 1) << @intCast(id % 64);
        self.dirty_bits[word] |= bit;
        self.overall_dirty = true;
    }

    pub fn isDirty(self: *const Self, id: u32) bool {
        if (id >= MAX_ENTRIES) return false;
        return self.states[id] == .pending;
    }

    pub fn anyDirty(self: *const Self) bool {
        return self.overall_dirty;
    }

    pub fn collectDirty(self: *Self) u32 {
        self.flush_count = 0;
        var word_idx: u32 = 0;
        while (word_idx < MAX_ENTRIES / 64) : (word_idx += 1) {
            var word = self.dirty_bits[word_idx];
            while (word != 0) {
                const bit_pos: u6 = @intCast(@ctz(word));
                const id: u32 = word_idx * 64 + @as(u32, bit_pos);
                if (self.states[id] == .pending) {
                    self.flush_queue[self.flush_count] = id;
                    self.flush_count +|= 1;
                    self.states[id] = .flushing;
                }
                word &= word -% 1;
            }
        }
        return self.flush_count;
    }

    pub fn markClean(self: *Self, id: u32) void {
        if (id >= MAX_ENTRIES) return;
        if (self.states[id] != .clean) {
            self.states[id] = .clean;
            self.pending_count -|= 1;
            if (self.pending_count == 0) {
                self.overall_dirty = false;
            }
        }
        const word = id / 64;
        const bit: u64 = @as(u64, 1) << @intCast(id % 64);
        self.dirty_bits[word] &= ~bit;
    }

    pub fn resetAll(self: *Self) void {
        if (!self.overall_dirty and self.pending_count == 0 and self.flush_count == 0) return;
        @memset(&self.dirty_bits, 0);
        @memset(&self.states, .clean);
        self.flush_count = 0;
        self.overall_dirty = false;
        self.pending_count = 0;
    }

    pub fn flushQueue(self: *Self, ctx: anytype, comptime fnPtr: fn (@TypeOf(ctx), u32) void) u32 {
        const n = self.flush_count;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            const id = self.flush_queue[i];
            fnPtr(ctx, id);
            self.markClean(id);
        }
        self.flush_count = 0;
        return n;
    }
};

test "init" {
    var dt = DirtyTracker.init();
    try testing.expect(!dt.anyDirty());
}

test "mark and check" {
    var dt = DirtyTracker.init();
    dt.markDirty(100);
    try testing.expect(dt.isDirty(100));
    try testing.expect(!dt.isDirty(101));
    try testing.expect(dt.anyDirty());
}

test "markClean" {
    var dt = DirtyTracker.init();
    dt.markDirty(50);
    dt.markClean(50);
    try testing.expect(!dt.isDirty(50));
    try testing.expect(!dt.anyDirty());
}

test "collectDirty" {
    var dt = DirtyTracker.init();
    dt.markDirty(10);
    dt.markDirty(20);
    dt.markDirty(30);
    const n = dt.collectDirty();
    try testing.expectEqual(@as(u32, 3), n);
    try testing.expectEqual(@as(u32, 10), dt.flush_queue[0]);
    try testing.expectEqual(@as(u32, 20), dt.flush_queue[1]);
    try testing.expectEqual(@as(u32, 30), dt.flush_queue[2]);
}

test "flushQueue" {
    const Ctx = struct { count: u32 = 0 };
    var dt = DirtyTracker.init();
    var ctx = Ctx{};
    dt.markDirty(1);
    dt.markDirty(2);
    dt.markDirty(3);
    _ = dt.collectDirty();
    const n = dt.flushQueue(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 3), n);
    try testing.expectEqual(@as(u32, 3), ctx.count);
    try testing.expect(!dt.anyDirty());
}

test "bitwise operations across words" {
    var dt = DirtyTracker.init();
    dt.markDirty(0);
    dt.markDirty(63);
    dt.markDirty(64);
    dt.markDirty(127);
    try testing.expect(dt.anyDirty());
    try testing.expect(dt.dirty_bits[0] & 1 != 0);
    try testing.expect(dt.dirty_bits[0] & (@as(u64, 1) << 63) != 0);
    try testing.expect(dt.dirty_bits[1] & (@as(u64, 1) << 0) != 0);
}

test "resetAll" {
    var dt = DirtyTracker.init();
    dt.markDirty(100);
    dt.markDirty(200);
    dt.resetAll();
    try testing.expect(!dt.anyDirty());
    try testing.expect(!dt.isDirty(100));
}

test "mark idempotent" {
    var dt = DirtyTracker.init();
    dt.markDirty(42);
    dt.markDirty(42);
    dt.markDirty(42);
    try testing.expectEqual(@as(u32, 1), dt.pending_count);
    dt.markClean(42);
    try testing.expectEqual(@as(u32, 0), dt.pending_count);
    try testing.expect(!dt.anyDirty());
}

test "markClean idempotent" {
    var dt = DirtyTracker.init();
    dt.markClean(42);
    try testing.expectEqual(@as(u32, 0), dt.pending_count);
    try testing.expect(!dt.anyDirty());
}

test "boundary ids" {
    var dt = DirtyTracker.init();
    dt.markDirty(0);
    dt.markDirty(16383);
    try testing.expect(dt.isDirty(0));
    try testing.expect(dt.isDirty(16383));
    dt.markClean(0);
    dt.markClean(16383);
    try testing.expect(!dt.anyDirty());
}

test "out of range ignored" {
    var dt = DirtyTracker.init();
    dt.markDirty(16384);
    try testing.expect(!dt.anyDirty());
    dt.markClean(16384);
    try testing.expect(!dt.anyDirty());
}

test "perf: mark 16K dirty" {
    var dt = DirtyTracker.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 16384) : (i += 1) dt.markDirty(i);
    try testing.expect(timer.read() < 30_000_000);
}

test "perf: collectDirty 16K" {
    var dt = DirtyTracker.init();
    var i: u32 = 0;
    while (i < 16384) : (i += 1) dt.markDirty(i);
    var timer = try std.time.Timer.start();
    const n = dt.collectDirty();
    try testing.expect(timer.read() < 50_000_000);
    try testing.expectEqual(@as(u32, 16384), n);
}

test "perf: anyDirty check" {
    var dt = DirtyTracker.init();
    dt.markDirty(16383);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        _ = dt.anyDirty();
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: mark/clean cycle 100K" {
    var dt = DirtyTracker.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        dt.markDirty(i & 16383);
        dt.markClean(i & 16383);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
}

test "perf: resetAll 16K" {
    var dt = DirtyTracker.init();
    var i: u32 = 0;
    while (i < 16384) : (i += 1) dt.markDirty(i);
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 1000) : (j += 1) {
        dt.resetAll();
        dt.markDirty(0);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

test "perf: interleaved mark/collect 100 rounds" {
    var dt = DirtyTracker.init();
    var timer = try std.time.Timer.start();
    var round: u32 = 0;
    while (round < 100) : (round += 1) {
        var k: u32 = 0;
        while (k < 64) : (k += 1) {
            dt.markDirty(k);
        }
        _ = dt.collectDirty();
        dt.resetAll();
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 500_000_000);
}

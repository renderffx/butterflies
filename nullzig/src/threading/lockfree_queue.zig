const std = @import("std");
const testing = std.testing;
const CACHE_LINE: usize = 64;

/// Single-Producer Single-Consumer (SPSC) lock-free ring buffer.
/// NOT safe for multiple producers or multiple consumers simultaneously.
/// Uses cache-line alignment to prevent false sharing between head and tail.
/// Capacity is fixed at compile time (power of 2 minus 1 usable slots).
pub fn LockFreeQueue(comptime T: type) type {
    return LockFreeQueueCapacity(T, 1 << 14);
}

pub fn LockFreeQueueCapacity(comptime T: type, comptime capacity: u32) type {
    return struct {
        const Self = @This();
        const CAPACITY: u32 = capacity;

        buf: [CAPACITY]T align(CACHE_LINE) = undefined,
        head: std.atomic.Value(u32) = std.atomic.Value(u32).init(0),
        tail: std.atomic.Value(u32) = std.atomic.Value(u32).init(0),

        pub fn init() Self {
            return .{};
        }

        pub inline fn push(self: *Self, item: T) bool {
            const h = self.head.load(.acquire);
            const next = (h +% 1) % CAPACITY;
            const t = self.tail.load(.acquire);
            if (next == t) return false;
            self.buf[h] = item;
            self.head.store(next, .release);
            return true;
        }

        pub inline fn pop(self: *Self) ?T {
            const t = self.tail.load(.acquire);
            const h = self.head.load(.acquire);
            if (t == h) return null;
            const item = self.buf[t];
            self.tail.store((t +% 1) % CAPACITY, .release);
            return item;
        }

        pub fn count(self: *const Self) u32 {
            const h = self.head.load(.acquire);
            const t = self.tail.load(.acquire);
            if (h >= t) return h - t;
            return CAPACITY - t + h;
        }

        pub inline fn isEmpty(self: *const Self) bool {
            return self.head.load(.acquire) == self.tail.load(.acquire);
        }

        pub inline fn isFull(self: *const Self) bool {
            return (self.head.load(.acquire) +% 1) % CAPACITY == self.tail.load(.acquire);
        }
    };
}

test "init empty" {
    var q = LockFreeQueue(u32).init();
    try testing.expect(q.isEmpty());
    try testing.expect(!q.isFull());
    try testing.expectEqual(@as(u32, 0), q.count());
}

test "push and pop" {
    var q = LockFreeQueue(u32).init();
    try testing.expect(q.push(10));
    try testing.expect(q.push(20));
    try testing.expectEqual(@as(?u32, 10), q.pop());
    try testing.expectEqual(@as(?u32, 20), q.pop());
    try testing.expectEqual(@as(?u32, null), q.pop());
}

test "push when full returns false" {
    var q = LockFreeQueue(u32).init();
    var i: u32 = 0;
    while (i < 16383) : (i += 1) {
        try testing.expect(q.push(i));
    }
    try testing.expect(!q.push(999));
}

test "count tracks correctly" {
    var q = LockFreeQueue(u32).init();
    try testing.expect(q.push(1));
    try testing.expect(q.push(2));
    try testing.expect(q.push(3));
    try testing.expectEqual(@as(u32, 3), q.count());
    _ = q.pop();
    try testing.expectEqual(@as(u32, 2), q.count());
}

test "wrap around" {
    var q = LockFreeQueue(u32).init();
    var i: u32 = 0;
    while (i < 1000) : (i += 1) {
        try testing.expect(q.push(i));
        _ = q.pop();
    }
    try testing.expect(q.push(42));
    try testing.expectEqual(@as(?u32, 42), q.pop());
}

test "pop from empty returns null" {
    var q = LockFreeQueue(u32).init();
    try testing.expectEqual(@as(?u32, null), q.pop());
}

test "perf: 1M push+pop" {
    var q = LockFreeQueue(u64).init();
    var timer = try std.time.Timer.start();
    var i: u64 = 0;
    while (i < 1_000_000) : (i += 1) {
        try testing.expect(q.push(i));
        _ = q.pop();
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: burst 16K push" {
    var q = LockFreeQueue(u32).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 16383) : (i += 1) {
        try testing.expect(q.push(i));
    }
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: 100K interleaved" {
    var q = LockFreeQueue(u64).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        _ = q.push(@as(u64, i));
        _ = q.push(@as(u64, i) + 100_000);
        _ = q.pop();
        _ = q.pop();
    }
    try testing.expect(timer.read() < 200_000_000);
}

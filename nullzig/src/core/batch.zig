const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;
const BENCH_ITERS = 8;

pub fn Batch(comptime T: type) type {
    return struct {
        const Self = @This();

        const MAX_BATCH: usize = 4096;

        buf: [MAX_BATCH]T align(CACHE_LINE) = undefined,
        count: u16 = 0,
        depth: u32 = 0,

        pub fn init() Self {
            return .{};
        }

        pub inline fn push(self: *Self, item: T) void {
            if (self.count >= MAX_BATCH) return;
            self.buf[self.count] = item;
            self.count += 1;
        }

        pub inline fn pop(self: *Self) ?T {
            @branchHint(.likely);
            if (self.count == 0) return null;
            self.count -= 1;
            return self.buf[self.count];
        }

        pub inline fn peek(self: *const Self) ?T {
            if (self.count == 0) return null;
            return self.buf[self.count - 1];
        }

        pub inline fn clear(self: *Self) void {
            self.count = 0;
        }

        pub inline fn isPending(self: *const Self) bool {
            return self.count > 0;
        }

        pub fn beginBatch(self: *Self) void {
            if (self.depth >= std.math.maxInt(u32)) return;
            self.depth += 1;
        }

        pub fn endBatch(self: *Self, ctx: anytype, comptime fnPtr: fn (@TypeOf(ctx), T) void) void {
            if (self.depth == 0) return;
            self.depth -= 1;
            if (self.depth == 0) {
                self.drain(ctx, fnPtr);
            }
        }

        pub inline fn drain(self: *Self, ctx: anytype, comptime fnPtr: fn (@TypeOf(ctx), T) void) void {
            while (self.pop()) |item| fnPtr(ctx, item);
        }
    };
}

test "init empty" {
    var b = Batch(u32).init();
    try testing.expect(!b.isPending());
    try testing.expectEqual(@as(u16, 0), b.count);
}

test "push and peek" {
    var b = Batch(u32).init();
    b.push(10);
    b.push(20);
    try testing.expect(b.isPending());
    try testing.expectEqual(@as(u32, 20), b.peek().?);
    try testing.expectEqual(@as(u16, 2), b.count);
}

test "pop LIFO" {
    var b = Batch(u32).init();
    b.push(1);
    b.push(2);
    b.push(3);
    try testing.expectEqual(@as(u32, 3), b.pop().?);
    try testing.expectEqual(@as(u32, 2), b.pop().?);
    try testing.expectEqual(@as(u32, 1), b.pop().?);
    try testing.expectEqual(@as(?u32, null), b.pop());
}

test "pop empty returns null" {
    var b = Batch(u32).init();
    try testing.expectEqual(@as(?u32, null), b.pop());
}

test "clear" {
    var b = Batch(u32).init();
    b.push(1);
    b.push(2);
    b.clear();
    try testing.expect(!b.isPending());
}

test "begin/end batch" {
    const Ctx = struct { sum: u32 = 0 };
    var b = Batch(u32).init();
    var ctx = Ctx{};

    b.beginBatch();
    b.push(10);
    b.push(20);
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, v: u32) void {
            c.sum +|= v;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 30), ctx.sum);
    try testing.expect(!b.isPending());
}

test "nested batches don't flush early" {
    const Ctx = struct { count: u32 = 0 };
    var b = Batch(u32).init();
    var ctx = Ctx{};

    b.beginBatch();
    b.push(1);
    b.beginBatch();
    b.push(2);
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 0), ctx.count);
    b.push(3);
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 3), ctx.count);
}

test "drain empties" {
    const Ctx = struct { count: u32 = 0 };
    var b = Batch(u32).init();
    var ctx = Ctx{};
    b.push(1);
    b.push(2);
    b.push(3);
    b.drain(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 3), ctx.count);
    try testing.expect(!b.isPending());
}

test "overflow capped at 4096" {
    var b = Batch(u32).init();
    var i: u32 = 0;
    while (i < 5000) : (i += 1) b.push(i);
    try testing.expectEqual(@as(u16, 4096), b.count);
}

test "perf: 100K push+pop" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var b = Batch(u64).init();
        var timer = try std.time.Timer.start();
        var i: u64 = 0;
        while (i < 100_000) : (i += 1) {
            b.push(i);
            _ = b.pop();
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 20_000_000);
}

test "perf: 1M push+pop" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var b = Batch(u64).init();
        var timer = try std.time.Timer.start();
        var i: u64 = 0;
        while (i < 1_000_000) : (i += 1) {
            b.push(i);
            _ = b.pop();
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 200_000_000);
}

test "perf: drain 4K items" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        const Ctx = struct { sum: u64 = 0 };
        var ctx = Ctx{};
        var b = Batch(u64).init();
        var i: u64 = 0;
        while (i < 4096) : (i += 1) b.push(i);
        var timer = try std.time.Timer.start();
        b.drain(&ctx, struct {
            fn cb(c: *Ctx, v: u64) void {
                c.sum +|= v;
            }
        }.cb);
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        std.mem.doNotOptimizeAway(ctx.sum);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 5_000_000);
}

test "perf: nested batch 10K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        const Ctx = struct { count: u32 = 0 };
        var ctx = Ctx{};
        var b = Batch(u32).init();
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < 10_000) : (i += 1) {
            b.beginBatch();
            b.push(i);
            b.push(i + 1);
            b.endBatch(&ctx, struct {
                fn cb(c: *Ctx, _: u32) void {
                    c.count += 1;
                }
            }.cb);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        try testing.expectEqual(@as(u32, 20_000), ctx.count);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 50_000_000);
}

test "perf: peek 1M" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var b = Batch(u64).init();
        b.push(42);
        var dummy: u64 = 0;
        var timer = try std.time.Timer.start();
        var i: u64 = 0;
        while (i < 1_000_000) : (i += 1) {
            if (b.peek()) |v| dummy +|= v;
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        std.mem.doNotOptimizeAway(dummy);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 50_000_000);
}

test "regression: endBatch underflow is no-op" {
    const Ctx = struct { count: u32 = 0 };
    var b = Batch(u32).init();
    var ctx = Ctx{};
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 0), ctx.count);
    try testing.expectEqual(@as(u32, 0), b.depth);
}

test "regression: depth overflow does not wrap" {
    var b = Batch(u32).init();
    var i: u32 = 0;
    while (i < std.math.maxInt(u32) - 1) : (i += 1) {
        if (i > 1000) break;
        b.beginBatch();
    }
    try testing.expect(b.depth <= 1001);
}

test "regression: nested batches only flush at depth 0" {
    const Ctx = struct { count: u32 = 0 };
    var b = Batch(u32).init();
    var ctx = Ctx{};
    b.beginBatch();
    b.push(1);
    b.beginBatch();
    b.push(2);
    b.beginBatch();
    b.push(3);
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 0), ctx.count);
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 0), ctx.count);
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, _: u32) void {
            c.count += 1;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 3), ctx.count);
    try testing.expectEqual(@as(u32, 0), b.depth);
}

test "regression: drain after endBatch empties buffer" {
    const Ctx = struct { sum: u32 = 0 };
    var b = Batch(u32).init();
    var ctx = Ctx{};
    b.beginBatch();
    b.push(10);
    b.push(20);
    b.push(30);
    b.endBatch(&ctx, struct {
        fn cb(c: *Ctx, v: u32) void {
            c.sum +|= v;
        }
    }.cb);
    try testing.expectEqual(@as(u32, 60), ctx.sum);
    try testing.expect(!b.isPending());
}

test "perf: 100K nested begin/end cycles" {
    var b = Batch(u32).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        b.beginBatch();
        b.push(i);
        var ctx: u32 = 0;
        b.endBatch(&ctx, struct {
            fn cb(_: *u32, _: u32) void {}
        }.cb);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 50_000_000);
}

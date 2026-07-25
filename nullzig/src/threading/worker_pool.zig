const std = @import("std");
const testing = std.testing;
const CACHE_LINE: usize = 64;

pub const Task = struct {
    func: *const fn (*anyopaque) void,
    context: *anyopaque,
};

pub const WorkerPool = struct {
    const Self = @This();
    const MAX_WORKERS = 16;
    const MAX_TASKS = 1 << 16;

    tasks: [MAX_TASKS]Task align(CACHE_LINE) = undefined,
    task_head: std.atomic.Value(u32) = std.atomic.Value(u32).init(0),
    task_tail: std.atomic.Value(u32) = std.atomic.Value(u32).init(0),
    worker_count: u32,
    running: std.atomic.Value(u32) = std.atomic.Value(u32).init(1),

    pub fn init(num_workers: u32) Self {
        return .{
            .worker_count = @min(num_workers, MAX_WORKERS),
            .running = std.atomic.Value(u32).init(1),
        };
    }

    pub inline fn submit(self: *Self, task: Task) bool {
        var h = self.task_head.load(.acquire);
        while (true) {
            const next = (h +% 1) % MAX_TASKS;
            const t = self.task_tail.load(.acquire);
            if (next == t) return false;
            self.tasks[h] = task;
            if (self.task_head.cmpxchgStrong(h, next, .acq_rel, .acquire)) |actual| {
                h = actual;
            } else {
                return true;
            }
        }
    }

    pub inline fn fetch(self: *Self) ?Task {
        var t = self.task_tail.load(.acquire);
        while (true) {
            const h = self.task_head.load(.acquire);
            if (t == h) return null;
            const task = self.tasks[t];
            if (self.task_tail.cmpxchgStrong(t, (t +% 1) % MAX_TASKS, .acq_rel, .acquire)) |_| {
                t = self.task_tail.load(.acquire);
            } else {
                return task;
            }
        }
    }

    pub fn pendingCount(self: *const Self) u32 {
        const h = self.task_head.load(.acquire);
        const t = self.task_tail.load(.acquire);
        if (h >= t) return h - t;
        return MAX_TASKS - t + h;
    }

    pub fn shutdown(self: *Self) void {
        self.running.store(0, .release);
    }

    pub fn isRunning(self: *const Self) bool {
        return self.running.load(.acquire) != 0;
    }
};

test "init" {
    var pool = WorkerPool.init(4);
    try testing.expectEqual(@as(u32, 4), pool.worker_count);
    try testing.expect(pool.isRunning());
    try testing.expectEqual(@as(u32, 0), pool.pendingCount());
}

test "submit and fetch" {
    var pool = WorkerPool.init(2);
    const dummy_fn = struct {
        fn f(_: *anyopaque) void {}
    }.f;
    var ctx: u32 = 0;
    try testing.expect(pool.submit(.{ .func = dummy_fn, .context = &ctx }));
    try testing.expect(pool.submit(.{ .func = dummy_fn, .context = &ctx }));
    try testing.expectEqual(@as(u32, 2), pool.pendingCount());
    const t1 = pool.fetch();
    try testing.expect(t1 != null);
    const t2 = pool.fetch();
    try testing.expect(t2 != null);
    try testing.expectEqual(@as(u32, 0), pool.pendingCount());
}

test "fetch from empty returns null" {
    var pool = WorkerPool.init(1);
    try testing.expectEqual(@as(?Task, null), pool.fetch());
}

test "shutdown" {
    var pool = WorkerPool.init(4);
    pool.shutdown();
    try testing.expect(!pool.isRunning());
}

test "wrap around" {
    var pool = WorkerPool.init(2);
    const dummy_fn = struct {
        fn f(_: *anyopaque) void {}
    }.f;
    var ctx: u32 = 0;
    var i: u32 = 0;
    while (i < 10000) : (i += 1) {
        try testing.expect(pool.submit(.{ .func = dummy_fn, .context = &ctx }));
        _ = pool.fetch();
    }
    try testing.expect(pool.submit(.{ .func = dummy_fn, .context = &ctx }));
    try testing.expectEqual(@as(u32, 1), pool.pendingCount());
}

test "perf: 1M submit+fetch" {
    var pool = WorkerPool.init(8);
    const dummy_fn = struct {
        fn f(_: *anyopaque) void {}
    }.f;
    var ctx: u32 = 0;
    var timer = try std.time.Timer.start();
    var i: u64 = 0;
    while (i < 1_000_000) : (i += 1) {
        try testing.expect(pool.submit(.{ .func = dummy_fn, .context = &ctx }));
        _ = pool.fetch();
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: burst submit 64K" {
    var pool = WorkerPool.init(8);
    const dummy_fn = struct {
        fn f(_: *anyopaque) void {}
    }.f;
    var ctx: u32 = 0;
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 65535) : (i += 1) {
        try testing.expect(pool.submit(.{ .func = dummy_fn, .context = &ctx }));
    }
    try testing.expect(timer.read() < 100_000_000);
}

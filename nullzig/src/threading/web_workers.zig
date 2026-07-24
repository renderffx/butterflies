const std = @import("std");
const testing = std.testing;

pub const WorkerId = u32;
pub const TaskId = u32;

pub fn WebWorkerPool(comptime max_workers: usize, comptime max_tasks: usize, comptime stack_size: usize) type {
    return struct {
        const Self = @This();

        pub const WorkerTask = struct {
            func: *const fn (*anyopaque) void,
            context: *anyopaque,
            priority: u8 = 0,
        };

        pub const WorkerState = enum(u8) { idle, working, shutdown };
        pub const MessageTag = enum(u8) { task_complete, data_ready, error_report, ping, custom };

        pub const Message = struct {
            tag: MessageTag = .ping,
            sender: WorkerId = 0,
            data_len: u32 = 0,
            data: [256]u8 = undefined,
        };

        workers: [max_workers]WorkerInfo = [_]WorkerInfo{.{}} ** max_workers,
        worker_count: u32 = 0,

        task_queue: [max_tasks]WorkerTask = [_]WorkerTask{undefined} ** max_tasks,
        task_head: u32 = 0,
        task_tail: u32 = 0,
        task_count: u32 = 0,

        message_ring: [max_tasks]Message = [_]Message{.{}} ** max_tasks,
        msg_head: u32 = 0,
        msg_tail: u32 = 0,
        msg_count: u32 = 0,

        shared_memory: [stack_size * max_workers]u8 align(64) = undefined,
        total_tasks_submitted: u64 = 0,
        total_tasks_completed: u64 = 0,
        total_messages: u64 = 0,

        const WorkerInfo = struct {
            id: WorkerId = 0,
            state: WorkerState = .idle,
            tasks_completed: u64 = 0,
            stack_offset: u32 = 0,
        };

        pub fn init(num_workers: u32) Self {
            var self = Self{};
            const count = @min(num_workers, max_workers);
            var i: u32 = 0;
            while (i < count) : (i += 1) {
                self.workers[i] = .{
                    .id = i,
                    .state = .idle,
                    .stack_offset = @as(u32, @intCast(i * stack_size)),
                };
            }
            self.worker_count = count;
            return self;
        }

        pub fn submitTask(self: *Self, task: WorkerTask) bool {
            if (self.task_count >= max_tasks) return false;
            self.task_queue[self.task_tail] = task;
            self.task_tail = (self.task_tail + 1) % @as(u32, @intCast(max_tasks));
            self.task_count += 1;
            self.total_tasks_submitted += 1;
            return true;
        }

        pub fn fetchTask(self: *Self) ?WorkerTask {
            if (self.task_count == 0) return null;
            const task = self.task_queue[self.task_head];
            self.task_head = (self.task_head + 1) % @as(u32, @intCast(max_tasks));
            self.task_count -= 1;
            return task;
        }

        pub fn sendMsg(self: *Self, msg: Message) bool {
            if (self.msg_count >= max_tasks) return false;
            self.message_ring[self.msg_tail] = msg;
            self.msg_tail = (self.msg_tail + 1) % @as(u32, @intCast(max_tasks));
            self.msg_count += 1;
            self.total_messages += 1;
            return true;
        }

        pub fn recvMsg(self: *Self) ?Message {
            if (self.msg_count == 0) return null;
            const msg = self.message_ring[self.msg_head];
            self.msg_head = (self.msg_head + 1) % @as(u32, @intCast(max_tasks));
            self.msg_count -= 1;
            return msg;
        }

        pub fn workerFinished(self: *Self, worker_id: WorkerId) void {
            if (worker_id < self.worker_count) {
                self.workers[worker_id].state = .idle;
                self.workers[worker_id].tasks_completed +|= 1;
                self.total_tasks_completed += 1;
            }
        }

        pub fn workerStart(self: *Self, worker_id: WorkerId) void {
            if (worker_id < self.worker_count) {
                self.workers[worker_id].state = .working;
            }
        }

        pub fn shutdown(self: *Self) void {
            var i: u32 = 0;
            while (i < self.worker_count) : (i += 1) {
                self.workers[i].state = .shutdown;
            }
        }

        pub fn isShutdown(self: *const Self) bool {
            var i: u32 = 0;
            while (i < self.worker_count) : (i += 1) {
                if (self.workers[i].state != .shutdown) return false;
            }
            return self.worker_count > 0;
        }

        pub fn pendingTasks(self: *const Self) u32 {
            return self.task_count;
        }

        pub fn pendingMessages(self: *const Self) u32 {
            return self.msg_count;
        }

        pub fn workerState(self: *const Self, id: WorkerId) WorkerState {
            if (id >= self.worker_count) return .shutdown;
            return self.workers[id].state;
        }

        pub fn getSharedMemory(self: *Self, worker_id: WorkerId) ?*u8 {
            if (worker_id >= self.worker_count) return null;
            return &self.shared_memory[self.workers[worker_id].stack_offset];
        }

        pub fn idleWorkers(self: *const Self) u32 {
            var count: u32 = 0;
            var i: u32 = 0;
            while (i < self.worker_count) : (i += 1) {
                if (self.workers[i].state == .idle) count += 1;
            }
            return count;
        }
    };
}

// ====================== TESTS ======================

test "init" {
    var pool = WebWorkerPool(8, 256, 65536).init(4);
    try testing.expectEqual(@as(u32, 4), pool.worker_count);
    try testing.expectEqual(@as(u32, 0), pool.pendingTasks());
}

test "submit and fetch task" {
    var pool = WebWorkerPool(4, 256, 65536).init(2);
    const noop = struct {
        fn f(_: *anyopaque) void {}
    }.f;
    try testing.expect(pool.submitTask(.{ .func = noop, .context = undefined }));
    try testing.expectEqual(@as(u32, 1), pool.pendingTasks());
    const task = pool.fetchTask();
    try testing.expect(task != null);
    try testing.expectEqual(@as(u32, 0), pool.pendingTasks());
}

test "task overflow" {
    var pool = WebWorkerPool(4, 4, 65536).init(2);
    const noop = struct {
        fn f(_: *anyopaque) void {}
    }.f;
    var i: u32 = 0;
    while (i < 4) : (i += 1) {
        try testing.expect(pool.submitTask(.{ .func = noop, .context = undefined }));
    }
    try testing.expect(!pool.submitTask(.{ .func = noop, .context = undefined }));
}

test "message passing" {
    var pool = WebWorkerPool(4, 256, 65536).init(2);
    try testing.expect(pool.sendMsg(.{ .tag = .data_ready, .sender = 0 }));
    try testing.expect(pool.sendMsg(.{ .tag = .task_complete, .sender = 1 }));
    try testing.expectEqual(@as(u32, 2), pool.pendingMessages());
    const m1 = pool.recvMsg().?;
    try testing.expectEqual(.data_ready, m1.tag);
    const m2 = pool.recvMsg().?;
    try testing.expectEqual(.task_complete, m2.tag);
    try testing.expect(pool.recvMsg() == null);
}

test "worker lifecycle" {
    var pool = WebWorkerPool(4, 256, 65536).init(2);
    try testing.expectEqual(.idle, pool.workerState(0));
    pool.workerStart(0);
    try testing.expectEqual(.working, pool.workerState(0));
    pool.workerFinished(0);
    try testing.expectEqual(.idle, pool.workerState(0));
    try testing.expectEqual(@as(u32, 2), pool.idleWorkers());
}

test "shutdown" {
    var pool = WebWorkerPool(4, 256, 65536).init(2);
    pool.shutdown();
    try testing.expect(pool.isShutdown());
}

test "shared memory" {
    var pool = WebWorkerPool(4, 256, 65536).init(2);
    const mem = pool.getSharedMemory(0);
    try testing.expect(mem != null);
    const ptr: [*]u8 = @ptrCast(mem.?);
    ptr[0] = 0xAB;
    const ptr2: [*]u8 = @ptrCast(pool.getSharedMemory(0).?);
    try testing.expectEqual(@as(u8, 0xAB), ptr2[0]);
}

// ====================== PERF ======================

test "perf: submit+fetch 1M tasks" {
    var pool = WebWorkerPool(4, 4096, 1024).init(2);
    const noop = struct {
        fn f(_: *anyopaque) void {}
    }.f;
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        if (!pool.submitTask(.{ .func = noop, .context = undefined })) {
            while (pool.fetchTask()) |_| {}
        }
    }
    while (pool.fetchTask()) |_| {}
    try testing.expect(timer.read() < 500_000_000);
}

test "perf: message passing 100K" {
    var pool = WebWorkerPool(4, 4096, 1024).init(2);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        _ = pool.sendMsg(.{ .tag = .data_ready, .sender = i & 1 });
        _ = pool.recvMsg();
    }
    try testing.expect(timer.read() < 200_000_000);
}

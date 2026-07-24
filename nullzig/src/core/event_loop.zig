const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub fn EventLoop(comptime max_timers: usize, comptime max_tasks: usize) type {
    return struct {
        const Self = @This();

        pub const Task = struct {
            ctx: ?*anyopaque = null,
            callback: *const fn (?*anyopaque) void = &noopCallback,
            priority: i8 = 0,
            enqueued_at: u64 = 0,
        };

        fn noopCallback(_: ?*anyopaque) void {}

        pub const Timer = struct {
            id: u32 = 0,
            interval_ns: u64 = 0,
            next_fire: u64 = 0,
            callback: *const fn (u32, ?*anyopaque) void = &noopTimerCallback,
            ctx: ?*anyopaque = null,
            repeat: bool = true,
            active: bool = false,
        };

        fn noopTimerCallback(_: u32, _: ?*anyopaque) void {}

        pub const EventType = enum {
            idle,
            task,
            timer,
            shutdown,
        };

        timers: [max_timers]Timer align(CACHE_LINE) = [_]Timer{.{}} ** max_timers,
        timer_count: u32 = 0,

        task_queue: [max_tasks]Task = [_]Task{.{}} ** max_tasks,
        task_head: u32 = 0,
        task_tail: u32 = 0,
        task_count: u32 = 0,

        tick_count: u64 = 0,
        running: bool = false,
        total_processed: u64 = 0,

        pub fn init() Self {
            return .{};
        }

        pub fn addTimer(self: *Self, interval_ns: u64, callback: *const fn (u32, ?*anyopaque) void, ctx: ?*anyopaque, repeat: bool) ?u32 {
            if (self.timer_count >= max_timers) {
                @branchHint(.unlikely);
                return null;
            }
            const id = self.timer_count;
            self.timers[id] = .{
                .id = id,
                .interval_ns = interval_ns,
                .next_fire = self.tick_count + interval_ns,
                .callback = callback,
                .ctx = ctx,
                .repeat = repeat,
                .active = true,
            };
            self.timer_count += 1;
            return id;
        }

        pub fn removeTimer(self: *Self, id: u32) void {
            if (id < self.timer_count) {
                self.timers[id].active = false;
            }
        }

        pub fn enqueueTask(self: *Self, task: Task) bool {
            @branchHint(.likely);
            if (self.task_count >= max_tasks) {
                @branchHint(.unlikely);
                return false;
            }
            self.task_queue[self.task_tail] = task;
            self.task_queue[self.task_tail].enqueued_at = self.tick_count;
            self.task_tail = (self.task_tail + 1) % @as(u32, @intCast(max_tasks));
            self.task_count += 1;
            return true;
        }

        pub fn dequeueTask(self: *Self) ?Task {
            @branchHint(.likely);
            if (self.task_count == 0) {
                @branchHint(.unlikely);
                return null;
            }
            const task = self.task_queue[self.task_head];
            self.task_head = (self.task_head + 1) % @as(u32, @intCast(max_tasks));
            self.task_count -= 1;
            return task;
        }

        pub fn tick(self: *Self, delta_ns: u64) EventType {
            self.tick_count +|= delta_ns;

            if (self.task_count > 0) {
                const task = self.dequeueTask() orelse return .idle;
                task.callback(task.ctx);
                self.total_processed += 1;
                return .task;
            }

            var fired_any = false;
            var i: u32 = 0;
            while (i < self.timer_count) : (i += 1) {
                const t = &self.timers[i];
                if (t.active and self.tick_count >= t.next_fire) {
                    t.callback(t.id, t.ctx);
                    self.total_processed += 1;
                    if (t.repeat) {
                        t.next_fire = self.tick_count + t.interval_ns;
                    } else {
                        t.active = false;
                    }
                    fired_any = true;
                }
            }

            if (fired_any) return .timer;
            if (!self.running) return .shutdown;
            return .idle;
        }

        pub fn run(self: *Self, max_ticks: u64) u64 {
            self.running = true;
            var ticks: u64 = 0;
            while (ticks < max_ticks and self.running) {
                const ev = self.tick(16_666_667);
                ticks += 1;
                if (ev == .shutdown) break;
            }
            self.running = false;
            return ticks;
        }

        pub fn stop(self: *Self) void {
            self.running = false;
        }

        pub fn processAllTasks(self: *Self) u64 {
            var count: u64 = 0;
            while (self.dequeueTask()) |task| {
                task.callback(task.ctx);
                count += 1;
                self.total_processed += 1;
            }
            return count;
        }

        pub fn peekTask(self: *const Self) ?Task {
            if (self.task_count == 0) return null;
            return self.task_queue[self.task_head];
        }

        pub fn pendingTasks(self: *const Self) u32 {
            return self.task_count;
        }

        pub fn activeTimers(self: *const Self) u32 {
            var count: u32 = 0;
            var i: u32 = 0;
            while (i < self.timer_count) : (i += 1) {
                if (self.timers[i].active) count += 1;
            }
            return count;
        }
    };
}

test "init" {
    var loop = EventLoop(16, 256).init();
    try testing.expectEqual(@as(u32, 0), loop.pendingTasks());
    try testing.expectEqual(@as(u32, 0), loop.activeTimers());
}

test "enqueue and dequeue task" {
    var loop = EventLoop(16, 256).init();
    var called: bool = false;
    const TaskCtx = struct {
        flag: *bool,
    };
    var ctx = TaskCtx{ .flag = &called };
    const cb = struct {
        fn f(ptr: ?*anyopaque) void {
            const c: *TaskCtx = @ptrCast(@alignCast(ptr.?));
            c.flag.* = true;
        }
    }.f;

    try testing.expect(loop.enqueueTask(.{ .ctx = &ctx, .callback = cb }));
    try testing.expectEqual(@as(u32, 1), loop.pendingTasks());

    const task = loop.dequeueTask();
    try testing.expect(task != null);
    try testing.expectEqual(@as(u32, 0), loop.pendingTasks());
}

test "task execution" {
    var loop = EventLoop(16, 256).init();
    var counter: u32 = 0;
    const TaskCtx = struct {
        count: *u32,
    };
    var ctx = TaskCtx{ .count = &counter };
    const cb = struct {
        fn f(ptr: ?*anyopaque) void {
            const c: *TaskCtx = @ptrCast(@alignCast(ptr.?));
            c.count.* += 1;
        }
    }.f;

    _ = loop.enqueueTask(.{ .ctx = &ctx, .callback = cb });
    _ = loop.enqueueTask(.{ .ctx = &ctx, .callback = cb });
    _ = loop.enqueueTask(.{ .ctx = &ctx, .callback = cb });

    const processed = loop.processAllTasks();
    try testing.expectEqual(@as(u64, 3), processed);
    try testing.expectEqual(@as(u32, 3), counter);
}

test "timer" {
    var loop = EventLoop(16, 256).init();
    var fire_count: u32 = 0;
    const TimerCtx = struct {
        count: *u32,
    };
    var ctx = TimerCtx{ .count = &fire_count };
    const cb = struct {
        fn f(_: u32, ptr: ?*anyopaque) void {
            const c: *TimerCtx = @ptrCast(@alignCast(ptr.?));
            c.count.* += 1;
        }
    }.f;

    _ = loop.addTimer(100, cb, &ctx, false);
    try testing.expectEqual(@as(u32, 1), loop.activeTimers());

    _ = loop.tick(50);
    try testing.expectEqual(@as(u32, 0), fire_count);

    _ = loop.tick(60);
    try testing.expectEqual(@as(u32, 1), fire_count);
    try testing.expectEqual(@as(u32, 0), loop.activeTimers());
}

test "repeating timer" {
    var loop = EventLoop(16, 256).init();
    var fire_count: u32 = 0;
    const RepeatCtx = struct {
        count: *u32,
    };
    var ctx = RepeatCtx{ .count = &fire_count };
    const cb = struct {
        fn f(_: u32, ptr: ?*anyopaque) void {
            const c: *RepeatCtx = @ptrCast(@alignCast(ptr.?));
            c.count.* += 1;
        }
    }.f;

    _ = loop.addTimer(100, cb, &ctx, true);

    var i: u32 = 0;
    while (i < 5) : (i += 1) {
        _ = loop.tick(100);
    }
    try testing.expectEqual(@as(u32, 5), fire_count);
    try testing.expectEqual(@as(u32, 1), loop.activeTimers());
}

test "remove timer" {
    var loop = EventLoop(16, 256).init();
    var fire_count: u32 = 0;
    const RemoveCtx = struct {
        count: *u32,
    };
    var ctx = RemoveCtx{ .count = &fire_count };
    const cb = struct {
        fn f(_: u32, ptr: ?*anyopaque) void {
            const c: *RemoveCtx = @ptrCast(@alignCast(ptr.?));
            c.count.* += 1;
        }
    }.f;

    const id = loop.addTimer(100, cb, &ctx, true).?;
    _ = loop.tick(100);
    try testing.expectEqual(@as(u32, 1), fire_count);
    loop.removeTimer(id);
    _ = loop.tick(100);
    try testing.expectEqual(@as(u32, 1), fire_count);
}

test "task overflow" {
    var loop = EventLoop(16, 4).init();
    var i: u32 = 0;
    while (i < 4) : (i += 1) {
        try testing.expect(loop.enqueueTask(.{}));
    }
    try testing.expect(!loop.enqueueTask(.{}));
}

test "tick returns event type" {
    var loop = EventLoop(16, 256).init();
    loop.running = true;
    const ev = loop.tick(0);
    try testing.expectEqual(EventLoop(16, 256).EventType.idle, ev);
}

test "peek task" {
    var loop = EventLoop(16, 256).init();
    try testing.expect(loop.peekTask() == null);
    _ = loop.enqueueTask(.{ .priority = 5 });
    const peeked = loop.peekTask();
    try testing.expect(peeked != null);
    try testing.expectEqual(@as(i8, 5), peeked.?.priority);
    try testing.expectEqual(@as(u32, 1), loop.pendingTasks());
}

test "stop" {
    var loop = EventLoop(16, 256).init();
    loop.running = true;
    loop.stop();
    try testing.expect(!loop.running);
}

test "run stops on max ticks" {
    var loop = EventLoop(16, 256).init();
    const ticks = loop.run(10);
    try testing.expectEqual(@as(u64, 10), ticks);
}

test "perf: enqueue + dequeue 1M" {
    var loop = EventLoop(16, 65536).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        if (!loop.enqueueTask(.{})) {
            _ = loop.processAllTasks();
        }
    }
    _ = loop.processAllTasks();
    try testing.expect(timer.read() < 500_000_000);
}

test "perf: tick with 16 timers 100K" {
    var loop = EventLoop(16, 256).init();
    var fire_count: u32 = 0;
    const PerfTimerCtx = struct {
        count: *u32,
    };
    var ctx = PerfTimerCtx{ .count = &fire_count };
    const cb = struct {
        fn f(_: u32, ptr: ?*anyopaque) void {
            const c: *PerfTimerCtx = @ptrCast(@alignCast(ptr.?));
            c.count.* +|= 1;
        }
    }.f;

    var i: u32 = 0;
    while (i < 16) : (i += 1) {
        _ = loop.addTimer(100 * (i + 1), cb, &ctx, true);
    }

    var timer = try std.time.Timer.start();
    i = 0;
    while (i < 100_000) : (i += 1) {
        _ = loop.tick(100);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: processAllTasks 100K" {
    var loop = EventLoop(16, 65536).init();
    var i: u32 = 0;
    while (i < 65536) : (i += 1) {
        _ = loop.enqueueTask(.{});
    }
    var timer = try std.time.Timer.start();
    _ = loop.processAllTasks();
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: tick idle 100K" {
    var loop = EventLoop(16, 256).init();
    loop.running = true;
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        _ = loop.tick(1000);
    }
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: run with tasks 65K" {
    var loop = EventLoop(16, 65536).init();
    var i: u32 = 0;
    while (i < 65536) : (i += 1) {
        _ = loop.enqueueTask(.{});
    }
    var timer = try std.time.Timer.start();
    _ = loop.processAllTasks();
    try testing.expect(timer.read() < 500_000_000);
    try testing.expectEqual(@as(u64, 65536), loop.total_processed);
}

test "default Task callback is safe" {
    const t = EventLoop(16, 256).Task{};
    t.callback(t.ctx);
}

test "default Timer callback is safe" {
    const t = EventLoop(16, 256).Timer{};
    t.callback(t.id, t.ctx);
}

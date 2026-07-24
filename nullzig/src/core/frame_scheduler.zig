const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub fn FrameScheduler(comptime max_systems: usize) type {
    return struct {
        const Self = @This();

        pub const SystemFn = *const fn (?*anyopaque, f64) void;
        pub const InterpolateFn = *const fn (*anyopaque, f64) void;

        pub const SystemEntry = struct {
            name: [64]u8 = undefined,
            name_len: u8 = 0,
            func: SystemFn = undefined,
            ctx: ?*anyopaque = null,
            fixed_timestep: bool = true,
            active: bool = true,
        };

        systems: [max_systems]SystemEntry align(CACHE_LINE) = [_]SystemEntry{.{}} ** max_systems,
        system_count: u32 = 0,

        fixed_dt: f64 = 1.0 / 60.0,
        accumulator: f64 = 0,
        current_time: f64 = 0,
        last_frame_time: f64 = 0,

        max_frame_time: f64 = 0.25,
        interpolation: f64 = 0,

        frame_count: u64 = 0,
        total_time: f64 = 0,
        sub_steps: u32 = 0,
        max_sub_steps: u32 = 16,

        frame_times: [1024]f64 = undefined,
        frame_time_count: u32 = 0,

        pub fn init(fixed_dt: f64) Self {
            return .{ .fixed_dt = fixed_dt };
        }

        pub fn addSystem(self: *Self, name: []const u8, func: SystemFn, ctx: ?*anyopaque, fixed_timestep: bool) ?u32 {
            if (self.system_count >= max_systems) {
                @branchHint(.unlikely);
                return null;
            }
            const idx = self.system_count;
            const len: u8 = @intCast(@min(name.len, 64));
            @memcpy(self.systems[idx].name[0..len], name[0..len]);
            self.systems[idx].name_len = len;
            self.systems[idx].func = func;
            self.systems[idx].ctx = ctx;
            self.systems[idx].fixed_timestep = fixed_timestep;
            self.system_count += 1;
            return idx;
        }

        pub fn removeSystem(self: *Self, idx: u32) void {
            if (idx < self.system_count) {
                self.systems[idx].active = false;
            }
        }

        pub fn update(self: *Self, delta_time: f64) void {
            const clamped_dt = @min(delta_time, self.max_frame_time);
            self.accumulator += clamped_dt;
            self.current_time += clamped_dt;

            self.sub_steps = 0;
            while (self.accumulator >= self.fixed_dt and self.sub_steps < self.max_sub_steps) : (self.sub_steps += 1) {
                var i: u32 = 0;
                while (i < self.system_count) : (i += 1) {
                    const sys = &self.systems[i];
                    if (sys.active and sys.fixed_timestep) {
                        sys.func(sys.ctx, self.fixed_dt);
                    }
                }
                self.accumulator -= self.fixed_dt;
            }

            self.interpolation = self.accumulator / self.fixed_dt;

            var i: u32 = 0;
            while (i < self.system_count) : (i += 1) {
                const sys = &self.systems[i];
                if (sys.active and !sys.fixed_timestep) {
                    sys.func(sys.ctx, clamped_dt);
                }
            }

            if (self.frame_time_count < 1024) {
                self.frame_times[self.frame_time_count] = clamped_dt;
                self.frame_time_count += 1;
            }

            self.frame_count += 1;
            self.total_time += clamped_dt;
            self.last_frame_time = clamped_dt;
        }

        pub fn advance(self: *Self, target_time: f64) void {
            while (self.current_time < target_time) {
                const remaining = target_time - self.current_time;
                const dt = @min(remaining, self.max_frame_time);
                self.update(dt);
            }
        }

        pub fn getInterpolation(self: *const Self) f64 {
            return self.interpolation;
        }

        pub fn getAccumulator(self: *const Self) f64 {
            return self.accumulator;
        }

        pub fn avgFrameTime(self: *const Self) f64 {
            if (self.frame_time_count == 0) return 0;
            var total: f64 = 0;
            var i: u32 = 0;
            while (i < self.frame_time_count) : (i += 1) {
                total += self.frame_times[i];
            }
            return total / @as(f64, @floatFromInt(self.frame_time_count));
        }

        pub fn fps(self: *const Self) f64 {
            const avg = self.avgFrameTime();
            if (avg <= 0) return 0;
            return 1.0 / avg;
        }

        pub fn minFrameTime(self: *const Self) f64 {
            if (self.frame_time_count == 0) return 0;
            var min_val = self.frame_times[0];
            var i: u32 = 1;
            while (i < self.frame_time_count) : (i += 1) {
                min_val = @min(min_val, self.frame_times[i]);
            }
            return min_val;
        }

        pub fn maxFrameTime(self: *const Self) f64 {
            if (self.frame_time_count == 0) return 0;
            var max_val = self.frame_times[0];
            var i: u32 = 1;
            while (i < self.frame_time_count) : (i += 1) {
                max_val = @max(max_val, self.frame_times[i]);
            }
            return max_val;
        }

        pub fn percentiles(self: *const Self) [3]f64 {
            if (self.frame_time_count == 0) return .{ 0, 0, 0 };
            var sorted: [1024]f64 = undefined;
            @memcpy(sorted[0..self.frame_time_count], self.frame_times[0..self.frame_time_count]);
            std.mem.sort(f64, sorted[0..self.frame_time_count], {}, std.sort.asc(f64));
            const n = self.frame_time_count;
            const p50_idx = if (n > 1) (n * 50 / 100) else 0;
            const p95_idx = if (n > 1) @min(n - 1, n * 95 / 100) else 0;
            const p99_idx = if (n > 1) @min(n - 1, n * 99 / 100) else 0;
            return .{
                sorted[p50_idx],
                sorted[p95_idx],
                sorted[p99_idx],
            };
        }
    };
}

test "init" {
    const sched = FrameScheduler(16).init(1.0 / 60.0);
    try testing.expectEqual(@as(f64, 1.0 / 60.0), sched.fixed_dt);
    try testing.expectEqual(@as(u64, 0), sched.frame_count);
}

test "add system" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    const noop = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    const idx = sched.addSystem("physics", noop, null, true);
    try testing.expect(idx != null);
    try testing.expectEqual(@as(u32, 1), sched.system_count);
}

test "update advances time" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    const noop = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    _ = sched.addSystem("sys", noop, null, true);
    sched.update(1.0 / 60.0);
    try testing.expectEqual(@as(u64, 1), sched.frame_count);
    try testing.expect(sched.current_time > 0);
}

test "fixed timestep sub-steps" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    var counter: u32 = 0;
    const Ctx = struct {
        count: *u32,
    };
    var ctx = Ctx{ .count = &counter };
    const countFn = struct {
        fn f(ptr: ?*anyopaque, _: f64) void {
            const c: *Ctx = @ptrCast(@alignCast(ptr));
            c.count.* += 1;
        }
    }.f;
    _ = sched.addSystem("counter", countFn, &ctx, true);

    sched.update(1.0 / 30.0);
    try testing.expectEqual(@as(u32, 2), counter);
}

test "interpolation" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    sched.update(1.0 / 120.0);
    const interp = sched.getInterpolation();
    try testing.expect(interp > 0 and interp < 1);
}

test "max frame time clamp" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    sched.update(10.0);
    try testing.expect(sched.sub_steps <= sched.max_sub_steps);
}

test "avg frame time" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    const noop = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    _ = sched.addSystem("s", noop, null, true);
    sched.update(1.0 / 60.0);
    sched.update(1.0 / 60.0);
    sched.update(1.0 / 60.0);
    const avg = sched.avgFrameTime();
    try testing.expect(avg > 0);
}

test "fps" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    const noop = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    _ = sched.addSystem("s", noop, null, true);
    sched.update(1.0 / 60.0);
    try testing.expect(sched.fps() > 50);
}

test "advance to target time" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    var count: u32 = 0;
    const Ctx = struct { c: *u32 };
    var ctx = Ctx{ .c = &count };
    const fn_ = struct {
        fn f(ptr: ?*anyopaque, _: f64) void {
            const c: *Ctx = @ptrCast(@alignCast(ptr));
            c.c.* += 1;
        }
    }.f;
    _ = sched.addSystem("s", fn_, &ctx, true);
    sched.advance(1.0);
    try testing.expect(count >= 60);
}

test "percentiles" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        sched.update(1.0 / 60.0);
    }
    const p = sched.percentiles();
    try testing.expect(p[0] <= p[1]);
    try testing.expect(p[1] <= p[2]);
}

test "remove system" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    const noop = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    const idx = sched.addSystem("s", noop, null, true).?;
    sched.removeSystem(idx);
    try testing.expect(!sched.systems[idx].active);
}

test "perf: update 100K frames" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    const noop = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    _ = sched.addSystem("s1", noop, null, true);
    _ = sched.addSystem("s2", noop, null, false);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        sched.update(1.0 / 60.0);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: advance 10 seconds" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    const noop = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    _ = sched.addSystem("s1", noop, null, true);
    var timer = try std.time.Timer.start();
    sched.advance(10.0);
    try testing.expect(timer.read() < 200_000_000);
    try testing.expect(sched.frame_count == 40);
}

test "perf: min/max frame time 1K" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    var i: u32 = 0;
    while (i < 1024) : (i += 1) {
        sched.update(1.0 / 60.0);
    }
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 1000) : (j += 1) {
        _ = sched.minFrameTime();
        _ = sched.maxFrameTime();
    }
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: percentiles 1K" {
    var sched = FrameScheduler(16).init(1.0 / 60.0);
    var i: u32 = 0;
    while (i < 1024) : (i += 1) {
        sched.update(1.0 / 60.0);
    }
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 1000) : (j += 1) {
        _ = sched.percentiles();
    }
    try testing.expect(timer.read() < 500_000_000);
}

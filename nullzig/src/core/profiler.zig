const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub fn Profiler(comptime max_scopes: usize) type {
    return struct {
        const Self = @This();

        pub const Scope = struct {
            name: [64]u8 = undefined,
            name_len: u8 = 0,
            total_ns: u64 = 0,
            call_count: u64 = 0,
            min_ns: u64 = std.math.maxInt(u64),
            max_ns: u64 = 0,
        };

        scopes: [max_scopes]Scope align(CACHE_LINE) = [_]Scope{.{}} ** max_scopes,
        scope_count: u32 = 0,
        hash_keys: [max_scopes]u32 = [_]u32{0} ** max_scopes,
        hash_next: [max_scopes]u32 = [_]u32{std.math.maxInt(u32)} ** max_scopes,
        hash_table: [max_scopes]u32 = [_]u32{std.math.maxInt(u32)} ** max_scopes,

        pub fn init() Self {
            return .{};
        }

        pub const ScopeHandleType = ScopeHandle(Self);

        pub fn beginScope(self: *Self, name: []const u8) ScopeHandleType {
            const idx = self.findOrCreateScope(name);
            return ScopeHandleType{
                .profiler = self,
                .scope_idx = idx,
                .start = @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp())))),
            };
        }

        pub fn record(self: *Self, idx: u32, elapsed_ns: u64) void {
            if (idx >= max_scopes) return;
            const scope = &self.scopes[idx];
            scope.total_ns +|= elapsed_ns;
            scope.call_count +|= 1;
            scope.min_ns = @min(scope.min_ns, elapsed_ns);
            scope.max_ns = @max(scope.max_ns, elapsed_ns);
        }

        pub fn getScope(self: *const Self, name: []const u8) ?*const Scope {
            const hash = fnv1a(name);
            var slot = hash % max_scopes;
            var probe: u32 = 0;
            while (probe < max_scopes) : (probe += 1) {
                const idx = self.hash_table[slot];
                if (idx == std.math.maxInt(u32)) return null;
                if (self.hash_keys[idx] == hash and
                    self.scopes[idx].name_len == @as(u8, @intCast(@min(name.len, 64))) and
                    std.mem.eql(u8, self.scopes[idx].name[0..self.scopes[idx].name_len], name[0..@min(name.len, 64)]))
                {
                    return &self.scopes[idx];
                }
                slot = (slot + 1) % max_scopes;
            }
            return null;
        }

        pub fn reset(self: *Self) void {
            self.scope_count = 0;
            var i: u32 = 0;
            while (i < max_scopes) : (i += 1) {
                self.hash_table[i] = std.math.maxInt(u32);
                self.hash_next[i] = std.math.maxInt(u32);
            }
        }

        pub fn totalNs(self: *const Self) u64 {
            var total: u64 = 0;
            var i: u32 = 0;
            while (i < self.scope_count) : (i += 1) {
                total +|= self.scopes[i].total_ns;
            }
            return total;
        }

        pub fn scopeCount(self: *const Self) u32 {
            return self.scope_count;
        }

        fn findOrCreateScope(self: *Self, name: []const u8) u32 {
            const hash = fnv1a(name);
            const len: u8 = @intCast(@min(name.len, 64));

            var slot = hash % max_scopes;
            var probe: u32 = 0;
            while (probe < max_scopes) : (probe += 1) {
                const idx = self.hash_table[slot];
                if (idx == std.math.maxInt(u32)) break;
                if (self.hash_keys[idx] == hash and
                    self.scopes[idx].name_len == len and
                    std.mem.eql(u8, self.scopes[idx].name[0..len], name[0..len]))
                {
                    return idx;
                }
                slot = (slot + 1) % max_scopes;
            }

            if (self.scope_count >= max_scopes) {
                @branchHint(.unlikely);
                return std.math.maxInt(u32);
            }
            const idx = self.scope_count;
            @memcpy(self.scopes[idx].name[0..len], name[0..len]);
            self.scopes[idx].name_len = len;
            self.hash_keys[idx] = hash;
            self.hash_table[slot] = idx;
            self.scope_count += 1;
            return idx;
        }

        fn fnv1a(data: []const u8) u32 {
            var h: u32 = 2166136261;
            for (data) |b| {
                h ^= b;
                h *%= 16777619;
            }
            return h;
        }
    };
}

pub fn ScopeHandle(comptime P: type) type {
    return struct {
        profiler: *P,
        scope_idx: u32,
        start: u64,

        pub fn end(self: *@This()) void {
            const now: u64 = @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp()))));
            const elapsed = now -| self.start;
            self.profiler.record(self.scope_idx, elapsed);
        }
    };
}

pub const HotPath = struct {
    start_time: i128 = 0,
    elapsed_ns: u64 = 0,

    pub fn start() HotPath {
        return .{ .start_time = std.time.nanoTimestamp() };
    }

    pub fn end(self: *HotPath) void {
        const now = std.time.nanoTimestamp();
        const start_val: i128 = self.start_time;
        const diff = now - start_val;
        if (diff >= 0) {
            self.elapsed_ns = @intCast(diff);
        } else {
            self.elapsed_ns = 0;
        }
    }

    pub fn elapsed(self: *const HotPath) u64 {
        return self.elapsed_ns;
    }

    pub fn elapsedMs(self: *const HotPath) f64 {
        return @as(f64, @floatFromInt(self.elapsed_ns)) / 1_000_000.0;
    }
};

test "init" {
    var p = Profiler(64).init();
    try testing.expectEqual(@as(u32, 0), p.scopeCount());
}

test "beginScope and end" {
    var p = Profiler(64).init();
    var handle = p.beginScope("test_scope");
    handle.end();
    try testing.expectEqual(@as(u32, 1), p.scopeCount());
    const scope = p.getScope("test_scope");
    try testing.expect(scope != null);
    try testing.expectEqual(@as(u64, 1), scope.?.call_count);
}

test "multiple calls" {
    var p = Profiler(64).init();
    {
        var h = p.beginScope("func");
        h.end();
    }
    {
        var h = p.beginScope("func");
        h.end();
    }
    {
        var h = p.beginScope("func");
        h.end();
    }
    const scope = p.getScope("func");
    try testing.expect(scope != null);
    try testing.expectEqual(@as(u64, 3), scope.?.call_count);
}

test "different scopes" {
    var p = Profiler(64).init();
    {
        var h = p.beginScope("scope_a");
        h.end();
    }
    {
        var h = p.beginScope("scope_b");
        h.end();
    }
    try testing.expectEqual(@as(u32, 2), p.scopeCount());
    try testing.expect(p.getScope("scope_a") != null);
    try testing.expect(p.getScope("scope_b") != null);
}

test "getScope not found" {
    var p = Profiler(64).init();
    try testing.expect(p.getScope("nonexistent") == null);
}

test "reset" {
    var p = Profiler(64).init();
    {
        var h = p.beginScope("a");
        h.end();
    }
    {
        var h = p.beginScope("b");
        h.end();
    }
    p.reset();
    try testing.expectEqual(@as(u32, 0), p.scopeCount());
}

test "totalNs" {
    var p = Profiler(64).init();
    {
        var h = p.beginScope("a");
        h.end();
    }
    try testing.expect(p.totalNs() >= 0);
}

test "HotPath: start and end" {
    var hp = HotPath.start();
    var sum: u64 = 0;
    var i: u32 = 0;
    while (i < 1000) : (i += 1) {
        sum +|= i;
    }
    hp.end();
    try testing.expect(hp.elapsed() > 0);
    std.mem.doNotOptimizeAway(sum);
}

test "HotPath: elapsedMs" {
    var hp = HotPath.start();
    hp.end();
    try testing.expect(hp.elapsedMs() >= 0);
}

test "perf: profiler 100K scopes" {
    var p = Profiler(1024).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        var h = p.beginScope("hot");
        h.end();
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: HotPath 1M" {
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        var hp = HotPath.start();
        hp.end();
    }
    try testing.expect(timer.read() < 1_000_000_000);
}

test "perf: profiler nested scope 50K" {
    var p = Profiler(64).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 50_000) : (i += 1) {
        var outer = p.beginScope("outer");
        var inner = p.beginScope("inner");
        inner.end();
        outer.end();
    }
    try testing.expect(timer.read() < 200_000_000);
    try testing.expectEqual(@as(u32, 2), p.scopeCount());
}

test "perf: profiler many unique scopes" {
    var p = Profiler(1024).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1024) : (i += 1) {
        var buf: [8]u8 = undefined;
        const name = std.fmt.bufPrint(&buf, "s{d}", .{i}) catch continue;
        var h = p.beginScope(name);
        h.end();
    }
    try testing.expect(timer.read() < 200_000_000);
    try testing.expectEqual(@as(u32, 1024), p.scopeCount());
}

test "perf: HotPath vs manual timing" {
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        var hp = HotPath.start();
        std.mem.doNotOptimizeAway(i);
        hp.end();
        std.mem.doNotOptimizeAway(hp.elapsed());
    }
    try testing.expect(timer.read() < 500_000_000);
}

test "perf: min/max tracking" {
    var p = Profiler(64).init();
    var h1 = p.beginScope("tracker");
    h1.end();
    var h2 = p.beginScope("tracker");
    h2.end();
    const scope = p.getScope("tracker").?;
    try testing.expect(scope.min_ns <= scope.max_ns);
    try testing.expectEqual(@as(u64, 2), scope.call_count);
}

test "regression: overflow scope gets maxInt idx" {
    var p = Profiler(2).init();
    _ = p.beginScope("a");
    _ = p.beginScope("b");
    var h = p.beginScope("c");
    h.end();
    try testing.expectEqual(@as(u32, 2), p.scopeCount());
}

test "regression: overflow scope does not corrupt scope 0" {
    var p = Profiler(2).init();
    {
        var h = p.beginScope("first");
        h.end();
    }
    {
        var h = p.beginScope("second");
        h.end();
    }
    {
        var h = p.beginScope("overflow");
        h.end();
    }
    const scope0 = p.getScope("first").?;
    try testing.expectEqual(@as(u64, 1), scope0.call_count);
    const scope1 = p.getScope("second").?;
    try testing.expectEqual(@as(u64, 1), scope1.call_count);
}

test "regression: record with invalid idx is no-op" {
    var p = Profiler(4).init();
    p.record(std.math.maxInt(u32), 100);
    p.record(9999, 100);
    try testing.expectEqual(@as(u32, 0), p.scopeCount());
}

test "regression: findOrCreateScope deduplicates" {
    var p = Profiler(64).init();
    _ = p.beginScope("dup");
    _ = p.beginScope("dup");
    _ = p.beginScope("dup");
    try testing.expectEqual(@as(u32, 1), p.scopeCount());
}

test "perf: profiler overflow handling 10K" {
    var p = Profiler(4).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 10_000) : (i += 1) {
        var buf: [8]u8 = undefined;
        const name = std.fmt.bufPrint(&buf, "s{d}", .{i}) catch continue;
        var h = p.beginScope(name);
        h.end();
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 50_000_000);
    try testing.expectEqual(@as(u32, 4), p.scopeCount());
}

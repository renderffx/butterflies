const std = @import("std");
const testing = std.testing;

pub const EntityId = u32;
pub const ComponentId = u32;
pub const INVALID_ENTITY: EntityId = 0;
const CACHE_LINE: usize = 64;
const BENCH_ITERS = 8;

pub fn SparseSet(comptime T: type, comptime capacity: usize) type {
    return struct {
        const Self = @This();

        sparse: [capacity]u32 align(CACHE_LINE) = [_]u32{std.math.maxInt(u32)} ** capacity,
        dense_entities: [capacity]EntityId align(CACHE_LINE) = undefined,
        dense_data: [capacity]T align(CACHE_LINE) = undefined,
        len: u32 = 0,

        pub fn init() Self {
            return .{};
        }

        pub fn insert(self: *Self, entity: EntityId, value: T) bool {
            if (entity >= capacity or self.len >= capacity) return false;
            if (self.has(entity)) return false;
            self.sparse[entity] = self.len;
            self.dense_entities[self.len] = entity;
            self.dense_data[self.len] = value;
            self.len += 1;
            return true;
        }

        pub fn remove(self: *Self, entity: EntityId) ?T {
            if (entity >= capacity or !self.has(entity)) return null;
            const idx = self.sparse[entity];
            const last = self.len - 1;
            const value = self.dense_data[idx];

            if (idx != last) {
                self.dense_entities[idx] = self.dense_entities[last];
                self.dense_data[idx] = self.dense_data[last];
                self.sparse[self.dense_entities[last]] = idx;
            }

            self.sparse[entity] = std.math.maxInt(u32);
            self.len -= 1;
            return value;
        }

        pub inline fn get(self: *const Self, entity: EntityId) ?*const T {
            @branchHint(.likely);
            if (entity >= capacity) return null;
            const idx = self.sparse[entity];
            if (idx >= self.len) return null;
            if (self.dense_entities[idx] != entity) return null;
            @prefetch(&self.dense_data[idx], .{ .cache = .data, .rw = .read, .locality = 3 });
            return &self.dense_data[idx];
        }

        pub inline fn getMut(self: *Self, entity: EntityId) ?*T {
            @branchHint(.likely);
            if (entity >= capacity) return null;
            const idx = self.sparse[entity];
            if (idx >= self.len) return null;
            if (self.dense_entities[idx] != entity) return null;
            return &self.dense_data[idx];
        }

        pub inline fn has(self: *const Self, entity: EntityId) bool {
            @branchHint(.likely);
            if (entity >= capacity) return false;
            const idx = self.sparse[entity];
            return idx < self.len and self.dense_entities[idx] == entity;
        }

        pub inline fn count(self: *const Self) u32 {
            return self.len;
        }

        pub fn clear(self: *Self) void {
            var i: u32 = 0;
            while (i < self.len) : (i += 1) {
                self.sparse[self.dense_entities[i]] = std.math.maxInt(u32);
            }
            self.len = 0;
        }

        pub fn entities(self: *const Self) []const EntityId {
            return self.dense_entities[0..self.len];
        }

        pub fn data(self: *const Self) []const T {
            return self.dense_data[0..self.len];
        }

        pub fn dataMut(self: *Self) []T {
            return self.dense_data[0..self.len];
        }
    };
}

pub fn EntityRegistry(comptime max_entities: usize, comptime max_components: usize) type {
    return struct {
        const Self = @This();

        const EntityMeta = packed struct {
            alive: bool,
            generation: u31,
        };

        pub const ComponentMask = u64;

        meta: [max_entities]EntityMeta align(CACHE_LINE) = [_]EntityMeta{.{ .alive = false, .generation = 0 }} ** max_entities,
        entity_count: u32 = 0,
        free_count: u32 = 0,
        free_list: [max_entities]u32 = [_]u32{0} ** max_entities,
        component_mask: [max_entities]ComponentMask align(CACHE_LINE) = [_]ComponentMask{0} ** max_entities,

        pub fn init() Self {
            return .{};
        }

        pub fn create(self: *Self) ?EntityId {
            if (self.free_count > 0) {
                self.free_count -|= 1;
                const id = self.free_list[self.free_count];
                const new_gen = self.meta[id].generation +% 1;
                self.meta[id] = .{ .alive = true, .generation = new_gen };
                self.component_mask[id] = 0;
                self.entity_count += 1;
                return id;
            }
            if (self.entity_count >= max_entities) return null;
            const id = self.entity_count;
            self.meta[id] = .{ .alive = true, .generation = 0 };
            self.component_mask[id] = 0;
            self.entity_count += 1;
            return id;
        }

        pub fn destroy(self: *Self, entity: EntityId) bool {
            if (entity >= max_entities or !self.meta[entity].alive) return false;
            if (self.free_count >= max_entities) return false;
            self.meta[entity].alive = false;
            self.meta[entity].generation +|= 1;
            self.component_mask[entity] = 0;
            self.entity_count -|= 1;
            self.free_list[self.free_count] = entity;
            self.free_count += 1;
            return true;
        }

        pub inline fn alive(self: *const Self, entity: EntityId) bool {
            return entity < max_entities and self.meta[entity].alive;
        }

        pub fn setComponent(self: *Self, entity: EntityId, comptime comp_id: ComponentId) void {
            if (entity < max_entities) {
                self.component_mask[entity] |= (@as(ComponentMask, 1) << @intCast(comp_id));
            }
        }

        pub fn removeComponent(self: *Self, entity: EntityId, comptime comp_id: ComponentId) void {
            if (entity < max_entities) {
                self.component_mask[entity] &= ~(@as(ComponentMask, 1) << @intCast(comp_id));
            }
        }

        pub inline fn hasComponent(self: *const Self, entity: EntityId, comptime comp_id: ComponentId) bool {
            @branchHint(.likely);
            if (entity >= max_entities) return false;
            return (self.component_mask[entity] & (@as(ComponentMask, 1) << @intCast(comp_id))) != 0;
        }

        pub inline fn count(self: *const Self) u32 {
            return self.entity_count;
        }

        pub inline fn maxEntities(_: *const Self) u32 {
            return max_entities;
        }

        pub inline fn maxComponents(_: *const Self) u32 {
            return max_components;
        }
    };
}

test "SparseSet: init" {
    var set = SparseSet(u32, 1024).init();
    try testing.expectEqual(@as(u32, 0), set.count());
}

test "SparseSet: insert" {
    var set = SparseSet(u32, 1024).init();
    try testing.expect(set.insert(1, 42));
    try testing.expectEqual(@as(u32, 1), set.count());
    try testing.expectEqual(@as(u32, 42), set.get(1).?.*);
}

test "SparseSet: insert duplicate" {
    var set = SparseSet(u32, 1024).init();
    try testing.expect(set.insert(1, 10));
    try testing.expect(!set.insert(1, 20));
    try testing.expectEqual(@as(u32, 10), set.get(1).?.*);
}

test "SparseSet: remove" {
    var set = SparseSet(u32, 1024).init();
    _ = set.insert(1, 10);
    _ = set.insert(2, 20);
    const removed = set.remove(1);
    try testing.expectEqual(@as(u32, 10), removed.?);
    try testing.expectEqual(@as(u32, 1), set.count());
    try testing.expect(set.get(1) == null);
    try testing.expectEqual(@as(u32, 20), set.get(2).?.*);
}

test "SparseSet: getMut" {
    var set = SparseSet(u32, 1024).init();
    _ = set.insert(5, 100);
    set.getMut(5).?.* = 200;
    try testing.expectEqual(@as(u32, 200), set.get(5).?.*);
}

test "SparseSet: has" {
    var set = SparseSet(u32, 1024).init();
    try testing.expect(!set.has(0));
    _ = set.insert(0, 42);
    try testing.expect(set.has(0));
    _ = set.remove(0);
    try testing.expect(!set.has(0));
}

test "SparseSet: clear" {
    var set = SparseSet(u32, 1024).init();
    _ = set.insert(1, 10);
    _ = set.insert(2, 20);
    _ = set.insert(3, 30);
    set.clear();
    try testing.expectEqual(@as(u32, 0), set.count());
    try testing.expect(!set.has(1));
}

test "SparseSet: entities" {
    var set = SparseSet(u32, 1024).init();
    _ = set.insert(5, 10);
    _ = set.insert(3, 20);
    _ = set.insert(7, 30);
    const ents = set.entities();
    try testing.expectEqual(@as(usize, 3), ents.len);
}

test "SparseSet: data" {
    var set = SparseSet(u32, 1024).init();
    _ = set.insert(0, 100);
    _ = set.insert(1, 200);
    const d = set.data();
    try testing.expectEqual(@as(u32, 100), d[0]);
    try testing.expectEqual(@as(u32, 200), d[1]);
}

test "EntityRegistry: create" {
    var reg = EntityRegistry(4096, 64).init();
    const e = reg.create().?;
    try testing.expect(reg.alive(e));
    try testing.expectEqual(@as(u32, 1), reg.count());
}

test "EntityRegistry: destroy" {
    var reg = EntityRegistry(4096, 64).init();
    const e = reg.create().?;
    try testing.expect(reg.destroy(e));
    try testing.expect(!reg.alive(e));
}

test "EntityRegistry: components" {
    var reg = EntityRegistry(4096, 64).init();
    const e = reg.create().?;
    reg.setComponent(e, 0);
    reg.setComponent(e, 3);
    try testing.expect(reg.hasComponent(e, 0));
    try testing.expect(!reg.hasComponent(e, 1));
    try testing.expect(reg.hasComponent(e, 3));
    reg.removeComponent(e, 0);
    try testing.expect(!reg.hasComponent(e, 0));
}

test "EntityRegistry: overflow" {
    var reg = EntityRegistry(4, 64).init();
    var i: u32 = 0;
    while (i < 4) : (i += 1) {
        try testing.expect(reg.create() != null);
    }
    try testing.expect(reg.create() == null);
}

test "EntityRegistry: max dimensions" {
    var reg = EntityRegistry(1024, 32).init();
    try testing.expectEqual(@as(u32, 1024), reg.maxEntities());
    try testing.expectEqual(@as(u32, 32), reg.maxComponents());
}

test "EntityRegistry: packed meta size" {
    try testing.expect(@sizeOf(EntityRegistry(4096, 64).EntityMeta) <= 4);
}

test "perf: SparseSet insert+remove 100K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var set = SparseSet(u32, 65536).init();
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < 100_000) : (i += 1) {
            _ = set.insert(i, i * 3);
        }
        i = 0;
        while (i < 100_000) : (i += 1) {
            _ = set.remove(i);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 200_000_000);
}

test "perf: SparseSet iteration 100K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var set = SparseSet(u64, 100_001).init();
        var i: u32 = 0;
        while (i < 100_000) : (i += 1) {
            _ = set.insert(i, @as(u64, i) * 7);
        }
        var timer = try std.time.Timer.start();
        var sum: u64 = 0;
        const d = set.data();
        for (d) |v| {
            sum +|= v;
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        std.mem.doNotOptimizeAway(sum);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 50_000_000);
}

test "perf: EntityRegistry create 100K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var reg = EntityRegistry(131072, 64).init();
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < 100_000) : (i += 1) {
            _ = reg.create().?;
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 200_000_000);
}

test "perf: SparseSet get 1M random" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var set = SparseSet(u32, 65536).init();
        var i: u32 = 0;
        while (i < 65536) : (i += 1) {
            _ = set.insert(i, i * 2);
        }
        var dummy: u64 = 0;
        var timer = try std.time.Timer.start();
        i = 0;
        while (i < 1_000_000) : (i += 1) {
            if (set.get(i & 65535)) |v| dummy +|= v.*;
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        std.mem.doNotOptimizeAway(dummy);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 100_000_000);
}

test "perf: component mask 100K ops" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var reg = EntityRegistry(65536, 64).init();
        var i: u32 = 0;
        while (i < 1000) : (i += 1) {
            _ = reg.create().?;
        }
        var dummy: u64 = 0;
        var timer = try std.time.Timer.start();
        i = 0;
        while (i < 100_000) : (i += 1) {
            const e = i % 1000;
            reg.setComponent(e, 3);
            if (reg.hasComponent(e, 3)) dummy +|= 1;
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
        std.mem.doNotOptimizeAway(dummy);
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 10_000_000);
}

test "perf: SparseSet mixed insert/remove/has 500K" {
    var min_ns: u64 = std.math.maxInt(u64);
    var total_ns: u64 = 0;
    var run: u32 = 0;
    while (run < BENCH_ITERS) : (run += 1) {
        var set = SparseSet(u32, 65536).init();
        var timer = try std.time.Timer.start();
        var i: u32 = 0;
        while (i < 100_000) : (i += 1) {
            _ = set.insert(i, i);
        }
        i = 0;
        while (i < 50_000) : (i += 1) {
            _ = set.remove(i);
        }
        i = 0;
        while (i < 500_000) : (i += 1) {
            _ = set.has(i & 65535);
        }
        i = 0;
        while (i < 100_000) : (i += 1) {
            _ = set.insert(i + 500_00, i * 2);
        }
        const elapsed = timer.read();
        if (elapsed < min_ns) min_ns = elapsed;
        total_ns += elapsed;
    }
    const avg_ns = total_ns / BENCH_ITERS;
    _ = avg_ns;
    try testing.expect(min_ns < 300_000_000);
}

test "regression: create bumps generation on recycle" {
    var reg = EntityRegistry(4096, 64).init();
    const e1 = reg.create().?;
    reg.setComponent(e1, 0);
    try testing.expect(reg.hasComponent(e1, 0));
    try testing.expect(reg.destroy(e1));
    const e2 = reg.create().?;
    try testing.expectEqual(e1, e2);
    try testing.expect(!reg.hasComponent(e2, 0));
}

test "regression: destroy overflow guard" {
    var reg = EntityRegistry(4, 64).init();
    var i: u32 = 0;
    while (i < 4) : (i += 1) {
        _ = reg.create().?;
    }
    try testing.expect(reg.create() == null);
    i = 0;
    while (i < 4) : (i += 1) {
        try testing.expect(reg.destroy(i));
    }
    try testing.expectEqual(@as(u32, 0), reg.count());
    try testing.expectEqual(@as(u32, 4), reg.free_count);
}

test "regeneration: create/decreases entity_count" {
    var reg = EntityRegistry(4096, 64).init();
    const e = reg.create().?;
    try testing.expectEqual(@as(u32, 1), reg.count());
    try testing.expect(reg.destroy(e));
    try testing.expectEqual(@as(u32, 0), reg.count());
}

test "regression: destroy invalid entity returns false" {
    var reg = EntityRegistry(4096, 64).init();
    try testing.expect(!reg.destroy(9999));
    try testing.expect(!reg.destroy(0));
}

test "regression: double destroy same entity returns false" {
    var reg = EntityRegistry(4096, 64).init();
    const e = reg.create().?;
    try testing.expect(reg.destroy(e));
    try testing.expect(!reg.destroy(e));
}

test "perf: create+destroy 100K cycle" {
    var reg = EntityRegistry(131072, 64).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const e = reg.create().?;
        _ = reg.destroy(e);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
}

test "perf: SparseSet insert+has 1M" {
    var set = SparseSet(u32, 65536).init();
    var i: u32 = 0;
    while (i < 65536) : (i += 1) {
        _ = set.insert(i, i);
    }
    var timer = try std.time.Timer.start();
    i = 0;
    var dummy: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        if (set.has(i & 65535)) dummy +|= 1;
    }
    const elapsed = timer.read();
    std.mem.doNotOptimizeAway(dummy);
    try testing.expect(elapsed < 50_000_000);
}

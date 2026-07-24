const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub fn SlotMap(comptime T: type, comptime capacity: usize) type {
    return struct {
        const Self = @This();

        pub const Handle = struct {
            index: u32,
            generation: u32,
        };

        const Slot = struct {
            value: T = undefined,
            generation: u32 = 0,
            alive: bool = false,
        };

        slots: [capacity]Slot align(CACHE_LINE) = [_]Slot{.{}} ** capacity,
        free_list: [capacity]u32 = undefined,
        free_count: u32 = 0,
        len: u32 = 0,

        pub fn init() Self {
            @setEvalBranchQuota(capacity + 1000);
            var self = Self{};
            comptime var i: u32 = 0;
            inline while (i < capacity) : (i += 1) {
                self.free_list[capacity - 1 - i] = i;
            }
            self.free_count = capacity;
            return self;
        }

        pub fn setup(self: *Self) void {
            @setEvalBranchQuota(capacity + 1000);
            comptime var i: u32 = 0;
            inline while (i < capacity) : (i += 1) {
                self.free_list[capacity - 1 - i] = i;
            }
            self.free_count = capacity;
        }

        pub fn insert(self: *Self, value: T) ?Handle {
            if (self.free_count == 0) {
                @branchHint(.unlikely);
                return null;
            }
            self.free_count -= 1;
            const idx = self.free_list[self.free_count];
            const gen = self.slots[idx].generation;
            self.slots[idx] = .{
                .value = value,
                .generation = gen,
                .alive = true,
            };
            self.len += 1;
            return .{ .index = idx, .generation = gen };
        }

        pub fn get(self: *const Self, handle: Handle) ?*const T {
            if (handle.index >= capacity) {
                @branchHint(.unlikely);
                return null;
            }
            const slot = &self.slots[handle.index];
            if (!slot.alive or slot.generation != handle.generation) {
                @branchHint(.unlikely);
                return null;
            }
            return &slot.value;
        }

        pub fn getMut(self: *Self, handle: Handle) ?*T {
            if (handle.index >= capacity) {
                @branchHint(.unlikely);
                return null;
            }
            const slot = &self.slots[handle.index];
            if (!slot.alive or slot.generation != handle.generation) {
                @branchHint(.unlikely);
                return null;
            }
            return &slot.value;
        }

        pub fn remove(self: *Self, handle: Handle) ?T {
            if (handle.index >= capacity) {
                @branchHint(.unlikely);
                return null;
            }
            const slot = &self.slots[handle.index];
            if (!slot.alive or slot.generation != handle.generation) {
                @branchHint(.unlikely);
                return null;
            }
            const value = slot.value;
            slot.alive = false;
            slot.generation +|= 1;
            self.free_list[self.free_count] = handle.index;
            self.free_count += 1;
            self.len -= 1;
            return value;
        }

        pub fn contains(self: *const Self, handle: Handle) bool {
            if (handle.index >= capacity) return false;
            const slot = &self.slots[handle.index];
            return slot.alive and slot.generation == handle.generation;
        }

        pub fn count(self: *const Self) u32 {
            return self.len;
        }

        pub fn isFull(self: *const Self) bool {
            return self.free_count == 0;
        }

        pub fn isEmpty(self: *const Self) bool {
            return self.len == 0;
        }

        pub fn clear(self: *Self) void {
            @setEvalBranchQuota(capacity + 1000);
            comptime var i: u32 = 0;
            inline while (i < capacity) : (i += 1) {
                self.slots[i].alive = false;
                self.slots[i].generation +|= 1;
                self.free_list[capacity - 1 - i] = i;
            }
            self.free_count = capacity;
            self.len = 0;
        }

        pub fn iterator(self: *const Self) Iterator {
            return .{
                .map = self,
                .index = 0,
                .emitted = 0,
            };
        }

        pub const Iterator = struct {
            map: *const Self,
            index: u32,
            emitted: u32,

            pub fn next(self: *Iterator) ?struct { handle: Handle, value: *const T } {
                while (self.index < capacity and self.emitted < self.map.len) {
                    const i = self.index;
                    self.index += 1;
                    if (self.index < capacity) {
                        @prefetch(&self.map.slots[self.index], .{ .cache = .data, .rw = .read, .locality = 1 });
                    }
                    if (self.map.slots[i].alive) {
                        self.emitted += 1;
                        return .{
                            .handle = .{ .index = i, .generation = self.map.slots[i].generation },
                            .value = &self.map.slots[i].value,
                        };
                    }
                }
                return null;
            }
        };
    };
}

test "insert and get" {
    var map = SlotMap(u32, 1024).init();
    const h = map.insert(42).?;
    const val = map.get(h);
    try testing.expect(val != null);
    try testing.expectEqual(@as(u32, 42), val.?.*);
}

test "insert many" {
    var map = SlotMap(u32, 1024).init();
    var i: u32 = 0;
    while (i < 1024) : (i += 1) {
        const h = map.insert(i);
        try testing.expect(h != null);
    }
    try testing.expect(map.isFull());
    try testing.expectEqual(@as(u32, 1024), map.count());
}

test "remove" {
    var map = SlotMap(u32, 1024).init();
    const h = map.insert(42).?;
    const removed = map.remove(h);
    try testing.expect(removed != null);
    try testing.expectEqual(@as(u32, 42), removed.?);
    try testing.expectEqual(@as(u32, 0), map.count());
    try testing.expect(map.get(h) == null);
}

test "handle generation safety" {
    var map = SlotMap(u32, 1024).init();
    const h1 = map.insert(42).?;
    _ = map.remove(h1);
    const h2 = map.insert(99).?;
    try testing.expect(map.get(h1) == null);
    try testing.expect(map.get(h2) != null);
    try testing.expectEqual(@as(u32, 99), map.get(h2).?.*);
}

test "getMut" {
    var map = SlotMap(u32, 1024).init();
    const h = map.insert(10).?;
    const ptr = map.getMut(h);
    try testing.expect(ptr != null);
    ptr.?.* = 20;
    try testing.expectEqual(@as(u32, 20), map.get(h).?.*);
}

test "contains" {
    var map = SlotMap(u32, 1024).init();
    const h = map.insert(1).?;
    try testing.expect(map.contains(h));
    _ = map.remove(h);
    try testing.expect(!map.contains(h));
}

test "clear" {
    var map = SlotMap(u32, 1024).init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        _ = map.insert(i);
    }
    map.clear();
    try testing.expect(map.isEmpty());
    try testing.expectEqual(@as(u32, 0), map.count());
}

test "reuse after clear" {
    var map = SlotMap(u32, 4).init();
    var handles: [4]SlotMap(u32, 4).Handle = undefined;
    var i: u32 = 0;
    while (i < 4) : (i += 1) {
        handles[i] = map.insert(i).?;
    }
    map.clear();
    i = 0;
    while (i < 4) : (i += 1) {
        const h = map.insert(i * 10);
        try testing.expect(h != null);
    }
    try testing.expectEqual(@as(u32, 4), map.count());
}

test "iterator" {
    var map = SlotMap(u32, 1024).init();
    _ = map.insert(10);
    _ = map.insert(20);
    _ = map.insert(30);

    var sum: u32 = 0;
    var it = map.iterator();
    while (it.next()) |item| {
        sum += item.value.*;
    }
    try testing.expectEqual(@as(u32, 60), sum);
}

test "iterator after remove" {
    var map = SlotMap(u32, 1024).init();
    const h1 = map.insert(10).?;
    _ = map.insert(20);
    _ = map.insert(30);
    _ = map.remove(h1);

    var count: u32 = 0;
    var it = map.iterator();
    while (it.next()) |_| {
        count += 1;
    }
    try testing.expectEqual(@as(u32, 2), count);
}

test "overflow" {
    var map = SlotMap(u32, 4).init();
    var i: u32 = 0;
    while (i < 4) : (i += 1) {
        try testing.expect(map.insert(i) != null);
    }
    try testing.expect(map.insert(99) == null);
}

test "perf: insert + remove 100K" {
    var map = SlotMap(u32, 65536).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const h = map.insert(i).?;
        _ = map.remove(h);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: iterate 100K slots" {
    var map = SlotMap(u32, 65536).init();
    var i: u32 = 0;
    while (i < 50_000) : (i += 1) {
        _ = map.insert(i);
    }
    var timer = try std.time.Timer.start();
    var sum: u64 = 0;
    var it = map.iterator();
    while (it.next()) |item| {
        sum +|= item.value.*;
    }
    try testing.expect(timer.read() < 100_000_000);
    std.mem.doNotOptimizeAway(sum);
}

test "perf: 100K random access" {
    var map = SlotMap(u32, 65536).init();
    var handles: [65536]SlotMap(u32, 65536).Handle = undefined;
    var i: u32 = 0;
    while (i < 65536) : (i += 1) {
        handles[i] = map.insert(i).?;
    }
    var timer = try std.time.Timer.start();
    i = 0;
    while (i < 100_000) : (i += 1) {
        _ = map.get(handles[i & 65535]);
    }
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: batch insert 64K" {
    var map = SlotMap(u64, 65536).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 65536) : (i += 1) {
        _ = map.insert(@as(u64, i) * 37);
    }
    try testing.expect(timer.read() < 100_000_000);
    try testing.expectEqual(@as(u32, 65536), map.count());
}

test "perf: insert/remove/contains cycle 50K" {
    var map = SlotMap(u32, 65536).init();
    var handles: [65536]SlotMap(u32, 65536).Handle = undefined;
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 65536) : (i += 1) {
        handles[i] = map.insert(i).?;
    }
    i = 0;
    while (i < 65536) : (i += 1) {
        _ = map.contains(handles[i]);
    }
    i = 0;
    while (i < 65536) : (i += 1) {
        _ = map.remove(handles[i]);
    }
    try testing.expect(timer.read() < 200_000_000);
    try testing.expectEqual(@as(u32, 0), map.count());
}

test "perf: iterator full scan 50K" {
    var map = SlotMap(u32, 65536).init();
    var i: u32 = 0;
    while (i < 65536) : (i += 1) {
        _ = map.insert(i);
    }
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 100) : (j += 1) {
        var it = map.iterator();
        var sum: u32 = 0;
        while (it.next()) |item| {
            sum +|= item.value.*;
        }
        std.mem.doNotOptimizeAway(sum);
    }
    try testing.expect(timer.read() < 500_000_000);
}

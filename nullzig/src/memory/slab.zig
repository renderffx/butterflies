const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub fn SlabAllocator(comptime object_size: usize, comptime capacity: usize) type {
    @setEvalBranchQuota(capacity + 200);
    return struct {
        const Self = @This();

        storage: [capacity]Object align(CACHE_LINE) = undefined,
        free_list: [capacity]u32 = undefined,
        free_count: u32 = 0,
        allocated: u32 = 0,
        is_allocated: [capacity]bool = [_]bool{false} ** capacity,

        const Object = extern struct {
            data: [object_size]u8 align(CACHE_LINE) = undefined,
        };

        pub fn init() Self {
            @setEvalBranchQuota(capacity + 200);
            var self = Self{};
            var i: u32 = 0;
            while (i < capacity) : (i += 1) {
                self.free_list[capacity - 1 - i] = i;
            }
            self.free_count = capacity;
            return self;
        }

        pub fn alloc(self: *Self) ?*u8 {
            @branchHint(.likely);
            if (self.free_count == 0) return null;
            self.free_count -= 1;
            const idx = self.free_list[self.free_count];
            self.allocated += 1;
            self.is_allocated[idx] = true;
            return @ptrCast(&self.storage[idx]);
        }

        pub fn free(self: *Self, ptr: *u8) void {
            const base = @as([*]u8, @ptrCast(&self.storage));
            const ptr_int = @intFromPtr(ptr);
            const base_int = @intFromPtr(base);
            if (ptr_int < base_int) return;
            const offset = ptr_int - base_int;
            if (offset >= @sizeOf([capacity]Object)) return;
            const idx: u32 = @intCast(offset / @sizeOf(Object));
            if (idx >= capacity) return;
            if (self.allocated == 0) return;
            if (!self.is_allocated[idx]) return;
            self.is_allocated[idx] = false;
            self.allocated -|= 1;
            self.free_list[self.free_count] = idx;
            self.free_count += 1;
        }

        pub fn isFull(self: *const Self) bool {
            return self.free_count == 0;
        }

        pub fn isEmpty(self: *const Self) bool {
            return self.free_count == capacity;
        }

        pub fn available(self: *const Self) u32 {
            return self.free_count;
        }

        pub fn reset(self: *Self) void {
            self.allocated = 0;
            self.free_count = capacity;
            @memset(&self.is_allocated, false);
            var i: u32 = 0;
            while (i < capacity) : (i += 1) {
                self.free_list[capacity - 1 - i] = i;
            }
        }

        pub fn setup(self: *Self) void {
            @setEvalBranchQuota(capacity + 200);
            self.allocated = 0;
            self.free_count = capacity;
            @memset(&self.is_allocated, false);
            var i: u32 = 0;
            while (i < capacity) : (i += 1) {
                self.free_list[capacity - 1 - i] = i;
            }
        }
    };
}

pub fn TypedSlab(comptime T: type, comptime capacity: usize) type {
    @setEvalBranchQuota(capacity + 200);
    const Size = @sizeOf(T);

    return struct {
        const Self = @This();
        const Inner = SlabAllocator(Size, capacity);

        inner: Inner = Inner.init(),

        pub fn init() Self {
            @setEvalBranchQuota(capacity + 200);
            return .{ .inner = Inner.init() };
        }

        pub fn create(self: *Self) ?*T {
            const ptr = self.inner.alloc() orelse return null;
            return @ptrCast(@alignCast(ptr));
        }

        pub fn destroy(self: *Self, ptr: *T) void {
            self.inner.free(@ptrCast(ptr));
        }

        pub fn isFull(self: *const Self) bool {
            return self.inner.isFull();
        }

        pub fn isEmpty(self: *const Self) bool {
            return self.inner.isEmpty();
        }

        pub fn available(self: *const Self) u32 {
            return self.inner.available();
        }

        pub fn reset(self: *Self) void {
            self.inner.reset();
        }

        pub fn setup(self: *Self) void {
            self.inner.setup();
        }

        fn free(self: *Self, ptr: *u8) void {
            self.inner.free(ptr);
        }
    };
}

test "init" {
    var slab = SlabAllocator(64, 1024).init();
    try testing.expectEqual(@as(u32, 1024), slab.available());
    try testing.expect(slab.isEmpty());
    try testing.expect(!slab.isFull());
}

test "alloc one" {
    var slab = SlabAllocator(64, 1024).init();
    const ptr = slab.alloc();
    try testing.expect(ptr != null);
    try testing.expectEqual(@as(u32, 1023), slab.available());
    try testing.expect(!slab.isEmpty());
}

test "alloc fills up" {
    var slab = SlabAllocator(32, 4).init();
    const p1 = slab.alloc().?;
    const p2 = slab.alloc().?;
    const p3 = slab.alloc().?;
    const p4 = slab.alloc().?;
    try testing.expect(slab.isFull());
    try testing.expect(slab.alloc() == null);
    slab.free(p1);
    try testing.expect(!slab.isFull());
    slab.free(p2);
    slab.free(p3);
    slab.free(p4);
    try testing.expect(slab.isEmpty());
}

test "alloc and free" {
    var slab = SlabAllocator(128, 256).init();
    var ptrs: [256]*u8 = undefined;
    var i: u32 = 0;
    while (i < 256) : (i += 1) {
        ptrs[i] = slab.alloc() orelse unreachable;
    }
    try testing.expect(slab.isFull());
    i = 0;
    while (i < 256) : (i += 1) {
        slab.free(ptrs[i]);
    }
    try testing.expect(slab.isEmpty());
}

test "free reuse" {
    var slab = SlabAllocator(64, 4).init();
    const p1 = slab.alloc().?;
    slab.free(p1);
    const p2 = slab.alloc().?;
    try testing.expectEqual(@intFromPtr(p1), @intFromPtr(p2));
}

test "reset" {
    var slab = SlabAllocator(64, 1024).init();
    _ = slab.alloc().?;
    _ = slab.alloc().?;
    _ = slab.alloc().?;
    try testing.expectEqual(@as(u32, 1021), slab.available());
    slab.reset();
    try testing.expectEqual(@as(u32, 1024), slab.available());
    try testing.expect(slab.isEmpty());
}

test "TypedSlab: create and destroy" {
    const Node = struct {
        value: u32,
        next: ?*anyopaque = null,
    };
    var slab = TypedSlab(Node, 1024).init();
    const n = slab.create().?;
    n.value = 42;
    try testing.expectEqual(@as(u32, 42), n.value);
    slab.destroy(n);
    try testing.expect(slab.isEmpty());
}

test "TypedSlab: many creates" {
    const Item = struct { x: f32, y: f32 };
    var slab = TypedSlab(Item, 100).init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        const item = slab.create().?;
        item.x = @floatFromInt(i);
        item.y = @floatFromInt(i * 2);
    }
    try testing.expect(slab.isFull());
    try testing.expectEqual(@as(u32, 0), slab.available());
}

test "TypedSlab: reset" {
    const Val = struct { v: u64 };
    var slab = TypedSlab(Val, 64).init();
    var i: u32 = 0;
    while (i < 32) : (i += 1) {
        _ = slab.create().?;
    }
    slab.reset();
    try testing.expectEqual(@as(u32, 64), slab.available());
}

test "perf: alloc + free 1M" {
    var slab = SlabAllocator(64, 65536).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        const p = slab.alloc() orelse {
            slab.reset();
            continue;
        };
        slab.free(p);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: alloc all then free all 10K cycles" {
    var slab = SlabAllocator(32, 4096).init();
    var timer = try std.time.Timer.start();
    var cycle: u32 = 0;
    while (cycle < 10_000) : (cycle += 1) {
        var j: u32 = 0;
        while (j < 4096) : (j += 1) {
            _ = slab.alloc().?;
        }
        slab.reset();
    }
    try testing.expect(timer.read() < 5_000_000_000);
}

test "perf: 100K typed alloc+free" {
    const Item = struct { x: f32, y: f32, z: f32 };
    var slab = TypedSlab(Item, 16384).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const ptr = slab.create().?;
        ptr.x = 1.0;
        ptr.y = 2.0;
        ptr.z = 3.0;
        slab.destroy(ptr);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
}

test "perf: interleaved alloc free 200K" {
    var slab = SlabAllocator(128, 32768).init();
    var ptrs: [1024]?*u8 = [_]?*u8{null} ** 1024;
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 200_000) : (i += 1) {
        const slot = i % 1024;
        if (ptrs[slot]) |old| {
            slab.free(old);
        }
        ptrs[slot] = slab.alloc() orelse {
            slab.reset();
            @memset(&ptrs, null);
            continue;
        };
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

test "regression: double free is ignored" {
    var slab = SlabAllocator(64, 4).init();
    const p = slab.alloc().?;
    slab.free(p);
    try testing.expectEqual(@as(u32, 4), slab.available());
    slab.free(p);
    try testing.expectEqual(@as(u32, 4), slab.available());
    try testing.expect(slab.isEmpty());
}

test "regression: invalid pointer free is ignored" {
    var slab = SlabAllocator(64, 4).init();
    var fake: [64]u8 align(CACHE_LINE) = undefined;
    slab.free(@ptrCast(&fake));
    try testing.expectEqual(@as(u32, 4), slab.available());
}

test "regression: out-of-range pointer free is ignored" {
    var slab = SlabAllocator(64, 4).init();
    const p = slab.alloc().?;
    const base = @as([*]u8, @ptrCast(p));
    const oob_ptr: *u8 = @ptrFromInt(@intFromPtr(base) + 99999);
    slab.free(oob_ptr);
    try testing.expectEqual(@as(u32, 3), slab.available());
}

test "regression: free then alloc reuses slot" {
    var slab = SlabAllocator(64, 4).init();
    const p1 = slab.alloc().?;
    slab.free(p1);
    const p2 = slab.alloc().?;
    try testing.expectEqual(@intFromPtr(p1), @intFromPtr(p2));
    try testing.expectEqual(@as(u32, 3), slab.available());
}

test "regression: alloc after double free still works" {
    var slab = SlabAllocator(64, 4).init();
    const p = slab.alloc().?;
    slab.free(p);
    slab.free(p);
    const p2 = slab.alloc();
    try testing.expect(p2 != null);
    try testing.expectEqual(@as(u32, 3), slab.available());
    slab.free(p2.?);
    try testing.expectEqual(@as(u32, 4), slab.available());
}

test "regression: TypedSlab double free ignored" {
    const Item = struct { v: u32 };
    var slab = TypedSlab(Item, 4).init();
    const p = slab.create().?;
    slab.destroy(p);
    slab.destroy(p);
    try testing.expect(slab.isEmpty());
}

test "perf: alloc+free 1M with double-free attempts" {
    var slab = SlabAllocator(64, 65536).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        const p = slab.alloc() orelse {
            slab.reset();
            continue;
        };
        slab.free(p);
        slab.free(p);
    }
    try testing.expect(timer.read() < 300_000_000);
}

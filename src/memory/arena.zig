const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub fn ArenaAllocator(comptime block_size: usize) type {
    return struct {
        const Self = @This();

        const Block = struct {
            data: [block_size]u8 align(CACHE_LINE) = undefined,
            used: usize = 0,
        };

        blocks: [64]?*Block align(CACHE_LINE) = [_]?*Block{null} ** 64,
        block_count: u32 = 0,
        current_block: u32 = 0,
        overflow_blocks: [16]?*Block = [_]?*Block{null} ** 16,
        overflow_count: u32 = 0,
        fallback: std.mem.Allocator = undefined,

        pub fn init(fallback: std.mem.Allocator) Self {
            return .{ .fallback = fallback };
        }

        pub fn allocator(self: *Self) std.mem.Allocator {
            return std.mem.Allocator{
                .ptr = self,
                .vtable = &.{
                    .alloc = alloc,
                    .resize = resize,
                    .free = free,
                    .remap = remap,
                },
            };
        }

        noinline fn alloc(ctx: *anyopaque, len: usize, ptr_align: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
            _ = ret_addr;
            const self: *Self = @ptrCast(@alignCast(ctx));
            if (len > block_size) return null;

            const align_val = @as(usize, 1) << @intFromEnum(ptr_align);

            if (self.block_count > 0) {
                const start = self.current_block;
                var i: u32 = 0;
                while (i < self.block_count) : (i += 1) {
                    const idx = (start + i) % self.block_count;
                    if (self.blocks[idx]) |block| {
                        @branchHint(.likely);
                        const aligned_used = std.mem.alignForward(usize, block.used, align_val);
                        if (aligned_used + len <= block_size) {
                            const ptr = @as([*]u8, @ptrCast(&block.data)) + aligned_used;
                            block.used = aligned_used + len;
                            self.current_block = idx;
                            return ptr;
                        }
                    }
                }
            }

            const new_block = self.fallback.create(Block) catch return null;
            new_block.* = .{};
            const ptr = @as([*]u8, @ptrCast(&new_block.data));
            new_block.used = len;
            if (self.block_count < 64) {
                self.blocks[self.block_count] = new_block;
                self.current_block = self.block_count;
                self.block_count += 1;
            } else if (self.overflow_count < 16) {
                self.overflow_blocks[self.overflow_count] = new_block;
                self.overflow_count += 1;
            }
            return ptr;
        }

        fn resize(_: *anyopaque, _: []u8, _: std.mem.Alignment, _: usize, _: usize) bool {
            return false;
        }

        fn free(_: *anyopaque, _: []u8, _: std.mem.Alignment, _: usize) void {}

        fn remap(_: *anyopaque, _: []u8, _: std.mem.Alignment, _: usize, _: usize) ?[*]u8 {
            return null;
        }

        pub fn reset(self: *Self) void {
            var i: u32 = 0;
            while (i < self.block_count) : (i += 1) {
                if (self.blocks[i]) |block| {
                    block.used = 0;
                }
            }
            i = 0;
            while (i < self.overflow_count) : (i += 1) {
                if (self.overflow_blocks[i]) |block| {
                    block.used = 0;
                }
            }
            self.current_block = 0;
        }

        pub fn deinit(self: *Self) void {
            var i: u32 = 0;
            while (i < self.block_count) : (i += 1) {
                if (self.blocks[i]) |block| {
                    self.fallback.destroy(block);
                    self.blocks[i] = null;
                }
            }
            i = 0;
            while (i < self.overflow_count) : (i += 1) {
                if (self.overflow_blocks[i]) |block| {
                    self.fallback.destroy(block);
                    self.overflow_blocks[i] = null;
                }
            }
            self.block_count = 0;
            self.overflow_count = 0;
            self.current_block = 0;
        }

        pub fn bytesUsed(self: *const Self) usize {
            var total: usize = 0;
            var i: u32 = 0;
            while (i < self.block_count) : (i += 1) {
                if (self.blocks[i]) |block| {
                    total += block.used;
                }
            }
            i = 0;
            while (i < self.overflow_count) : (i += 1) {
                if (self.overflow_blocks[i]) |block| {
                    total += block.used;
                }
            }
            return total;
        }

        pub fn blockCount(self: *const Self) u32 {
            return self.block_count;
        }
    };
}

test "init" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(4096).init(alloc);
    defer arena.deinit();
    try testing.expectEqual(@as(u32, 0), arena.blockCount());
    try testing.expectEqual(@as(usize, 0), arena.bytesUsed());
}

test "alloc small" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(4096).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    const ptr = a.alloc(u8, 64) catch unreachable;
    try testing.expect(ptr.len == 64);
    try testing.expectEqual(@as(u32, 1), arena.blockCount());
}

test "alloc fills block" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(256).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    _ = a.alloc(u8, 200) catch unreachable;
    _ = a.alloc(u8, 50) catch unreachable;
    try testing.expectEqual(@as(u32, 1), arena.blockCount());
}

test "alloc spills to next block" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(256).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    _ = a.alloc(u8, 200) catch unreachable;
    _ = a.alloc(u8, 100) catch unreachable;
    try testing.expectEqual(@as(u32, 2), arena.blockCount());
}

test "alloc types" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(4096).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    const u32_ptr = a.create(u32) catch unreachable;
    u32_ptr.* = 42;
    try testing.expectEqual(@as(u32, 42), u32_ptr.*);

    const arr = a.alloc(u64, 100) catch unreachable;
    try testing.expectEqual(@as(usize, 100), arr.len);
}

test "reset reuses blocks" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(4096).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    _ = a.alloc(u8, 2000) catch unreachable;
    _ = a.alloc(u8, 1500) catch unreachable;
    try testing.expectEqual(@as(u32, 1), arena.blockCount());
    arena.reset();
    try testing.expectEqual(@as(u32, 1), arena.blockCount());
    try testing.expectEqual(@as(usize, 0), arena.bytesUsed());
    _ = a.alloc(u8, 100) catch unreachable;
    try testing.expectEqual(@as(u32, 1), arena.blockCount());
}

test "deinit cleans up" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(4096).init(alloc);
    const a = arena.allocator();
    _ = a.alloc(u8, 2000) catch unreachable;
    _ = a.alloc(u8, 2000) catch unreachable;
    try testing.expectEqual(@as(u32, 1), arena.blockCount());
    arena.deinit();
    try testing.expectEqual(@as(u32, 0), arena.blockCount());
}

test "perf: 100K alloc" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(1024 * 1024).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const ptr = a.alloc(u8, 64) catch unreachable;
        ptr[0] = @intCast(i & 0xFF);
    }
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: alloc + reset 1000 rounds" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(4096).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    var timer = try std.time.Timer.start();
    var round: u32 = 0;
    while (round < 1000) : (round += 1) {
        var i: u32 = 0;
        while (i < 100) : (i += 1) {
            const ptr = a.alloc(u8, 32) catch unreachable;
            ptr[0] = @intCast(round & 0xFF);
        }
        arena.reset();
    }
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: 100K alloc batch throughput" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(2 * 1024 * 1024).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const ptr = a.alloc(u8, 128) catch unreachable;
        ptr[0] = 0xFF;
        ptr[127] = 0xFE;
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
    try testing.expect(arena.bytesUsed() == 100_000 * 128);
}

test "perf: mixed size allocs" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(1024 * 1024).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 50_000) : (i += 1) {
        const size = @as(usize, 1) << @intCast(i % 12);
        const ptr = a.alloc(u8, size) catch unreachable;
        ptr[0] = 0x42;
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

test "perf: create/reset cycle 10K" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const alloc = gpa.allocator();
    var arena = ArenaAllocator(4096).init(alloc);
    defer arena.deinit();
    const a = arena.allocator();
    var timer = try std.time.Timer.start();
    var cycle: u32 = 0;
    while (cycle < 10_000) : (cycle += 1) {
        _ = a.alloc(u8, 256) catch unreachable;
        _ = a.alloc(u8, 256) catch unreachable;
        arena.reset();
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

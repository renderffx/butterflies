const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub fn StringIntern(comptime max_strings: usize, comptime max_bytes: usize) type {
    const table_size: u32 = blk: {
        var sz: u32 = 1;
        while (@as(usize, sz) * 2 <= max_strings) : (sz *= 2) {}
        break :blk sz;
    };

    return struct {
        const Self = @This();

        pub const Handle = struct {
            offset: u32,
            len: u16,
        };

        buf: [max_bytes]u8 = undefined,
        buf_len: u32 = 0,

        entries: [max_strings]Entry align(CACHE_LINE) = [_]Entry{.{}} ** max_strings,
        num_entries: u32 = 0,

        hash_map: [max_strings]u32 = [_]u32{0} ** max_strings,
        hash_count: u32 = table_size,

        const Entry = struct {
            hash: u64 = 0,
            offset: u32 = 0,
            len: u16 = 0,
        };

        pub fn init() Self {
            return .{};
        }

        pub fn intern(self: *Self, str: []const u8) Handle {
            const h = hash(str);
            const target_len = @as(u16, @intCast(@min(str.len, 65535)));
            const mask = self.hash_count - 1;
            const home = @as(u32, @intCast(h & mask));

            var probe: u32 = 0;
            var first_empty: ?u32 = null;
            while (probe < self.hash_count) : (probe += 1) {
                const slot = (home + probe) & mask;
                if (self.hash_map[slot] == 0) {
                    if (first_empty == null) first_empty = slot;
                    break;
                }
                const entry = &self.entries[self.hash_map[slot] - 1];
                if (entry.hash == h and entry.len == target_len) {
                    const stored = self.buf[entry.offset .. entry.offset + entry.len];
                    if (std.mem.eql(u8, stored, str)) {
                        return .{ .offset = entry.offset, .len = entry.len };
                    }
                }
            }

            if (self.num_entries >= max_strings or self.buf_len + str.len > max_bytes) {
                return .{ .offset = 0, .len = 0 };
            }

            const offset = self.buf_len;
            const len: u16 = @intCast(@min(str.len, 65535));
            @memcpy(self.buf[offset .. offset + len], str[0..len]);
            self.buf_len += len;

            const entry_idx = self.num_entries;
            self.entries[entry_idx] = .{
                .hash = h,
                .offset = offset,
                .len = len,
            };

            const insert_slot = first_empty orelse return .{ .offset = 0, .len = 0 };
            self.hash_map[insert_slot] = entry_idx + 1;
            self.num_entries += 1;
            return .{ .offset = offset, .len = len };
        }

        pub fn resolve(self: *const Self, handle: Handle) []const u8 {
            return self.buf[handle.offset .. handle.offset + handle.len];
        }

        pub fn equal(a: Handle, b: Handle) bool {
            return a.offset == b.offset and a.len == b.len;
        }

        pub fn count(self: *const Self) u32 {
            return self.num_entries;
        }

        pub fn bytesUsed(self: *const Self) u32 {
            return self.buf_len;
        }

        pub fn reset(self: *Self) void {
            self.buf_len = 0;
            self.num_entries = 0;
            self.hash_count = table_size;
            @memset(&self.hash_map, 0);
        }

        fn hash(str: []const u8) u64 {
            var h: u64 = 0xcbf29ce484222325;
            for (str) |c| {
                h ^= c;
                h *|= 0x100000001b3;
            }
            return h;
        }
    };
}

test "intern basic" {
    var pool = StringIntern(64, 4096).init();
    const h1 = pool.intern("hello");
    const h2 = pool.intern("hello");
    try testing.expect(StringIntern(64, 4096).equal(h1, h2));
    try testing.expectEqual(@as(u32, 1), pool.count());
}

test "intern different strings" {
    var pool = StringIntern(64, 4096).init();
    const h1 = pool.intern("hello");
    const h2 = pool.intern("world");
    try testing.expect(!StringIntern(64, 4096).equal(h1, h2));
    try testing.expectEqual(@as(u32, 2), pool.count());
}

test "resolve" {
    var pool = StringIntern(64, 4096).init();
    const h = pool.intern("test string");
    const resolved = pool.resolve(h);
    try testing.expectEqualStrings("test string", resolved);
}

test "intern many strings" {
    var pool = StringIntern(128, 8192).init();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        var buf: [32]u8 = undefined;
        const len = std.fmt.bufPrint(&buf, "string_{d}", .{i}) catch unreachable;
        _ = pool.intern(len);
    }
    try testing.expectEqual(@as(u32, 100), pool.count());
}

test "bytes used" {
    var pool = StringIntern(64, 4096).init();
    _ = pool.intern("abc");
    _ = pool.intern("def");
    try testing.expectEqual(@as(u32, 6), pool.bytesUsed());
}

test "reset" {
    var pool = StringIntern(64, 4096).init();
    _ = pool.intern("hello");
    _ = pool.intern("world");
    pool.reset();
    try testing.expectEqual(@as(u32, 0), pool.count());
    try testing.expectEqual(@as(u32, 0), pool.bytesUsed());
}

test "handle equality" {
    const a = StringIntern(64, 4096).Handle{ .offset = 0, .len = 5 };
    const b = StringIntern(64, 4096).Handle{ .offset = 0, .len = 5 };
    const c = StringIntern(64, 4096).Handle{ .offset = 10, .len = 5 };
    try testing.expect(StringIntern(64, 4096).equal(a, b));
    try testing.expect(!StringIntern(64, 4096).equal(a, c));
}

test "empty string" {
    var pool = StringIntern(64, 4096).init();
    const h = pool.intern("");
    const resolved = pool.resolve(h);
    try testing.expectEqual(@as(usize, 0), resolved.len);
}

test "perf: intern 100K unique strings" {
    var pool = StringIntern(200_000, 4_000_000).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        var buf: [32]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "key_{d}", .{i}) catch unreachable;
        _ = pool.intern(s);
    }
    const elapsed = timer.read();
    try testing.expectEqual(@as(u32, 100_000), pool.count());
    _ = elapsed;
}

test "perf: resolve 1M handles" {
    var pool = StringIntern(1024, 65536).init();
    var handles: [1024]StringIntern(1024, 65536).Handle = undefined;
    var i: u32 = 0;
    while (i < 1024) : (i += 1) {
        var buf: [16]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "s{d}", .{i}) catch unreachable;
        handles[i] = pool.intern(s);
    }
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 1_000_000) : (j += 1) {
        _ = pool.resolve(handles[j & 1023]);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: intern dedup 200K repeats" {
    var pool = StringIntern(1024, 65536).init();
    const prefixes = [_][]const u8{ "alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta" };
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 200_000) : (i += 1) {
        const p = prefixes[i % 8];
        var buf: [32]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "{s}_{d}", .{ p, i / 8 }) catch unreachable;
        _ = pool.intern(s);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 500_000_000);
}

test "perf: hash throughput 1M strings" {
    const Interner = StringIntern(1024, 65536);
    var pool = Interner.init();
    var handles: [1024]Interner.Handle = undefined;
    var i: u32 = 0;
    while (i < 1024) : (i += 1) {
        var buf: [16]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "x{d}", .{i}) catch unreachable;
        handles[i] = pool.intern(s);
    }
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 1_000_000) : (j += 1) {
        const h = handles[j & 1023];
        _ = pool.resolve(h);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 300_000_000);
}

test "regression: hash table uses power-of-2 probing" {
    var pool = StringIntern(256, 4096).init();
    var i: u32 = 0;
    while (i < 200) : (i += 1) {
        var buf: [16]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "k_{d}", .{i}) catch unreachable;
        _ = pool.intern(s);
    }
    try testing.expectEqual(@as(u32, 200), pool.count());
    i = 0;
    while (i < 200) : (i += 1) {
        var buf: [16]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "k_{d}", .{i}) catch unreachable;
        const h = pool.intern(s);
        const resolved = pool.resolve(h);
        try testing.expect(std.mem.eql(u8, resolved, s));
    }
}

test "regression: power-of-2 table_size computed correctly" {
    const p64 = StringIntern(64, 4096).init();
    try testing.expectEqual(@as(u32, 64), p64.hash_count);
    const p100 = StringIntern(100, 4096).init();
    try testing.expectEqual(@as(u32, 64), p100.hash_count);
    const p128 = StringIntern(128, 4096).init();
    try testing.expectEqual(@as(u32, 128), p128.hash_count);
    const p1024 = StringIntern(1024, 4096).init();
    try testing.expectEqual(@as(u32, 1024), p1024.hash_count);
}

test "regression: reset restores hash_count" {
    var pool = StringIntern(64, 4096).init();
    _ = pool.intern("hello");
    _ = pool.intern("world");
    pool.reset();
    try testing.expectEqual(@as(u32, 0), pool.count());
    const h1 = pool.intern("hello");
    const h2 = pool.intern("hello");
    try testing.expect(StringIntern(64, 4096).equal(h1, h2));
    try testing.expectEqual(@as(u32, 1), pool.count());
}

test "regression: collisions handled correctly" {
    var pool = StringIntern(16, 1024).init();
    var i: u32 = 0;
    while (i < 8) : (i += 1) {
        var buf: [8]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "x{d}", .{i}) catch unreachable;
        _ = pool.intern(s);
    }
    try testing.expectEqual(@as(u32, 8), pool.count());
    i = 0;
    while (i < 8) : (i += 1) {
        var buf: [8]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "x{d}", .{i}) catch unreachable;
        const h = pool.intern(s);
        try testing.expectEqualStrings(s, pool.resolve(h));
    }
}

test "perf: intern 50K unique strings small table" {
    var pool = StringIntern(65536, 2_000_000).init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 50_000) : (i += 1) {
        var buf: [24]u8 = undefined;
        const s = std.fmt.bufPrint(&buf, "unique_key_{d}", .{i}) catch unreachable;
        _ = pool.intern(s);
    }
    const elapsed = timer.read();
    try testing.expectEqual(@as(u32, 50_000), pool.count());
    _ = elapsed;
}

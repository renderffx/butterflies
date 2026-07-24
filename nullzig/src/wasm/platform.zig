const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;
const MAX_PAGES: u32 = 4;
const MAX_MEM_BYTES: usize = MAX_PAGES * 65536;

pub const WasmMemory = struct {
    const Self = @This();

    pages: [MAX_MEM_BYTES]u8 align(65536) = undefined,
    page_count: u32 = 1,
    max_pages: u32 = MAX_PAGES,
    total_bytes: u64 = 65536,

    pub fn init(initial_pages: u32) Self {
        const pages = @max(@min(initial_pages, 256), 1);
        return .{
            .page_count = pages,
            .total_bytes = @as(u64, pages) * 65536,
        };
    }

    pub fn grow(self: *Self, additional_pages: u32) bool {
        const new_count = self.page_count + additional_pages;
        if (new_count > self.max_pages) return false;
        self.page_count = new_count;
        self.total_bytes = @as(u64, new_count) * 65536;
        return true;
    }

    pub fn readByte(self: *const Self, offset: u32) ?u8 {
        if (offset >= self.total_bytes) return null;
        return self.pages[offset];
    }

    pub fn writeByte(self: *Self, offset: u32, value: u8) bool {
        if (offset >= self.total_bytes) return false;
        self.pages[offset] = value;
        return true;
    }

    pub fn readSlice(self: *const Self, offset: u32, len: u32) ?[]const u8 {
        const end = @as(u64, offset) + @as(u64, len);
        if (end > self.total_bytes) return null;
        return self.pages[offset..@intCast(end)];
    }

    pub fn writeSlice(self: *Self, offset: u32, data: []const u8) bool {
        const end = @as(u64, offset) + @as(u64, data.len);
        if (end > self.total_bytes) return false;
        @memcpy(self.pages[offset..@intCast(end)], data);
        return true;
    }

    pub fn sizeBytes(self: *const Self) u64 {
        return self.total_bytes;
    }

    pub fn pageCount(self: *const Self) u32 {
        return self.page_count;
    }
};

pub const PerfNow = struct {
    start_ns: i128 = 0,

    pub fn now() PerfNow {
        return .{ .start_ns = std.time.nanoTimestamp() };
    }

    pub fn elapsedNs(self: *const PerfNow) u64 {
        const now_ns = std.time.nanoTimestamp();
        const diff = now_ns - self.start_ns;
        if (diff >= 0) {
            return @intCast(diff);
        }
        return 0;
    }

    pub fn elapsedMs(self: *const PerfNow) f64 {
        return @as(f64, @floatFromInt(self.elapsedNs())) / 1_000_000.0;
    }
};

pub const Console = struct {
    const Self = @This();

    log_buf: [65536]u8 align(CACHE_LINE) = undefined,
    log_len: u32 = 0,
    log_count: u32 = 0,

    pub fn init() Self {
        return .{};
    }

    pub fn log(self: *Self, msg: []const u8) void {
        const len = @min(msg.len, 65535 - self.log_len);
        if (len > 0) {
            @memcpy(self.log_buf[self.log_len .. self.log_len + len], msg[0..len]);
            self.log_len += len;
            self.log_count += 1;
        }
    }

    pub fn logInt(self: *Self, value: i64) void {
        var buf: [32]u8 = undefined;
        const str = std.fmt.bufPrint(&buf, "{d}", .{value}) catch return;
        self.log(str);
    }

    pub fn logFloat(self: *Self, value: f64) void {
        var buf: [32]u8 = undefined;
        const str = std.fmt.bufPrint(&buf, "{d:.4}", .{value}) catch return;
        self.log(str);
    }

    pub fn clear(self: *Self) void {
        self.log_len = 0;
        self.log_count = 0;
    }

    pub fn getLogs(self: *const Self) []const u8 {
        return self.log_buf[0..self.log_len];
    }

    pub fn logCount(self: *const Self) u32 {
        return self.log_count;
    }
};

pub const Timer = struct {
    const Self = @This();

    start_ns: i128 = 0,
    marks: [64]Mark = undefined,
    mark_count: u32 = 0,

    const Mark = struct {
        label: [32]u8 = undefined,
        label_len: u8 = 0,
        elapsed_ns: u64 = 0,
    };

    pub fn start() Self {
        return .{ .start_ns = std.time.nanoTimestamp() };
    }

    pub fn mark(self: *Self, label: []const u8) void {
        if (self.mark_count < 64) {
            const now: u64 = @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp()))));
            const s_ns: u64 = @as(u64, @truncate(@as(u128, @bitCast(self.start_ns))));
            const len: u8 = @intCast(@min(label.len, 32));
            @memcpy(self.marks[self.mark_count].label[0..len], label[0..len]);
            self.marks[self.mark_count].label_len = len;
            self.marks[self.mark_count].elapsed_ns = now -| s_ns;
            self.mark_count += 1;
        }
    }

    pub fn elapsedNs(self: *const Self) u64 {
        const now: u64 = @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp()))));
        const s_ns: u64 = @as(u64, @truncate(@as(u128, @bitCast(self.start_ns))));
        return now -| s_ns;
    }

    pub fn getMark(self: *const Self, index: u32) ?Mark {
        if (index >= self.mark_count) return null;
        return self.marks[index];
    }
};

pub const JsImports = struct {
    const Self = @This();

    call_log: [256]u32 = undefined,
    call_count: u32 = 0,
    memory_ref: ?*WasmMemory = null,

    pub fn init() Self {
        return .{};
    }

    pub fn envLog(_: *Self, msg_ptr: u32, msg_len: u32) void {
        _ = msg_ptr;
        _ = msg_len;
    }

    pub fn envNowNs(self: *Self) u64 {
        self.call_count +|= 1;
        return @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp()))));
    }

    pub fn envRandom(self: *Self, buf_ptr: u32, buf_len: u32) void {
        self.call_count +|= 1;
        _ = buf_ptr;
        _ = buf_len;
    }

    pub fn performanceNow(self: *Self) f64 {
        self.call_count +|= 1;
        const ns: u64 = @as(u64, @truncate(@as(u128, @bitCast(std.time.nanoTimestamp()))));
        return @as(f64, @floatFromInt(ns)) / 1_000_000.0;
    }

    pub fn requestAnimationFrame(self: *Self, callback_id: u32) void {
        self.call_count +|= 1;
        if (self.call_count < 256) {
            self.call_log[self.call_count - 1] = callback_id;
        }
    }
};

test "WasmMemory: init" {
    var mem = WasmMemory.init(1);
    try testing.expectEqual(@as(u32, 1), mem.pageCount());
    try testing.expectEqual(@as(u64, 65536), mem.sizeBytes());
}

test "WasmMemory: grow" {
    var mem = WasmMemory.init(1);
    try testing.expect(mem.grow(2));
    try testing.expectEqual(@as(u32, 3), mem.pageCount());
}

test "WasmMemory: grow overflow" {
    var mem = WasmMemory.init(250);
    try testing.expect(!mem.grow(10));
}

test "WasmMemory: read/write byte" {
    var mem = WasmMemory.init(1);
    try testing.expect(mem.writeByte(0, 0xAB));
    try testing.expectEqual(@as(u8, 0xAB), mem.readByte(0).?);
}

test "WasmMemory: read/write slice" {
    var mem = WasmMemory.init(1);
    const data = "hello wasm";
    try testing.expect(mem.writeSlice(0, data));
    const read = mem.readSlice(0, data.len).?;
    try testing.expectEqualStrings(data, read);
}

test "WasmMemory: bounds check" {
    var mem = WasmMemory.init(1);
    try testing.expect(mem.readByte(65536) == null);
    try testing.expect(!mem.writeByte(65536, 0));
}

test "Console: log" {
    var con = Console.init();
    con.log("hello");
    con.log(" world");
    try testing.expectEqualStrings("hello world", con.getLogs());
    try testing.expectEqual(@as(u32, 2), con.logCount());
}

test "Console: logInt" {
    var con = Console.init();
    con.logInt(42);
    try testing.expectEqualStrings("42", con.getLogs());
}

test "Console: logFloat" {
    var con = Console.init();
    con.logFloat(3.14);
    try testing.expect(con.getLogs().len > 0);
}

test "Console: clear" {
    var con = Console.init();
    con.log("test");
    con.clear();
    try testing.expectEqual(@as(u32, 0), con.logCount());
}

test "Timer: start and elapsed" {
    var t = Timer.start();
    std.time.sleep(1_000_000);
    try testing.expect(t.elapsedNs() > 0);
}

test "Timer: mark" {
    var t = Timer.start();
    t.mark("phase1");
    t.mark("phase2");
    try testing.expectEqual(@as(u32, 2), t.mark_count);
    const m = t.getMark(0).?;
    try testing.expectEqualStrings("phase1", m.label[0..m.label_len]);
}

test "PerfNow: basic" {
    const start = PerfNow.now();
    std.time.sleep(1_000_000);
    try testing.expect(start.elapsedNs() > 0);
    try testing.expect(start.elapsedMs() > 0);
}

test "JsImports: init" {
    const js = JsImports.init();
    try testing.expectEqual(@as(u32, 0), js.call_count);
}

test "JsImports: performanceNow" {
    var js = JsImports.init();
    const t = js.performanceNow();
    try testing.expect(t > 0);
    try testing.expectEqual(@as(u32, 1), js.call_count);
}

test "JsImports: requestAnimationFrame" {
    var js = JsImports.init();
    js.requestAnimationFrame(42);
    try testing.expectEqual(@as(u32, 1), js.call_count);
}

test "perf: WasmMemory read/write 1M" {
    var mem = WasmMemory.init(4);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        _ = mem.writeByte(i & 65535, @intCast(i & 0xFF));
        _ = mem.readByte(i & 65535);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: Console log 100K" {
    var con = Console.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        con.log("x");
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: WasmMemory bulk write 1M" {
    var mem = WasmMemory.init(16);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1_000_000) : (i += 1) {
        _ = mem.writeByte(i & 0xFFFF, @intCast(i & 0xFF));
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

test "perf: Console logInt 100K" {
    var con = Console.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        con.logInt(@intCast(i));
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 500_000_000);
}

test "perf: Timer mark 1K" {
    var t = Timer.start();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 1000) : (i += 1) {
        t.mark("tick");
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
    try testing.expectEqual(@as(u32, 64), t.mark_count);
}

test "perf: JsImports calls 100K" {
    var js = JsImports.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        _ = js.performanceNow();
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 500_000_000);
    try testing.expectEqual(@as(u32, 100_000), js.call_count);
}

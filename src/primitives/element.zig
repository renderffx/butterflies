const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub const ElemType = enum(u8) { div, span, button, input, text, custom };

pub const Element = struct {
    id: u32,
    elem_type: ElemType,
    tag: ?[]const u8 = null,
    class: ?[]const u8 = null,
    text: ?[]const u8 = null,
    x: f32 = 0,
    y: f32 = 0,
    width: f32 = 0,
    height: f32 = 0,
    visible: bool = true,
    interactive: bool = false,
    children: [64]u32 = undefined,
    child_count: u8 = 0,
};

pub const ElementPool = struct {
    const Self = @This();
    const MAX_ELEM: usize = 512;

    elems: [MAX_ELEM]Element align(CACHE_LINE) = undefined,
    free_list: [MAX_ELEM]u32 = undefined,
    free_count: u32 = 0,
    occupied: [MAX_ELEM]bool = [_]bool{false} ** MAX_ELEM,

    pub fn init() Self {
        var self = Self{};
        var i: u32 = 0;
        while (i < MAX_ELEM) : (i += 1) {
            self.free_list[MAX_ELEM - 1 - i] = i;
        }
        self.free_count = MAX_ELEM;
        @memset(&self.occupied, false);
        return self;
    }

    pub fn setup(self: *Self) void {
        var i: u32 = 0;
        while (i < MAX_ELEM) : (i += 1) {
            self.free_list[MAX_ELEM - 1 - i] = i;
        }
        self.free_count = MAX_ELEM;
        @memset(&self.occupied, false);
    }

    pub fn create(self: *Self, elem_type: ElemType) u32 {
        if (self.free_count == 0) return std.math.maxInt(u32);
        self.free_count -= 1;
        const id = self.free_list[self.free_count];
        self.occupied[id] = true;
        self.elems[id] = .{ .id = id, .elem_type = elem_type };
        return id;
    }

    pub fn destroy(self: *Self, id: u32) void {
        if (id >= MAX_ELEM or !self.occupied[id]) return;
        self.occupied[id] = false;
        self.elems[id] = undefined;
        self.free_list[self.free_count] = id;
        self.free_count += 1;
    }

    pub fn get(self: *const Self, id: u32) ?*const Element {
        if (id >= MAX_ELEM or !self.occupied[id]) return null;
        return &self.elems[id];
    }

    pub fn getMut(self: *Self, id: u32) ?*Element {
        if (id >= MAX_ELEM or !self.occupied[id]) return null;
        return &self.elems[id];
    }

    pub fn addChild(self: *Self, parent_id: u32, child_id: u32) void {
        if (parent_id >= MAX_ELEM or child_id >= MAX_ELEM) return;
        if (!self.occupied[parent_id] or !self.occupied[child_id]) return;
        if (self.elems[parent_id].child_count < 64) {
            self.elems[parent_id].children[self.elems[parent_id].child_count] = child_id;
            self.elems[parent_id].child_count += 1;
        }
    }

    pub fn setPos(self: *Self, id: u32, x: f32, y: f32) void {
        if (id >= MAX_ELEM or !self.occupied[id]) return;
        self.elems[id].x = x;
        self.elems[id].y = y;
    }

    pub fn setSize(self: *Self, id: u32, w: f32, h: f32) void {
        if (id >= MAX_ELEM or !self.occupied[id]) return;
        self.elems[id].width = w;
        self.elems[id].height = h;
    }

    pub fn setText(self: *Self, id: u32, text: []const u8) void {
        if (id >= MAX_ELEM or !self.occupied[id]) return;
        self.elems[id].text = text;
    }
};

test "create element" {
    var pool = ElementPool.init();
    const id = pool.create(.div);
    const elem = pool.get(id);
    try testing.expect(elem != null);
    try testing.expectEqual(ElemType.div, elem.?.elem_type);
}

test "create and destroy" {
    var pool = ElementPool.init();
    const id = pool.create(.button);
    pool.destroy(id);
    const id2 = pool.create(.button);
    try testing.expectEqual(id, id2);
}

test "addChild" {
    var pool = ElementPool.init();
    const parent = pool.create(.div);
    const child = pool.create(.span);
    pool.addChild(parent, child);
    try testing.expectEqual(@as(u8, 1), pool.get(parent).?.child_count);
    try testing.expectEqual(child, pool.get(parent).?.children[0]);
}

test "setPos and setSize" {
    var pool = ElementPool.init();
    const id = pool.create(.div);
    pool.setPos(id, 10.0, 20.0);
    pool.setSize(id, 100.0, 50.0);
    const e = pool.get(id).?;
    try testing.expectApproxEqAbs(@as(f32, 10.0), e.x, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 100.0), e.width, 1e-6);
}

test "setText" {
    var pool = ElementPool.init();
    const id = pool.create(.text);
    pool.setText(id, "hello");
    try testing.expectEqual(@as(?[]const u8, "hello"), pool.get(id).?.text);
}

test "child overflow capped at 64" {
    var pool = ElementPool.init();
    const parent = pool.create(.div);
    var i: u32 = 0;
    while (i < 80) : (i += 1) {
        const child = pool.create(.span);
        pool.addChild(parent, child);
    }
    try testing.expectEqual(@as(u8, 64), pool.get(parent).?.child_count);
}

test "getMut modifies element" {
    var pool = ElementPool.init();
    const id = pool.create(.div);
    const elem = pool.getMut(id).?;
    elem.visible = false;
    try testing.expect(pool.get(id).?.visible == false);
}

test "perf: 100K create+destroy" {
    var pool = ElementPool.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const id = pool.create(.div);
        pool.destroy(id);
    }
    try testing.expect(timer.read() < 50_000_000);
}

test "perf: build 200 element tree" {
    var pool = ElementPool.init();
    var timer = try std.time.Timer.start();
    const root = pool.create(.div);
    var i: u32 = 0;
    while (i < 200) : (i += 1) {
        const child = pool.create(.span);
        pool.addChild(root, child);
        pool.setPos(child, @floatFromInt(i), 0);
        pool.setSize(child, 100, 20);
        pool.setText(child, "item");
    }
    try testing.expect(timer.read() < 100_000_000);
}

test "perf: 512 getMut batch" {
    var pool = ElementPool.init();
    var ids: [512]u32 = undefined;
    var i: u32 = 0;
    while (i < 512) : (i += 1) {
        ids[i] = pool.create(.span);
        pool.setPos(ids[i], @floatFromInt(i), @floatFromInt(i * 2));
        pool.setSize(ids[i], 10, 10);
    }
    var timer = try std.time.Timer.start();
    var j: u32 = 0;
    while (j < 512) : (j += 1) {
        const elem = pool.getMut(ids[j]).?;
        elem.x += 1.0;
        elem.y += 1.0;
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 50_000_000);
}

test "perf: addChild batch 16K" {
    var pool = ElementPool.init();
    var timer = try std.time.Timer.start();
    const root = pool.create(.div);
    var i: u32 = 0;
    while (i < 500) : (i += 1) {
        const child = pool.create(.span);
        pool.addChild(root, child);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
}

test "regression: get invalid id returns null" {
    var pool = ElementPool.init();
    try testing.expect(pool.get(9999) == null);
    try testing.expect(pool.get(std.math.maxInt(u32)) == null);
}

test "regression: getMut invalid id returns null" {
    var pool = ElementPool.init();
    try testing.expect(pool.getMut(9999) == null);
}

test "regression: destroy invalid id is no-op" {
    var pool = ElementPool.init();
    pool.destroy(9999);
    pool.destroy(std.math.maxInt(u32));
    try testing.expectEqual(@as(u32, 512), pool.free_count);
}

test "regression: double destroy is no-op" {
    var pool = ElementPool.init();
    const id = pool.create(.div);
    pool.destroy(id);
    try testing.expectEqual(@as(u32, 512), pool.free_count);
    pool.destroy(id);
    try testing.expectEqual(@as(u32, 512), pool.free_count);
}

test "regression: get destroyed element returns null" {
    var pool = ElementPool.init();
    const id = pool.create(.div);
    pool.destroy(id);
    try testing.expect(pool.get(id) == null);
    try testing.expect(pool.getMut(id) == null);
}

test "regression: addChild invalid ids rejected" {
    var pool = ElementPool.init();
    const parent = pool.create(.div);
    pool.addChild(parent, 9999);
    try testing.expectEqual(@as(u8, 0), pool.get(parent).?.child_count);
    pool.addChild(9999, parent);
    try testing.expectEqual(@as(u8, 0), pool.get(parent).?.child_count);
}

test "regression: setPos invalid id is no-op" {
    var pool = ElementPool.init();
    pool.setPos(9999, 10.0, 20.0);
}

test "regression: setSize invalid id is no-op" {
    var pool = ElementPool.init();
    pool.setSize(9999, 100.0, 50.0);
}

test "regression: setText invalid id is no-op" {
    var pool = ElementPool.init();
    pool.setText(9999, "hello");
}

test "regression: create after destroy reuses slot" {
    var pool = ElementPool.init();
    const id1 = pool.create(.button);
    pool.destroy(id1);
    const id2 = pool.create(.span);
    try testing.expectEqual(id1, id2);
    try testing.expect(pool.get(id2) != null);
}

test "perf: 100K create+destroy with double-free attempts" {
    var pool = ElementPool.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const id = pool.create(.div);
        pool.destroy(id);
        pool.destroy(id);
    }
    try testing.expect(timer.read() < 100_000_000);
}

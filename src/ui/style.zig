const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub const StyleId = u32;
pub const INVALID_STYLE: StyleId = std.math.maxInt(u32);
const MAX_STYLES: usize = 2048;

pub const Direction = enum(u8) { row, column };
pub const JustifyContent = enum(u8) { flex_start, center, flex_end, space_between, space_around, space_evenly };
pub const AlignItems = enum(u8) { flex_start, center, flex_end, stretch };
pub const AlignSelf = enum(u8) { auto, flex_start, center, flex_end, stretch };
pub const Wrap = enum(u8) { no_wrap, wrap, wrap_reverse };
pub const Position = enum(u8) { relative, absolute };
pub const Display = enum(u8) { flex, none };
pub const Overflow = enum(u8) { visible, hidden, scroll };

pub const Length = extern struct {
    value: f32 = 0,
    tag: enum(u8) { px, percent, auto, fill } = .auto,

    pub fn px(v: f32) Length {
        return .{ .value = v, .tag = .px };
    }

    pub fn pct(v: f32) Length {
        return .{ .value = v, .tag = .percent };
    }

    pub fn auto() Length {
        return .{ .value = 0, .tag = .auto };
    }

    pub fn fill() Length {
        return .{ .value = 1, .tag = .fill };
    }

    pub fn resolve(self: Length, parent_dim: f32) f32 {
        return switch (self.tag) {
            .px => self.value,
            .percent => parent_dim * self.value / 100.0,
            .auto => 0,
            .fill => parent_dim * self.value,
        };
    }
};

pub const Rect = extern struct {
    top: f32 = 0,
    right: f32 = 0,
    bottom: f32 = 0,
    left: f32 = 0,

    pub fn all(v: f32) Rect {
        return .{ .top = v, .right = v, .bottom = v, .left = v };
    }

    pub fn set(self: *Rect, top: f32, right: f32, bottom: f32, left: f32) void {
        self.top = top;
        self.right = right;
        self.bottom = bottom;
        self.left = left;
    }

    pub fn horizontal(self: Rect) f32 {
        return self.left + self.right;
    }

    pub fn vertical(self: Rect) f32 {
        return self.top + self.bottom;
    }
};

pub const Color = extern struct {
    r: u8 = 0,
    g: u8 = 0,
    b: u8 = 0,
    a: u8 = 255,

    pub fn rgba(r: u8, g: u8, b: u8, a: u8) Color {
        return .{ .r = r, .g = g, .b = b, .a = a };
    }

    pub fn rgb(r: u8, g: u8, b: u8) Color {
        return .{ .r = r, .g = g, .b = b, .a = 255 };
    }

    pub fn fromHex(hex: u32) Color {
        return .{
            .r = @intCast((hex >> 16) & 0xFF),
            .g = @intCast((hex >> 8) & 0xFF),
            .b = @intCast(hex & 0xFF),
            .a = 255,
        };
    }

    pub fn toFloats(self: Color) [4]f32 {
        return .{
            @as(f32, @floatFromInt(self.r)) / 255.0,
            @as(f32, @floatFromInt(self.g)) / 255.0,
            @as(f32, @floatFromInt(self.b)) / 255.0,
            @as(f32, @floatFromInt(self.a)) / 255.0,
        };
    }

    pub const WHITE = Color.rgb(255, 255, 255);
    pub const BLACK = Color.rgb(0, 0, 0);
    pub const TRANSPARENT = Color.rgba(0, 0, 0, 0);
    pub const RED = Color.rgb(255, 0, 0);
    pub const GREEN = Color.rgb(0, 255, 0);
    pub const BLUE = Color.rgb(0, 0, 255);
};

pub const Style = extern struct {
    display: Display = .flex,
    position: Position = .relative,
    overflow: Overflow = .visible,
    direction: Direction = .column,
    justify: JustifyContent = .flex_start,
    align_items: AlignItems = .stretch,
    align_self: AlignSelf = .auto,
    wrap: Wrap = .no_wrap,
    flex_grow: f32 = 0,
    flex_shrink: f32 = 1,
    flex_basis: Length = .auto(),
    width: Length = .auto(),
    height: Length = .auto(),
    min_width: Length = .auto(),
    min_height: Length = .auto(),
    max_width: Length = .auto(),
    max_height: Length = .auto(),
    padding: Rect = .{},
    margin: Rect = .{},
    border_width: f32 = 0,
    border_radius: f32 = 0,
    background: Color = .TRANSPARENT,
    border_color: Color = .TRANSPARENT,
    color: Color = .WHITE,
    shadow_radius: f32 = 0,
    shadow_offset_x: f32 = 0,
    shadow_offset_y: f32 = 0,
    shadow_color: Color = .rgba(0, 0, 0, 128),
    opacity: f32 = 1.0,
    z_index: i32 = 0,
    font_size: f32 = 14,

    pub fn default() Style {
        return .{};
    }

    pub fn flexRow() Style {
        var s = Style{};
        s.direction = .row;
        return s;
    }

    pub fn flexColumn() Style {
        var s = Style{};
        s.direction = .column;
        return s;
    }
};

pub const StyleStore = struct {
    const Self = @This();

    styles: [MAX_STYLES]Style align(CACHE_LINE) = undefined,
    active: [MAX_STYLES]bool = [_]bool{false} ** MAX_STYLES,
    count: u32 = 0,
    free_list: [MAX_STYLES]u32 = undefined,
    free_count: u32 = 0,

    pub fn init() Self {
        @setEvalBranchQuota(MAX_STYLES + 1000);
        var self = Self{};
        var i: u32 = 0;
        while (i < MAX_STYLES) : (i += 1) {
            self.free_list[MAX_STYLES - 1 - i] = i;
        }
        self.free_count = MAX_STYLES;
        return self;
    }

    pub fn alloc(self: *Self) StyleId {
        if (self.free_count == 0) return INVALID_STYLE;
        self.free_count -= 1;
        const id = self.free_list[self.free_count];
        self.styles[id] = Style.default();
        self.active[id] = true;
        self.count += 1;
        return id;
    }

    pub fn free(self: *Self, id: StyleId) void {
        if (id >= MAX_STYLES or !self.active[id]) return;
        self.active[id] = false;
        self.free_list[self.free_count] = id;
        self.free_count += 1;
        self.count -|= 1;
    }

    pub fn get(self: *const Self, id: StyleId) ?*const Style {
        if (id >= MAX_STYLES or !self.active[id]) return null;
        return &self.styles[id];
    }

    pub fn getMut(self: *Self, id: StyleId) ?*Style {
        if (id >= MAX_STYLES or !self.active[id]) return null;
        return &self.styles[id];
    }

    pub inline fn activeCount(self: *const Self) u32 {
        return self.count;
    }
};

test "Color: fromHex" {
    const c = Color.fromHex(0xFF8040);
    try testing.expectEqual(@as(u8, 255), c.r);
    try testing.expectEqual(@as(u8, 128), c.g);
    try testing.expectEqual(@as(u8, 64), c.b);
    try testing.expectEqual(@as(u8, 255), c.a);
}

test "Color: toFloats" {
    const c = Color.rgb(128, 64, 32);
    const f = c.toFloats();
    try testing.expectApproxEqAbs(@as(f32, 128.0 / 255.0), f[0], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 64.0 / 255.0), f[1], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 32.0 / 255.0), f[2], 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 1.0), f[3], 1e-4);
}

test "Length: resolve px" {
    const l = Length.px(100);
    try testing.expectApproxEqAbs(@as(f32, 100), l.resolve(500), 1e-6);
}

test "Length: resolve percent" {
    const l = Length.pct(50);
    try testing.expectApproxEqAbs(@as(f32, 250), l.resolve(500), 1e-6);
}

test "Length: resolve auto" {
    const l = Length.auto();
    try testing.expectApproxEqAbs(@as(f32, 0), l.resolve(500), 1e-6);
}

test "Rect: all" {
    const r = Rect.all(10);
    try testing.expectApproxEqAbs(@as(f32, 10), r.top, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 10), r.right, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 10), r.bottom, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 10), r.left, 1e-6);
}

test "Rect: horizontal and vertical" {
    const r = Rect{ .top = 1, .right = 2, .bottom = 3, .left = 4 };
    try testing.expectApproxEqAbs(@as(f32, 6), r.horizontal(), 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 4), r.vertical(), 1e-6);
}

test "StyleStore: alloc and free" {
    var store = StyleStore.init();
    const id1 = store.alloc();
    const id2 = store.alloc();
    try testing.expect(id1 != INVALID_STYLE);
    try testing.expect(id2 != INVALID_STYLE);
    try testing.expectEqual(@as(u32, 2), store.activeCount());
    store.free(id1);
    try testing.expectEqual(@as(u32, 1), store.activeCount());
    const id3 = store.alloc();
    try testing.expectEqual(id1, id3);
    try testing.expectEqual(@as(u32, 2), store.activeCount());
}

test "StyleStore: get and modify" {
    var store = StyleStore.init();
    const id = store.alloc();
    const style = store.getMut(id).?;
    style.flex_grow = 1;
    style.background = Color.rgb(255, 0, 0);
    style.border_radius = 8;
    const got = store.get(id).?;
    try testing.expectApproxEqAbs(@as(f32, 1), got.flex_grow, 1e-6);
    try testing.expectEqual(@as(u8, 255), got.background.r);
    try testing.expectApproxEqAbs(@as(f32, 8), got.border_radius, 1e-6);
}

test "StyleStore: overflow returns null" {
    const store = StyleStore.init();
    try testing.expect(store.get(MAX_STYLES) == null);
}

test "Style: flexRow defaults" {
    const s = Style.flexRow();
    try testing.expectEqual(Direction.row, s.direction);
    try testing.expectEqual(Display.flex, s.display);
    try testing.expectEqual(AlignItems.stretch, s.align_items);
}

test "perf: alloc+free 100K" {
    var store = StyleStore.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const id = store.alloc();
        store.free(id);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: modify 2K styles" {
    var store = StyleStore.init();
    var ids: [2048]StyleId = undefined;
    var i: u32 = 0;
    while (i < 2048) : (i += 1) {
        ids[i] = store.alloc();
    }
    var timer = try std.time.Timer.start();
    i = 0;
    while (i < 2048) : (i += 1) {
        const s = store.getMut(ids[i]).?;
        s.flex_grow = @as(f32, @floatFromInt(i));
        s.background = Color.rgb(@intCast(i % 256), 0, 0);
    }
    try testing.expect(timer.read() < 50_000_000);
}

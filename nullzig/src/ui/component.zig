const std = @import("std");
const testing = std.testing;
const style_mod = @import("style.zig");
const layout_mod = @import("layout.zig");

const CACHE_LINE: usize = 64;

pub const EntityId = u32;
pub const INVALID_ENTITY: EntityId = std.math.maxInt(u32);
const MAX_ENTITIES: usize = 1024;

pub const ElementType = enum(u8) {
    container,
    text,
    button,
    image,
    custom,
};

pub const MAX_TEXT_LEN: usize = 128;

pub const ElementData = extern struct {
    element_type: ElementType = .container,
    visible: bool = true,
    interactive: bool = false,
    text_len: u16 = 0,
    image_id: u32 = 0,
    custom_tag: u32 = 0,
    _pad: [4]u8 = .{ 0, 0, 0, 0 },
    text_buf: [MAX_TEXT_LEN]u8 = .{0} ** MAX_TEXT_LEN,
};

pub const ComponentStore = struct {
    const Self = @This();

    entities: [MAX_ENTITIES]EntityId align(CACHE_LINE) = undefined,
    active_mask: [MAX_ENTITIES]bool = [_]bool{false} ** MAX_ENTITIES,
    dirty_mask: [MAX_ENTITIES]bool = [_]bool{false} ** MAX_ENTITIES,
    parent: [MAX_ENTITIES]EntityId = [_]EntityId{INVALID_ENTITY} ** MAX_ENTITIES,
    children: [MAX_ENTITIES][32]EntityId = undefined,
    child_count: [MAX_ENTITIES]u8 = [_]u8{0} ** MAX_ENTITIES,
    style_id: [MAX_ENTITIES]style_mod.StyleId = undefined,
    layout_id: [MAX_ENTITIES]layout_mod.LayoutId = undefined,
    element: [MAX_ENTITIES]ElementData = undefined,
    z_index: [MAX_ENTITIES]i32 = [_]i32{0} ** MAX_ENTITIES,
    count: u32 = 0,
    free_list: [MAX_ENTITIES]EntityId = undefined,
    free_count: u32 = 0,
    style_store: *style_mod.StyleStore,
    layout_engine: *layout_mod.LayoutEngine,

    pub fn init(ss: *style_mod.StyleStore, le: *layout_mod.LayoutEngine) Self {
        @setEvalBranchQuota(MAX_ENTITIES + 1000);
        var self = Self{
            .style_store = ss,
            .layout_engine = le,
        };
        var i: u32 = 0;
        while (i < MAX_ENTITIES) : (i += 1) {
            self.free_list[MAX_ENTITIES - 1 - i] = i;
            self.children[i] = [_]EntityId{INVALID_ENTITY} ** 32;
        }
        self.free_count = MAX_ENTITIES;
        return self;
    }

    pub fn create(self: *Self, etype: ElementType) EntityId {
        if (self.free_count == 0) return INVALID_ENTITY;
        self.free_count -= 1;
        const id = self.free_list[self.free_count];
        const sid = self.style_store.alloc();
        const lid = self.layout_engine.alloc(sid);
        self.entities[id] = id;
        self.active_mask[id] = true;
        self.parent[id] = INVALID_ENTITY;
        self.child_count[id] = 0;
        self.children[id] = [_]EntityId{INVALID_ENTITY} ** 32;
        self.style_id[id] = sid;
        self.layout_id[id] = lid;
        self.element[id] = .{ .element_type = etype };
        self.z_index[id] = 0;
        self.count += 1;
        return id;
    }

    pub fn destroy(self: *Self, id: EntityId) void {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return;
        var stack: [MAX_ENTITIES]EntityId = undefined;
        var stack_len: u32 = 0;
        stack[0] = id;
        stack_len = 1;
        while (stack_len > 0) {
            stack_len -= 1;
            const current = stack[stack_len];
            if (!self.active_mask[current]) continue;
            var ci: u8 = 0;
            while (ci < self.child_count[current]) : (ci += 1) {
                const child = self.children[current][ci];
                if (child != INVALID_ENTITY and self.active_mask[child]) {
                    stack[stack_len] = child;
                    stack_len += 1;
                }
            }
        }
        var parent_to_dirty: EntityId = INVALID_ENTITY;
        if (id < MAX_ENTITIES and self.active_mask[id]) {
            parent_to_dirty = self.parent[id];
        }
        stack[stack_len] = id;
        stack_len = 1;
        while (stack_len > 0) {
            stack_len -= 1;
            const current = stack[stack_len];
            if (!self.active_mask[current]) continue;
            if (self.parent[current] != INVALID_ENTITY) {
                self.removeChild(self.parent[current], current);
            }
            self.style_store.free(self.style_id[current]);
            self.layout_engine.free(self.layout_id[current]);
            self.active_mask[current] = false;
            self.dirty_mask[current] = false;
            self.free_list[self.free_count] = current;
            self.free_count += 1;
            self.count -|= 1;
        }
        if (parent_to_dirty < MAX_ENTITIES and self.active_mask[parent_to_dirty]) {
            var p: EntityId = parent_to_dirty;
            while (p < MAX_ENTITIES and self.active_mask[p]) {
                self.dirty_mask[p] = true;
                p = self.parent[p];
            }
        }
    }

    pub fn markDirty(self: *Self, id: EntityId) void {
        var cur: EntityId = id;
        while (cur < MAX_ENTITIES and self.active_mask[cur]) {
            if (self.dirty_mask[cur]) return;
            self.dirty_mask[cur] = true;
            cur = self.parent[cur];
        }
    }

    pub fn markAllDirty(self: *Self) void {
        var i: u32 = 0;
        while (i < MAX_ENTITIES) : (i += 1) {
            if (self.active_mask[i]) self.dirty_mask[i] = true;
        }
    }

    pub inline fn isDirty(self: *const Self, id: EntityId) bool {
        return id < MAX_ENTITIES and self.dirty_mask[id];
    }

    pub fn clearDirty(self: *Self, id: EntityId) void {
        if (id < MAX_ENTITIES) self.dirty_mask[id] = false;
    }

    pub fn addChild(self: *Self, parent_id: EntityId, child_id: EntityId) void {
        if (parent_id >= MAX_ENTITIES or child_id >= MAX_ENTITIES) return;
        if (!self.active_mask[parent_id] or !self.active_mask[child_id]) return;
        if (self.child_count[parent_id] < 32) {
            self.children[parent_id][self.child_count[parent_id]] = child_id;
            self.child_count[parent_id] += 1;
            self.parent[child_id] = parent_id;
            self.layout_engine.addChild(self.layout_id[parent_id], self.layout_id[child_id]);
            self.markDirty(parent_id);
        }
    }

    pub fn removeChild(self: *Self, parent_id: EntityId, child_id: EntityId) void {
        if (parent_id >= MAX_ENTITIES or child_id >= MAX_ENTITIES) return;
        var i: u8 = 0;
        while (i < self.child_count[parent_id]) : (i += 1) {
            if (self.children[parent_id][i] == child_id) {
                self.children[parent_id][i] = self.children[parent_id][self.child_count[parent_id] - 1];
                self.children[parent_id][self.child_count[parent_id] - 1] = INVALID_ENTITY;
                self.child_count[parent_id] -|= 1;
                self.parent[child_id] = INVALID_ENTITY;
                return;
            }
        }
    }

    pub inline fn alive(self: *const Self, id: EntityId) bool {
        return id < MAX_ENTITIES and self.active_mask[id];
    }

    pub inline fn getStyle(self: *const Self, id: EntityId) ?*style_mod.Style {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return null;
        return self.style_store.getMut(self.style_id[id]);
    }

    pub inline fn getStyleConst(self: *const Self, id: EntityId) ?*const style_mod.Style {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return null;
        return self.style_store.get(self.style_id[id]);
    }

    pub inline fn getLayout(self: *const Self, id: EntityId) ?*const layout_mod.LayoutRect {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return null;
        const node = self.layout_engine.get(self.layout_id[id]) orelse return null;
        return &node.rect;
    }

    pub inline fn getElement(self: *const Self, id: EntityId) ?*const ElementData {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return null;
        return &self.element[id];
    }

    pub inline fn getElementMut(self: *Self, id: EntityId) ?*ElementData {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return null;
        return &self.element[id];
    }

    pub fn setText(self: *Self, id: EntityId, text: []const u8) void {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return;
        const copy_len = @min(text.len, MAX_TEXT_LEN);
        @memcpy(self.element[id].text_buf[0..copy_len], text[0..copy_len]);
        self.element[id].text_len = @intCast(copy_len);
        self.markDirty(id);
    }

    pub fn getText(self: *const Self, id: EntityId) ?[]const u8 {
        if (id >= MAX_ENTITIES or !self.active_mask[id]) return null;
        const e = &self.element[id];
        if (e.text_len > 0) {
            return e.text_buf[0..e.text_len];
        }
        return null;
    }

    pub fn setZIndex(self: *Self, id: EntityId, z: i32) void {
        if (id < MAX_ENTITIES) {
            self.z_index[id] = z;
            self.markDirty(id);
        }
    }

    pub fn activeCount(self: *const Self) u32 {
        return self.count;
    }
};

test "ComponentStore: create and destroy" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const e1 = cs.create(.container);
    try testing.expect(e1 != INVALID_ENTITY);
    try testing.expectEqual(@as(u32, 1), cs.activeCount());

    const e2 = cs.create(.text);
    try testing.expect(e2 != INVALID_ENTITY);
    try testing.expectEqual(@as(u32, 2), cs.activeCount());

    cs.destroy(e1);
    try testing.expectEqual(@as(u32, 1), cs.activeCount());
    try testing.expect(!cs.alive(e1));
    try testing.expect(cs.alive(e2));
}

test "ComponentStore: parent-child" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const parent = cs.create(.container);
    const child = cs.create(.text);
    cs.addChild(parent, child);

    try testing.expectEqual(@as(u8, 1), cs.child_count[parent]);
    try testing.expectEqual(parent, cs.parent[child]);
}

test "ComponentStore: setText and getText" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const e = cs.create(.text);
    cs.setText(e, "hello world");
    const t = cs.getText(e);
    try testing.expect(t != null);
    try testing.expect(std.mem.eql(u8, "hello world", t.?));
}

test "ComponentStore: style access" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const e = cs.create(.container);
    const s = cs.getStyle(e).?;
    s.flex_grow = 2;
    s.background = style_mod.Color.rgb(255, 0, 0);

    const got = cs.getStyleConst(e).?;
    try testing.expectApproxEqAbs(@as(f32, 2), got.flex_grow, 1e-6);
    try testing.expectEqual(@as(u8, 255), got.background.r);
}

test "ComponentStore: layout access" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(400, 300);
    var cs = ComponentStore.init(&ss, &le);

    const parent = cs.create(.container);
    const child = cs.create(.container);
    cs.addChild(parent, child);

    le.compute();
    const rect = cs.getLayout(parent);
    try testing.expect(rect != null);
}

test "ComponentStore: removeChild" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const parent = cs.create(.container);
    const child = cs.create(.text);
    cs.addChild(parent, child);
    try testing.expectEqual(@as(u8, 1), cs.child_count[parent]);

    cs.removeChild(parent, child);
    try testing.expectEqual(@as(u8, 0), cs.child_count[parent]);
    try testing.expectEqual(INVALID_ENTITY, cs.parent[child]);
}

test "ComponentStore: destroy removes from parent" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const parent = cs.create(.container);
    const child = cs.create(.text);
    cs.addChild(parent, child);
    cs.destroy(child);

    try testing.expectEqual(@as(u8, 0), cs.child_count[parent]);
    try testing.expect(!cs.alive(child));
}

test "ComponentStore: zIndex" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const e = cs.create(.container);
    cs.setZIndex(e, 10);
    try testing.expectEqual(@as(i32, 10), cs.z_index[e]);
}

test "perf: create+destroy 10K entities" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 10_000) : (i += 1) {
        const e = cs.create(.container);
        cs.setText(e, "test");
        cs.destroy(e);
    }
    try testing.expect(timer.read() < 500_000_000);
}

test "ComponentStore: markDirty propagates upward" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    const child = cs.create(.text);
    cs.addChild(root, child);

    cs.markDirty(child);
    try testing.expect(cs.isDirty(child));
    try testing.expect(cs.isDirty(root));
}

test "ComponentStore: markDirty stops at already dirty" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    const child = cs.create(.text);
    cs.addChild(root, child);

    cs.markDirty(root);
    cs.markDirty(child);
    try testing.expect(cs.isDirty(root));
    try testing.expect(cs.isDirty(child));
}

test "ComponentStore: clearDirty" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.markDirty(root);
    try testing.expect(cs.isDirty(root));
    cs.clearDirty(root);
    try testing.expect(!cs.isDirty(root));
}

test "ComponentStore: setText marks dirty" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const e = cs.create(.text);
    cs.clearDirty(e);
    cs.setText(e, "hello");
    try testing.expect(cs.isDirty(e));
}

test "ComponentStore: destroy marks parent dirty" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    const child = cs.create(.text);
    cs.addChild(root, child);
    cs.clearDirty(root);
    cs.clearDirty(child);
    cs.destroy(child);
    try testing.expect(cs.isDirty(root));
}

test "ComponentStore: markAllDirty" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = ComponentStore.init(&ss, &le);

    const e1 = cs.create(.container);
    const e2 = cs.create(.text);
    cs.markAllDirty();
    try testing.expect(cs.isDirty(e1));
    try testing.expect(cs.isDirty(e2));
}

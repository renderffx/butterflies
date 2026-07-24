const std = @import("std");
const testing = std.testing;

const CACHE_LINE: usize = 64;

pub const NodeId = u32;
pub const INVALID_NODE: NodeId = std.math.maxInt(u32);

pub const NodeType = enum(u8) {
    element,
    text,
    signal_text,
    component,
    fragment,
};

pub const Attr = struct {
    key: []const u8,
    value: []const u8,
};

pub const UINode = struct {
    id: NodeId,
    node_type: NodeType,
    tag: ?[]const u8 = null,
    text_content: ?[]const u8 = null,
    attrs: [16]Attr = undefined,
    attr_count: u8 = 0,
    children: [32]NodeId = undefined,
    child_count: u8 = 0,
    parent: NodeId = INVALID_NODE,
    dirty: bool = true,
    version: u64 = 0,
};

pub const NodeTree = struct {
    const Self = @This();
    const MAX_NODES: usize = 256;

    nodes: [MAX_NODES]UINode align(CACHE_LINE) = undefined,
    free_list: [MAX_NODES]NodeId = undefined,
    free_count: u32 = 0,
    active_count: u32 = 0,

    pub fn init() Self {
        var self = Self{};
        var i: u32 = 0;
        while (i < MAX_NODES) : (i += 1) {
            self.free_list[MAX_NODES - 1 - i] = i;
        }
        self.free_count = MAX_NODES;
        return self;
    }

    pub fn setup(self: *Self) void {
        var i: u32 = 0;
        while (i < MAX_NODES) : (i += 1) {
            self.free_list[MAX_NODES - 1 - i] = i;
        }
        self.free_count = MAX_NODES;
    }

    pub fn alloc(self: *Self, node_type: NodeType) NodeId {
        if (self.free_count == 0) return INVALID_NODE;
        self.free_count -= 1;
        const id = self.free_list[self.free_count];
        self.nodes[id] = UINode{ .id = id, .node_type = node_type };
        self.active_count += 1;
        return id;
    }

    pub fn free(self: *Self, id: NodeId) void {
        if (id >= MAX_NODES) return;
        if (self.nodes[id].parent != INVALID_NODE) {
            self.removeChild(self.nodes[id].parent, id);
        }
        var ci: u8 = 0;
        while (ci < self.nodes[id].child_count) : (ci += 1) {
            const child_id = self.nodes[id].children[ci];
            if (child_id < MAX_NODES) self.nodes[child_id].parent = INVALID_NODE;
        }
        self.nodes[id] = undefined;
        self.free_list[self.free_count] = id;
        self.free_count += 1;
        self.active_count -|= 1;
    }

    pub fn get(self: *const Self, id: NodeId) ?*const UINode {
        if (id >= MAX_NODES) return null;
        return &self.nodes[id];
    }

    pub fn getMut(self: *Self, id: NodeId) ?*UINode {
        if (id >= MAX_NODES) return null;
        return &self.nodes[id];
    }

    pub fn addChild(self: *Self, parent_id: NodeId, child_id: NodeId) void {
        if (parent_id >= MAX_NODES or child_id >= MAX_NODES) return;
        const parent = &self.nodes[parent_id];
        if (parent.child_count < 32) {
            self.nodes[parent_id].children[parent.child_count] = child_id;
            self.nodes[parent_id].child_count += 1;
            self.nodes[child_id].parent = parent_id;
        }
    }

    pub fn removeChild(self: *Self, parent_id: NodeId, child_id: NodeId) void {
        if (parent_id >= MAX_NODES or child_id >= MAX_NODES) return;
        const p = &self.nodes[parent_id];
        var i: u8 = 0;
        while (i < p.child_count) : (i += 1) {
            if (p.children[i] == child_id) {
                self.nodes[parent_id].children[i] = p.children[p.child_count - 1];
                self.nodes[parent_id].child_count -= 1;
                self.nodes[child_id].parent = INVALID_NODE;
                return;
            }
        }
    }

    pub fn setAttr(self: *Self, id: NodeId, key: []const u8, value: []const u8) void {
        if (id >= MAX_NODES) return;
        const node = &self.nodes[id];
        var i: u8 = 0;
        while (i < node.attr_count) : (i += 1) {
            if (std.mem.eql(u8, node.attrs[i].key, key)) {
                self.nodes[id].attrs[i].value = value;
                self.nodes[id].dirty = true;
                return;
            }
        }
        if (node.attr_count < 16) {
            self.nodes[id].attrs[node.attr_count] = .{ .key = key, .value = value };
            self.nodes[id].attr_count += 1;
            self.nodes[id].dirty = true;
        }
    }

    pub fn setText(self: *Self, id: NodeId, text: []const u8) void {
        if (id >= MAX_NODES) return;
        self.nodes[id].text_content = text;
        self.nodes[id].dirty = true;
    }

    pub fn markClean(self: *Self, id: NodeId) void {
        if (id >= MAX_NODES) return;
        self.nodes[id].dirty = false;
    }

    pub fn isDirty(self: *const Self, id: NodeId) bool {
        if (id >= MAX_NODES) return false;
        return self.nodes[id].dirty;
    }

    pub fn childAt(self: *const Self, id: NodeId, index: u8) ?NodeId {
        if (id >= MAX_NODES) return null;
        if (index >= self.nodes[id].child_count) return null;
        return self.nodes[id].children[index];
    }
};

test "init" {
    const tree = NodeTree.init();
    try testing.expectEqual(@as(u32, 256), tree.free_count);
    try testing.expectEqual(@as(u32, 0), tree.active_count);
}

test "alloc returns sequential ids" {
    var tree = NodeTree.init();
    const id0 = tree.alloc(.element);
    const id1 = tree.alloc(.text);
    const id2 = tree.alloc(.signal_text);
    try testing.expectEqual(@as(NodeId, 0), id0);
    try testing.expectEqual(@as(NodeId, 1), id1);
    try testing.expectEqual(@as(NodeId, 2), id2);
    try testing.expectEqual(@as(u32, 3), tree.active_count);
}

test "alloc and free" {
    var tree = NodeTree.init();
    const id = tree.alloc(.element);
    tree.free(id);
    try testing.expectEqual(@as(u32, 256), tree.free_count);
    try testing.expectEqual(@as(u32, 0), tree.active_count);
}

test "free reuses ids" {
    var tree = NodeTree.init();
    const id0 = tree.alloc(.element);
    _ = tree.alloc(.element);
    tree.free(id0);
    const id2 = tree.alloc(.element);
    try testing.expectEqual(id0, id2);
    try testing.expectEqual(@as(u32, 2), tree.active_count);
}

test "get node" {
    var tree = NodeTree.init();
    const id = tree.alloc(.element);
    const node = tree.get(id);
    try testing.expect(node != null);
    try testing.expectEqual(NodeType.element, node.?.node_type);
}

test "addChild and childAt" {
    var tree = NodeTree.init();
    const parent = tree.alloc(.element);
    const child0 = tree.alloc(.text);
    const child1 = tree.alloc(.text);
    tree.addChild(parent, child0);
    tree.addChild(parent, child1);
    try testing.expectEqual(@as(NodeId, child0), tree.childAt(parent, 0).?);
    try testing.expectEqual(@as(NodeId, child1), tree.childAt(parent, 1).?);
    try testing.expectEqual(parent, tree.nodes[child0].parent);
    try testing.expectEqual(parent, tree.nodes[child1].parent);
}

test "removeChild" {
    var tree = NodeTree.init();
    const parent = tree.alloc(.element);
    const child0 = tree.alloc(.text);
    const child1 = tree.alloc(.text);
    tree.addChild(parent, child0);
    tree.addChild(parent, child1);
    tree.removeChild(parent, child0);
    try testing.expectEqual(@as(u8, 1), tree.nodes[parent].child_count);
    try testing.expectEqual(@as(NodeId, child1), tree.childAt(parent, 0).?);
    try testing.expectEqual(INVALID_NODE, tree.nodes[child0].parent);
}

test "setAttr" {
    var tree = NodeTree.init();
    const id = tree.alloc(.element);
    tree.setAttr(id, "class", "btn");
    tree.setAttr(id, "id", "main");
    try testing.expectEqual(@as(u8, 2), tree.nodes[id].attr_count);
    try testing.expect(tree.isDirty(id));
}

test "setAttr overwrites same key" {
    var tree = NodeTree.init();
    const id = tree.alloc(.element);
    tree.setAttr(id, "class", "btn");
    tree.setAttr(id, "class", "btn-active");
    try testing.expectEqual(@as(u8, 1), tree.nodes[id].attr_count);
    try testing.expect(std.mem.eql(u8, "btn-active", tree.nodes[id].attrs[0].value));
}

test "setText" {
    var tree = NodeTree.init();
    const id = tree.alloc(.text);
    tree.setText(id, "hello");
    try testing.expectEqual(@as(?[]const u8, "hello"), tree.nodes[id].text_content);
    try testing.expect(tree.isDirty(id));
}

test "markClean" {
    var tree = NodeTree.init();
    const id = tree.alloc(.text);
    tree.setText(id, "x");
    try testing.expect(tree.isDirty(id));
    tree.markClean(id);
    try testing.expect(!tree.isDirty(id));
}

test "child overflow capped at 32" {
    var tree = NodeTree.init();
    const parent = tree.alloc(.element);
    var i: u32 = 0;
    while (i < 40) : (i += 1) {
        const child = tree.alloc(.text);
        tree.addChild(parent, child);
    }
    try testing.expectEqual(@as(u8, 32), tree.nodes[parent].child_count);
}

test "getMut modifies node" {
    var tree = NodeTree.init();
    const id = tree.alloc(.element);
    const node = tree.getMut(id).?;
    node.dirty = false;
    try testing.expect(!tree.isDirty(id));
}

test "get out of range returns null" {
    var tree = NodeTree.init();
    try testing.expect(tree.get(9999) == null);
}

test "perf: 100K alloc+free" {
    var tree = NodeTree.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const id = tree.alloc(.element);
        tree.free(id);
    }
    try testing.expect(timer.read() < 200_000_000);
}

test "perf: build 200 node tree" {
    var tree = NodeTree.init();
    var timer = try std.time.Timer.start();
    const root = tree.alloc(.element);
    var i: u32 = 0;
    while (i < 200) : (i += 1) {
        const child = tree.alloc(.element);
        tree.addChild(root, child);
        tree.setAttr(child, "id", "item");
        tree.setText(child, "text");
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
    try testing.expectEqual(@as(u8, 32), tree.nodes[root].child_count);
}

test "perf: attr set/get 100K" {
    var tree = NodeTree.init();
    const id = tree.alloc(.element);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        tree.setAttr(id, "class", "active");
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
}

test "perf: deep tree 200 nodes" {
    var tree = NodeTree.init();
    var timer = try std.time.Timer.start();
    var parent = tree.alloc(.element);
    var i: u32 = 0;
    while (i < 200) : (i += 1) {
        const child = tree.alloc(.text);
        tree.addChild(parent, child);
        tree.setText(child, "leaf");
        parent = child;
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
}

test "regression: free invalid id is no-op" {
    var tree = NodeTree.init();
    tree.free(9999);
    tree.free(std.math.maxInt(u32));
    try testing.expectEqual(@as(u32, 256), tree.free_count);
}

test "regression: addChild invalid ids are rejected" {
    var tree = NodeTree.init();
    const parent = tree.alloc(.element);
    tree.addChild(parent, 9999);
    try testing.expectEqual(@as(u8, 0), tree.nodes[parent].child_count);
    tree.addChild(9999, parent);
    try testing.expectEqual(@as(u8, 0), tree.nodes[parent].child_count);
}

test "regression: setAttr invalid id is no-op" {
    var tree = NodeTree.init();
    tree.setAttr(9999, "class", "btn");
    tree.setAttr(std.math.maxInt(u32), "id", "main");
}

test "regression: setText invalid id is no-op" {
    var tree = NodeTree.init();
    tree.setText(9999, "hello");
}

test "regression: markClean invalid id is no-op" {
    var tree = NodeTree.init();
    tree.markClean(9999);
}

test "regression: isDirty invalid id returns false" {
    var tree = NodeTree.init();
    try testing.expect(!tree.isDirty(9999));
}

test "regression: childAt invalid id returns null" {
    var tree = NodeTree.init();
    try testing.expect(tree.childAt(9999, 0) == null);
    const id = tree.alloc(.element);
    try testing.expect(tree.childAt(id, 0) == null);
}

test "regression: removeChild invalid ids are no-op" {
    var tree = NodeTree.init();
    const p = tree.alloc(.element);
    const c = tree.alloc(.text);
    tree.addChild(p, c);
    tree.removeChild(9999, c);
    tree.removeChild(p, 9999);
    try testing.expectEqual(@as(u8, 1), tree.nodes[p].child_count);
}

test "regression: free with parent removes from parent" {
    var tree = NodeTree.init();
    const parent = tree.alloc(.element);
    const child = tree.alloc(.text);
    tree.addChild(parent, child);
    tree.free(child);
    try testing.expectEqual(@as(u8, 0), tree.nodes[parent].child_count);
}

test "perf: 100K random id operations" {
    var tree = NodeTree.init();
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100_000) : (i += 1) {
        const id = tree.alloc(.element);
        tree.setAttr(id, "key", "val");
        tree.setText(id, "text");
        tree.free(id);
    }
    const elapsed = timer.read();
    try testing.expect(elapsed < 100_000_000);
}

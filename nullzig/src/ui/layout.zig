const std = @import("std");
const testing = std.testing;
const style = @import("style.zig");

const CACHE_LINE: usize = 64;

pub const LayoutId = u32;
pub const INVALID_LAYOUT: LayoutId = std.math.maxInt(u32);
const MAX_LAYOUTS: usize = 1024;

pub const LayoutRect = extern struct {
    x: f32 = 0,
    y: f32 = 0,
    w: f32 = 0,
    h: f32 = 0,
    content_w: f32 = 0,
    content_h: f32 = 0,

    pub fn contains(self: LayoutRect, px: f32, py: f32) bool {
        return px >= self.x and px <= self.x + self.w and py >= self.y and py <= self.y + self.h;
    }

    pub fn containsPadding(self: LayoutRect, px: f32, py: f32) bool {
        return px >= self.x + self.content_w and px <= self.x + self.w - self.content_w and
            py >= self.y + self.content_h and py <= self.y + self.h - self.content_h;
    }
};

pub const LayoutNode = struct {
    id: LayoutId,
    parent: LayoutId = INVALID_LAYOUT,
    style_id: style.StyleId,
    children: [32]LayoutId = undefined,
    child_count: u8 = 0,
    rect: LayoutRect = .{},
    intrinsic_w: f32 = 0,
    intrinsic_h: f32 = 0,
    needs_layout: bool = true,
};

pub const LayoutEngine = struct {
    const Self = @This();

    nodes: [MAX_LAYOUTS]LayoutNode align(CACHE_LINE) = undefined,
    active: [MAX_LAYOUTS]bool = [_]bool{false} ** MAX_LAYOUTS,
    count: u32 = 0,
    free_list: [MAX_LAYOUTS]u32 = undefined,
    free_count: u32 = 0,
    root_width: f32 = 800,
    root_height: f32 = 600,
    style_store: *style.StyleStore,
    cached_root_id: ?LayoutId = null,
    dirty: bool = false,

    pub fn init(ss: *style.StyleStore) Self {
        @setEvalBranchQuota(MAX_LAYOUTS + 1000);
        var self = Self{
            .style_store = ss,
            .cached_root_id = null,
            .dirty = false,
        };
        var i: u32 = 0;
        while (i < MAX_LAYOUTS) : (i += 1) {
            self.free_list[MAX_LAYOUTS - 1 - i] = i;
        }
        self.free_count = MAX_LAYOUTS;
        return self;
    }

    pub fn setRootSize(self: *Self, w: f32, h: f32) void {
        self.root_width = w;
        self.root_height = h;
        self.dirty = true;
    }

    pub fn alloc(self: *Self, sid: style.StyleId) LayoutId {
        if (self.free_count == 0) return INVALID_LAYOUT;
        self.free_count -= 1;
        const id = self.free_list[self.free_count];
        self.nodes[id] = LayoutNode{ .id = id, .style_id = sid };
        self.active[id] = true;
        self.count += 1;
        self.dirty = true;
        self.cached_root_id = null;
        return id;
    }

    pub fn free(self: *Self, id: LayoutId) void {
        if (id >= MAX_LAYOUTS or !self.active[id]) return;
        const parent_id = self.nodes[id].parent;
        if (parent_id < MAX_LAYOUTS and self.active[parent_id]) {
            var ci: u8 = 0;
            while (ci < self.nodes[parent_id].child_count) : (ci += 1) {
                if (self.nodes[parent_id].children[ci] == id) {
                    const last = self.nodes[parent_id].child_count - 1;
                    self.nodes[parent_id].children[ci] = self.nodes[parent_id].children[last];
                    self.nodes[parent_id].child_count -= 1;
                    break;
                }
            }
        }
        self.active[id] = false;
        self.free_list[self.free_count] = id;
        self.free_count += 1;
        self.count -|= 1;
        self.dirty = true;
        self.cached_root_id = null;
    }

    pub fn get(self: *const Self, id: LayoutId) ?*const LayoutNode {
        if (id >= MAX_LAYOUTS or !self.active[id]) return null;
        return &self.nodes[id];
    }

    pub fn getMut(self: *Self, id: LayoutId) ?*LayoutNode {
        if (id >= MAX_LAYOUTS or !self.active[id]) return null;
        self.nodes[id].needs_layout = true;
        return &self.nodes[id];
    }

    pub fn addChild(self: *Self, parent_id: LayoutId, child_id: LayoutId) void {
        if (parent_id >= MAX_LAYOUTS or child_id >= MAX_LAYOUTS) return;
        const p = &self.nodes[parent_id];
        if (p.child_count < 32) {
            self.nodes[parent_id].children[p.child_count] = child_id;
            self.nodes[parent_id].child_count += 1;
            self.nodes[child_id].parent = parent_id;
            self.markDirty(parent_id);
            self.dirty = true;
        }
    }

    pub fn setIntrinsic(self: *Self, id: LayoutId, w: f32, h: f32) void {
        if (id >= MAX_LAYOUTS) return;
        self.nodes[id].intrinsic_w = w;
        self.nodes[id].intrinsic_h = h;
        self.dirty = true;
        self.markDirty(id);
    }

    pub fn markDirty(self: *Self, id: LayoutId) void {
        var cur: LayoutId = id;
        while (cur < MAX_LAYOUTS) {
            if (!self.active[cur]) break;
            self.nodes[cur].needs_layout = true;
            cur = self.nodes[cur].parent;
        }
    }

    pub fn compute(self: *Self) void {
        if (self.activeCount() == 0) return;

        const root_id = self.cached_root_id orelse blk: {
            var i: u32 = 0;
            while (i < MAX_LAYOUTS) : (i += 1) {
                if (self.active[i] and self.nodes[i].parent == INVALID_LAYOUT) {
                    self.cached_root_id = i;
                    break :blk i;
                }
            }
            self.cached_root_id = null;
            return;
        };

        if (!self.dirty) return;

        self.nodes[root_id].needs_layout = true;
        self.measureNode(root_id, self.root_width, self.root_height);
        self.nodes[root_id].rect.w = self.root_width;
        self.nodes[root_id].rect.h = self.root_height;
        self.positionNode(root_id, 0, 0);
        self.dirty = false;
    }

    fn measureNode(self: *Self, id: LayoutId, avail_w: f32, avail_h: f32) void {
        if (!self.active[id]) return;
        if (!self.nodes[id].needs_layout) return;
        const s = self.style_store.get(self.nodes[id].style_id) orelse return;

        if (s.display == .none) {
            self.nodes[id].rect.w = 0;
            self.nodes[id].rect.h = 0;
            return;
        }

        const pad_h = s.padding.horizontal() + s.border_width * 2;
        const pad_v = s.padding.vertical() + s.border_width * 2;

        var content_w = s.width.resolve(avail_w);
        var content_h = s.height.resolve(avail_h);

        if (s.direction == .row) {
            var total_flex: f32 = 0;
            var fixed_w: f32 = 0;
            var ci: u8 = 0;
            while (ci < self.nodes[id].child_count) : (ci += 1) {
                const child_id = self.nodes[id].children[ci];
                if (!self.active[child_id]) continue;
                const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                if (cs.display == .none) continue;
                if (cs.flex_grow > 0) {
                    total_flex += cs.flex_grow;
                } else {
                    const cw = cs.width.resolve(avail_w - pad_h);
                    fixed_w += cw;
                }
            }
            if (content_w == 0 and total_flex > 0) {
                content_w = avail_w - pad_h;
            }
            var remaining = content_w - fixed_w;
            if (remaining < 0) remaining = 0;

            ci = 0;
            while (ci < self.nodes[id].child_count) : (ci += 1) {
                const child_id = self.nodes[id].children[ci];
                if (!self.active[child_id]) continue;
                const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                if (cs.display == .none) continue;
                const child_avail_w = if (cs.flex_grow > 0 and total_flex > 0) remaining * cs.flex_grow / total_flex else cs.width.resolve(content_w - pad_h);
                const child_avail_h = content_h;
                self.measureNode(child_id, child_avail_w, child_avail_h);
            }
            if (content_h == 0) {
                var max_h: f32 = 0;
                ci = 0;
                while (ci < self.nodes[id].child_count) : (ci += 1) {
                    const child_id = self.nodes[id].children[ci];
                    if (!self.active[child_id]) continue;
                    const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                    if (cs.display == .none) continue;
                    const ch = self.nodes[child_id].rect.h;
                    if (ch > max_h) max_h = ch;
                }
                content_h = max_h;
            }
        } else {
            var total_flex: f32 = 0;
            var fixed_h: f32 = 0;
            var ci: u8 = 0;
            while (ci < self.nodes[id].child_count) : (ci += 1) {
                const child_id = self.nodes[id].children[ci];
                if (!self.active[child_id]) continue;
                const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                if (cs.display == .none) continue;
                if (cs.flex_grow > 0) {
                    total_flex += cs.flex_grow;
                } else {
                    const ch = cs.height.resolve(avail_h - pad_v);
                    fixed_h += ch;
                }
            }
            if (content_h == 0 and total_flex > 0) {
                content_h = avail_h - pad_v;
            }
            var remaining = content_h - fixed_h;
            if (remaining < 0) remaining = 0;

            ci = 0;
            while (ci < self.nodes[id].child_count) : (ci += 1) {
                const child_id = self.nodes[id].children[ci];
                if (!self.active[child_id]) continue;
                const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                if (cs.display == .none) continue;
                const child_avail_h = if (cs.flex_grow > 0 and total_flex > 0) remaining * cs.flex_grow / total_flex else cs.height.resolve(content_h - pad_v);
                const child_avail_w = content_w;
                self.measureNode(child_id, child_avail_w, child_avail_h);
            }
            if (content_w == 0) {
                var max_w: f32 = 0;
                ci = 0;
                while (ci < self.nodes[id].child_count) : (ci += 1) {
                    const child_id = self.nodes[id].children[ci];
                    if (!self.active[child_id]) continue;
                    const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                    if (cs.display == .none) continue;
                    const cw = self.nodes[child_id].rect.w;
                    if (cw > max_w) max_w = cw;
                }
                content_w = max_w;
            }
        }

        self.nodes[id].rect.w = content_w + pad_h;
        self.nodes[id].rect.h = content_h + pad_v;
        self.nodes[id].rect.content_w = s.padding.left + s.border_width;
        self.nodes[id].rect.content_h = s.padding.top + s.border_width;
        self.nodes[id].needs_layout = false;
    }

    fn positionNode(self: *Self, id: LayoutId, px: f32, py: f32) void {
        if (!self.active[id]) return;
        self.nodes[id].rect.x = px;
        self.nodes[id].rect.y = py;

        const s = self.style_store.get(self.nodes[id].style_id) orelse return;
        if (s.display == .none) return;

        const pad_left = s.padding.left + s.border_width;
        const pad_top = s.padding.top + s.border_width;
        var cursor_x: f32 = px + pad_left;
        var cursor_y: f32 = py + pad_top;
        const content_w = self.nodes[id].rect.w - s.padding.horizontal() - s.border_width * 2;
        const content_h = self.nodes[id].rect.h - s.padding.vertical() - s.border_width * 2;

        if (s.direction == .row) {
            var ci: u8 = 0;
            while (ci < self.nodes[id].child_count) : (ci += 1) {
                const child_id = self.nodes[id].children[ci];
                if (!self.active[child_id]) continue;
                const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                if (cs.display == .none) continue;

                var cy = cursor_y;
                if (s.align_items == .center) {
                    cy = cursor_y + (content_h - self.nodes[child_id].rect.h) / 2;
                } else if (s.align_items == .flex_end) {
                    cy = cursor_y + content_h - self.nodes[child_id].rect.h;
                }

                self.positionNode(child_id, cursor_x, cy);
                cursor_x += self.nodes[child_id].rect.w;
            }
        } else {
            var ci: u8 = 0;
            while (ci < self.nodes[id].child_count) : (ci += 1) {
                const child_id = self.nodes[id].children[ci];
                if (!self.active[child_id]) continue;
                const cs = self.style_store.get(self.nodes[child_id].style_id) orelse continue;
                if (cs.display == .none) continue;

                var cx = cursor_x;
                if (s.align_items == .center) {
                    cx = cursor_x + (content_w - self.nodes[child_id].rect.w) / 2;
                } else if (s.align_items == .flex_end) {
                    cx = cursor_x + content_w - self.nodes[child_id].rect.w;
                }

                self.positionNode(child_id, cx, cursor_y);
                cursor_y += self.nodes[child_id].rect.h;
            }
        }
    }

    pub fn activeCount(self: *const Self) u32 {
        return self.count;
    }

    pub fn hitTest(self: *const Self, id: LayoutId, px: f32, py: f32) ?LayoutId {
        if (!self.active[id]) return null;
        const r = &self.nodes[id].rect;
        if (!r.contains(px, py)) return null;

        var i: u8 = self.nodes[id].child_count;
        while (i > 0) {
            i -= 1;
            const child_id = self.nodes[id].children[i];
            if (self.hitTest(child_id, px, py)) |hit| {
                return hit;
            }
        }
        return id;
    }
};

test "LayoutEngine: init" {
    var ss = style.StyleStore.init();
    var eng = LayoutEngine.init(&ss);
    try testing.expectEqual(@as(u32, 0), eng.activeCount());
}

test "LayoutEngine: alloc and free" {
    var ss = style.StyleStore.init();
    var eng = LayoutEngine.init(&ss);
    const sid = ss.alloc();
    const lid = eng.alloc(sid);
    try testing.expect(lid != INVALID_LAYOUT);
    try testing.expectEqual(@as(u32, 1), eng.activeCount());
    eng.free(lid);
    try testing.expectEqual(@as(u32, 0), eng.activeCount());
}

test "LayoutEngine: addChild" {
    var ss = style.StyleStore.init();
    var eng = LayoutEngine.init(&ss);
    const parent_sid = ss.alloc();
    const child_sid = ss.alloc();
    const pid = eng.alloc(parent_sid);
    const cid = eng.alloc(child_sid);
    eng.addChild(pid, cid);
    try testing.expectEqual(@as(u8, 1), eng.nodes[pid].child_count);
    try testing.expectEqual(pid, eng.nodes[cid].parent);
}

test "LayoutEngine: simple column layout" {
    var ss = style.StyleStore.init();
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(400, 300);

    const root_sid = ss.alloc();
    const child_sid = ss.alloc();

    const rid = eng.alloc(root_sid);
    const c1 = eng.alloc(child_sid);
    const c2 = eng.alloc(child_sid);
    eng.addChild(rid, c1);
    eng.addChild(rid, c2);

    eng.setIntrinsic(c1, 0, 50);
    eng.setIntrinsic(c2, 0, 50);

    eng.compute();
    try testing.expectApproxEqAbs(@as(f32, 400), eng.nodes[rid].rect.w, 1e-6);
    try testing.expect(eng.nodes[rid].rect.h >= 100);
}

test "LayoutEngine: simple row layout" {
    var ss = style.StyleStore.init();
    const root_sid = ss.alloc();
    ss.getMut(root_sid).?.direction = .row;
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(400, 300);

    const child_sid = ss.alloc();

    const rid = eng.alloc(root_sid);
    const c1 = eng.alloc(child_sid);
    const c2 = eng.alloc(child_sid);
    eng.addChild(rid, c1);
    eng.addChild(rid, c2);

    eng.setIntrinsic(c1, 100, 0);
    eng.setIntrinsic(c2, 100, 0);

    eng.compute();
    try testing.expect(eng.nodes[rid].rect.w >= 200);
}

test "LayoutEngine: hitTest" {
    var ss = style.StyleStore.init();
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(400, 300);

    const root_sid = ss.alloc();
    const rid = eng.alloc(root_sid);
    const child_sid = ss.alloc();
    const c1 = eng.alloc(child_sid);

    ss.getMut(child_sid).?.width = style.Length.px(100);
    ss.getMut(child_sid).?.height = style.Length.px(50);

    eng.addChild(rid, c1);
    eng.compute();

    const hit = eng.hitTest(rid, 10, 10);
    try testing.expect(hit != null);
}

test "LayoutEngine: root size" {
    var ss = style.StyleStore.init();
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(1920, 1080);
    try testing.expectApproxEqAbs(@as(f32, 1920), eng.root_width, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 1080), eng.root_height, 1e-6);
}

test "LayoutEngine: display none hides children" {
    var ss = style.StyleStore.init();
    const root_sid = ss.alloc();
    const hidden_sid = ss.alloc();
    ss.getMut(hidden_sid).?.display = .none;
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(400, 300);

    const rid = eng.alloc(root_sid);
    const c1 = eng.alloc(hidden_sid);
    eng.addChild(rid, c1);
    eng.compute();

    try testing.expectApproxEqAbs(@as(f32, 0), eng.nodes[c1].rect.w, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0), eng.nodes[c1].rect.h, 1e-6);
}

test "LayoutEngine: free removes from parent" {
    var ss = style.StyleStore.init();
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(400, 300);
    const root_sid = ss.alloc();
    const child_sid = ss.alloc();
    const rid = eng.alloc(root_sid);
    const c1 = eng.alloc(child_sid);
    const c2 = eng.alloc(child_sid);
    eng.addChild(rid, c1);
    eng.addChild(rid, c2);
    try testing.expectEqual(@as(u8, 2), eng.nodes[rid].child_count);
    eng.free(c1);
    try testing.expectEqual(@as(u8, 1), eng.nodes[rid].child_count);
    eng.free(c2);
    try testing.expectEqual(@as(u8, 0), eng.nodes[rid].child_count);
}

test "LayoutEngine: padding" {
    var ss = style.StyleStore.init();
    const root_sid = ss.alloc();
    ss.getMut(root_sid).?.padding = style.Rect.all(10);
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(400, 300);

    const rid = eng.alloc(root_sid);
    eng.compute();

    try testing.expectApproxEqAbs(@as(f32, 400), eng.nodes[rid].rect.w, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 300), eng.nodes[rid].rect.h, 1e-6);
}

test "perf: layout 1K nodes" {
    var ss = style.StyleStore.init();
    const root_sid = ss.alloc();
    const child_sid = ss.alloc();
    var eng = LayoutEngine.init(&ss);
    eng.setRootSize(1920, 1080);

    const rid = eng.alloc(root_sid);
    var i: u32 = 0;
    while (i < 1000 and i < MAX_LAYOUTS - 1) : (i += 1) {
        const cid = eng.alloc(child_sid);
        eng.addChild(rid, cid);
    }

    var timer = try std.time.Timer.start();
    eng.compute();
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

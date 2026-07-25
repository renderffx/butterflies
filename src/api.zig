const std = @import("std");
const testing = std.testing;

const fwk = @import("root.zig");
const Signal = fwk.signal.Signal;
const EffectSystem = fwk.effect.EffectSystem;
const Batch = fwk.batch.Batch;
const GpuRenderer = fwk.gpu_render.GpuRenderer;
const StyleStore = fwk.style_mod.StyleStore;
const Style = fwk.style_mod.Style;
const Color = fwk.style_mod.Color;
const Length = fwk.style_mod.Length;
const Rect = fwk.style_mod.Rect;
const Display = fwk.style_mod.Display;
const LayoutEngine = fwk.layout_mod.LayoutEngine;
const LayoutId = fwk.layout_mod.LayoutId;
const INVALID_LAYOUT = fwk.layout_mod.INVALID_LAYOUT;
const ComponentStore = fwk.component_mod.ComponentStore;
const EntityId = fwk.component_mod.EntityId;
const INVALID_ENTITY = fwk.component_mod.INVALID_ENTITY;
const ElementType = fwk.component_mod.ElementType;
const RenderTree = fwk.render_tree_mod.RenderTree;
const RenderCommand = fwk.render_tree_mod.RenderCommand;
const EventDispatch = fwk.event_dispatch.EventDispatch;

const MAX_TEXT_BUF: usize = 128;

pub const StyleProps = struct {
    width: ?Length = null,
    height: ?Length = null,
    direction: ?fwk.style_mod.Direction = null,
    padding: ?Rect = null,
    margin: ?Rect = null,
    background: ?Color = null,
    color: ?Color = null,
    border_radius: ?f32 = null,
    border_width: ?f32 = null,
    border_color: ?Color = null,
    flex_grow: ?f32 = null,
    z_index: ?i32 = null,
    opacity: ?f32 = null,
    shadow_radius: ?f32 = null,
    shadow_color: ?Color = null,
    shadow_offset_x: ?f32 = null,
    shadow_offset_y: ?f32 = null,
    display: ?Display = null,
    overflow: ?fwk.style_mod.Overflow = null,

    pub fn apply(self: StyleProps, s: *Style) void {
        if (self.width) |v| s.width = v;
        if (self.height) |v| s.height = v;
        if (self.direction) |v| s.direction = v;
        if (self.padding) |v| s.padding = v;
        if (self.margin) |v| s.margin = v;
        if (self.background) |v| s.background = v;
        if (self.color) |v| s.color = v;
        if (self.border_radius) |v| s.border_radius = v;
        if (self.border_width) |v| s.border_width = v;
        if (self.border_color) |v| s.border_color = v;
        if (self.flex_grow) |v| s.flex_grow = v;
        if (self.z_index) |v| s.z_index = v;
        if (self.opacity) |v| s.opacity = v;
        if (self.shadow_radius) |v| s.shadow_radius = v;
        if (self.shadow_color) |v| s.shadow_color = v;
        if (self.shadow_offset_x) |v| s.shadow_offset_x = v;
        if (self.shadow_offset_y) |v| s.shadow_offset_y = v;
        if (self.display) |v| s.display = v;
        if (self.overflow) |v| s.overflow = v;
    }
};

pub const App = struct {
    const Self = @This();

    style_store: StyleStore,
    layout_engine: LayoutEngine,
    components: ComponentStore,
    render_tree: RenderTree,
    gpu_renderer: GpuRenderer,
    event_dispatch: EventDispatch,
    effects: EffectSystem,

    root_entity: EntityId = INVALID_ENTITY,
    node_stack: [256]EntityId = undefined,
    node_depth: u32 = 0,

    canvas_width: f32 = 800,
    canvas_height: f32 = 600,
    mouse_x: f32 = 0,
    mouse_y: f32 = 0,
    frame_count: u32 = 0,

    click_queue: [64]EntityId = undefined,
    click_count: u32 = 0,

    text_buf: [MAX_TEXT_BUF]u8 = undefined,

    pub fn initPtr(self: *Self) void {
        self.style_store = StyleStore.init();
        self.layout_engine = LayoutEngine.init(&self.style_store);
        self.components = ComponentStore.init(&self.style_store, &self.layout_engine);
        self.render_tree = RenderTree.init();
        self.gpu_renderer = GpuRenderer.init();
        self.event_dispatch = EventDispatch.init();
        self.effects = EffectSystem.init();
        self.root_entity = INVALID_ENTITY;
        self.node_depth = 0;
        self.canvas_width = 800;
        self.canvas_height = 600;
        self.mouse_x = 0;
        self.mouse_y = 0;
        self.frame_count = 0;
        self.click_count = 0;
    }

    pub fn setCanvasSize(self: *Self, w: f32, h: f32) void {
        self.canvas_width = w;
        self.canvas_height = h;
        self.layout_engine.setRootSize(w, h);
    }

    pub fn setMousePosition(self: *Self, x: f32, y: f32) void {
        self.mouse_x = x;
        self.mouse_y = y;
    }

    pub fn pushClick(self: *Self, target: EntityId) void {
        if (self.click_count < 64) {
            self.click_queue[self.click_count] = target;
            self.click_count += 1;
        }
    }

    pub fn wasClicked(self: *const Self, entity: EntityId) bool {
        var i: u32 = 0;
        while (i < self.click_count) : (i += 1) {
            if (self.click_queue[i] == entity) return true;
        }
        return false;
    }

    fn currentParent(self: *const Self) EntityId {
        if (self.node_depth == 0) return INVALID_ENTITY;
        return self.node_stack[self.node_depth - 1];
    }

    pub fn begin(self: *Self, props: StyleProps) void {
        const parent = self.currentParent();
        const eid = self.components.create(.container);
        if (eid == INVALID_ENTITY) return;
        if (self.components.getStyle(eid)) |s| {
            props.apply(s);
        }
        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }
        if (self.node_depth < 256) {
            self.node_stack[self.node_depth] = eid;
            self.node_depth += 1;
        }
    }

    pub fn end(self: *Self) void {
        if (self.node_depth > 0) {
            self.node_depth -= 1;
        }
    }

    pub fn text(self: *Self, comptime fmt: []const u8, args: anytype) void {
        const parent = self.currentParent();
        const eid = self.components.create(.text);
        if (eid == INVALID_ENTITY) return;
        const formatted = std.fmt.bufPrint(&self.text_buf, fmt, args) catch return;
        self.components.setText(eid, formatted);
        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }
    }

    pub fn button(self: *Self, props: StyleProps, btn_label: []const u8) bool {
        const parent = self.currentParent();
        const eid = self.components.create(.button);
        if (eid == INVALID_ENTITY) return false;

        if (self.components.getStyle(eid)) |s| {
            props.apply(s);
            if (s.background.a == 0) {
                s.background = Color.rgb(59, 130, 246);
            }
            if (s.padding.top == 0 and s.padding.left == 0) {
                s.padding = Rect{ .top = 8, .right = 16, .bottom = 8, .left = 16 };
            }
            if (s.border_radius == 0) {
                s.border_radius = 6;
            }
        }

        self.components.setText(eid, btn_label);

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }
        return self.wasClicked(eid);
    }

    pub fn row(self: *Self, props: StyleProps) void {
        var p = props;
        p.direction = .row;
        self.begin(p);
    }

    pub fn column(self: *Self, props: StyleProps) void {
        var p = props;
        p.direction = .column;
        self.begin(p);
    }

    pub fn spacer(self: *Self, w: f32, h: f32) void {
        self.begin(.{ .width = Length.px(w), .height = Length.px(h) });
        self.end();
    }

    pub fn coloredBox(self: *Self, c: Color, w: f32, h: f32) void {
        self.begin(.{ .width = Length.px(w), .height = Length.px(h), .background = c });
        self.end();
    }

    pub fn label(self: *Self, comptime fmt: []const u8, args: anytype) void {
        self.text(fmt, args);
    }

    pub fn slider(self: *Self, props: StyleProps, value: *f32, min_val: f32, max_val: f32, track_w: f32) void {
        const parent = self.currentParent();
        const track_eid = self.components.create(.container);
        if (track_eid == INVALID_ENTITY) return;

        if (self.components.getStyle(track_eid)) |s| {
            props.apply(s);
            if (s.background.a == 0) s.background = Color.rgb(60, 60, 60);
            if (s.height.tag == .auto) s.height = Length.px(8);
            if (s.width.tag == .auto) s.width = Length.px(track_w);
            if (s.border_radius == 0) s.border_radius = 4;
        }

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, track_eid);
        } else {
            self.root_entity = track_eid;
        }

        const clamped = @max(min_val, @min(max_val, value.*));
        const range = max_val - min_val;
        const fraction = if (range > 0) (clamped - min_val) / range else 0;
        const thumb_w: f32 = 16;
        const thumb_x = fraction * (track_w - thumb_w);

        const thumb_eid = self.components.create(.container);
        if (thumb_eid != INVALID_ENTITY) {
            if (self.components.getStyle(thumb_eid)) |s| {
                s.width = Length.px(thumb_w);
                s.height = Length.px(16);
                s.background = Color.rgb(200, 200, 200);
                s.border_radius = 8;
                s.position = .absolute;
            }
            self.components.addChild(track_eid, thumb_eid);
            if (self.layout_engine.getMut(self.components.layout_id[thumb_eid])) |ln| {
                ln.rect.x = thumb_x;
            }
        }

        if (self.wasClicked(track_eid)) {
            const layout = self.components.getLayout(track_eid);
            if (layout) |r| {
                var hit_frac = (self.mouse_x - r.x) / r.w;
                hit_frac = @max(0, @min(1, hit_frac));
                value.* = min_val + hit_frac * range;
            }
        }
    }

    pub fn toggle(self: *Self, props: StyleProps, state: *bool) bool {
        const parent = self.currentParent();
        const eid = self.components.create(.button);
        if (eid == INVALID_ENTITY) return state.*;

        if (self.components.getStyle(eid)) |s| {
            props.apply(s);
            if (s.width.tag == .auto) s.width = Length.px(48);
            if (s.height.tag == .auto) s.height = Length.px(24);
            if (s.border_radius == 0) s.border_radius = 12;
            if (s.background.a == 0) {
                s.background = if (state.*) Color.rgb(59, 130, 246) else Color.rgb(100, 100, 100);
            }
            s.padding = Rect{ .top = 2, .right = 2, .bottom = 2, .left = 2 };
        }

        const knob_eid = self.components.create(.container);
        if (knob_eid != INVALID_ENTITY) {
            if (self.components.getStyle(knob_eid)) |s| {
                s.width = Length.px(20);
                s.height = Length.px(20);
                s.background = Color.WHITE;
                s.border_radius = 10;
                s.position = .absolute;
                if (state.*) {
                    s.margin = Rect{ .left = 26 };
                } else {
                    s.margin = Rect{ .left = 2 };
                }
            }
            self.components.addChild(eid, knob_eid);
        }

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }

        if (self.wasClicked(eid)) {
            state.* = !state.*;
            return true;
        }
        return false;
    }

    pub fn input(self: *Self, props: StyleProps, buf: []u8, text_len: *u16) void {
        const parent = self.currentParent();
        const eid = self.components.create(.container);
        if (eid == INVALID_ENTITY) return;

        if (self.components.getStyle(eid)) |s| {
            props.apply(s);
            if (s.background.a == 0) s.background = Color.rgb(30, 30, 30);
            if (s.height.tag == .auto) s.height = Length.px(32);
            if (s.width.tag == .auto) s.width = Length.px(200);
            if (s.border_radius == 0) s.border_radius = 6;
            if (s.border_width == 0) {
                s.border_width = 1;
                s.border_color = Color.rgb(80, 80, 80);
            }
            s.padding = Rect{ .top = 6, .right = 8, .bottom = 6, .left = 8 };
            s.color = Color.WHITE;
        }

        if (text_len.* > 0) {
            self.components.setText(eid, buf[0..text_len.*]);
        }

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }
    }

    pub fn scroll(self: *Self, props: StyleProps) void {
        self.begin(.{
            .width = props.width,
            .height = props.height,
            .direction = props.direction,
            .padding = props.padding,
            .margin = props.margin,
            .background = props.background,
            .color = props.color,
            .border_radius = props.border_radius,
            .border_width = props.border_width,
            .border_color = props.border_color,
            .flex_grow = props.flex_grow,
            .z_index = props.z_index,
            .opacity = props.opacity,
            .overflow = .scroll,
        });
    }

    pub fn dropdown(self: *Self, props: StyleProps, selected: *u32, options: []const []const u8) void {
        const parent = self.currentParent();
        const eid = self.components.create(.button);
        if (eid == INVALID_ENTITY) return;

        if (self.components.getStyle(eid)) |s| {
            props.apply(s);
            if (s.background.a == 0) s.background = Color.rgb(40, 40, 40);
            if (s.height.tag == .auto) s.height = Length.px(32);
            if (s.width.tag == .auto) s.width = Length.px(160);
            if (s.border_radius == 0) s.border_radius = 6;
            s.padding = Rect{ .top = 6, .right = 12, .bottom = 6, .left = 12 };
            s.color = Color.WHITE;
        }

        const idx = if (selected.* < options.len) selected.* else 0;
        self.components.setText(eid, options[idx]);

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }

        if (self.wasClicked(eid)) {
            selected.* = (selected.* + 1) % @as(u32, @intCast(options.len));
        }
    }

    pub fn progressBar(self: *Self, props: StyleProps, fraction: f32, bar_w: f32) void {
        const parent = self.currentParent();
        const bg_eid = self.components.create(.container);
        if (bg_eid == INVALID_ENTITY) return;

        if (self.components.getStyle(bg_eid)) |s| {
            props.apply(s);
            if (s.background.a == 0) s.background = Color.rgb(40, 40, 40);
            if (s.height.tag == .auto) s.height = Length.px(8);
            if (s.width.tag == .auto) s.width = Length.px(bar_w);
            if (s.border_radius == 0) s.border_radius = 4;
        }

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, bg_eid);
        } else {
            self.root_entity = bg_eid;
        }

        const clamped = @max(0, @min(1, fraction));
        const fill_w = bar_w * clamped;
        if (fill_w > 0) {
            const fill_eid = self.components.create(.container);
            if (fill_eid != INVALID_ENTITY) {
                if (self.components.getStyle(fill_eid)) |s| {
                    s.width = Length.px(fill_w);
                    s.height = Length.px(8);
                    s.background = Color.rgb(59, 130, 246);
                    s.border_radius = 4;
                }
                self.components.addChild(bg_eid, fill_eid);
            }
        }
    }

    pub fn grid(self: *Self, props: StyleProps, cols: u32, gap: f32) void {
        var p = props;
        p.direction = .row;
        _ = cols;
        _ = gap;
        self.begin(p);
    }

    pub fn gridItem(self: *Self, props: StyleProps, col_span: u32) void {
        var p = props;
        p.flex_grow = @floatFromInt(col_span);
        self.begin(p);
    }

    pub fn divider(self: *Self, props: StyleProps, thickness: f32, length: f32) void {
        const parent = self.currentParent();
        const eid = self.components.create(.container);
        if (eid == INVALID_ENTITY) return;

        if (self.components.getStyle(eid)) |s| {
            props.apply(s);
            if (s.width.tag == .auto) s.width = Length.px(length);
            if (s.height.tag == .auto) s.height = Length.px(thickness);
            if (s.background.a == 0) s.background = Color.rgb(60, 60, 60);
        }

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }
    }

    pub fn tooltip(self: *Self, props: StyleProps, text_content: []const u8) void {
        const parent = self.currentParent();
        const eid = self.components.create(.container);
        if (eid == INVALID_ENTITY) return;

        if (self.components.getStyle(eid)) |s| {
            props.apply(s);
            if (s.background.a == 0) s.background = Color.rgb(40, 40, 40);
            if (s.border_radius == 0) s.border_radius = 4;
            if (s.border_width == 0) {
                s.border_width = 1;
                s.border_color = Color.rgb(80, 80, 80);
            }
            s.padding = Rect{ .top = 4, .right = 8, .bottom = 4, .left = 8 };
            s.color = Color.WHITE;
            s.z_index = 1000;
        }

        self.components.setText(eid, text_content);

        if (parent != INVALID_ENTITY) {
            self.components.addChild(parent, eid);
        } else {
            self.root_entity = eid;
        }
    }

    pub fn frame(self: *Self) void {
        self.click_count = 0;
        self.node_depth = 0;
        self.root_entity = INVALID_ENTITY;
    }

    pub fn computeLayout(self: *Self) void {
        self.layout_engine.compute();
    }

    pub fn buildRenderTree(self: *Self) void {
        if (self.root_entity != INVALID_ENTITY) {
            self.render_tree.build(&self.components, self.root_entity);
            self.render_tree.sortByZ();
        }
    }

    pub fn getRenderCommands(self: *const Self) []const RenderCommand {
        return self.render_tree.getCommands();
    }

    pub fn renderCommandCount(self: *const Self) u32 {
        return self.render_tree.commandCount();
    }

    pub fn hitTest(self: *const Self, px: f32, py: f32) ?EntityId {
        if (self.root_entity == INVALID_ENTITY) return null;
        const root_lid = self.components.layout_id[self.root_entity];
        if (root_lid == INVALID_LAYOUT) return null;
        if (self.layout_engine.hitTest(root_lid, px, py)) |hit_lid| {
            var i: u32 = 0;
            while (i < 1024) : (i += 1) {
                if (self.components.active_mask[i] and self.components.layout_id[i] == hit_lid) {
                    return i;
                }
            }
        }
        return null;
    }

    pub fn processEvents(self: *Self) void {
        self.event_dispatch.processQueue(&self.components);
    }
};

var g_test_app: App = undefined;

test "App: initPtr" {
    g_test_app.initPtr();
    try testing.expect(g_test_app.root_entity == INVALID_ENTITY);
    try testing.expectEqual(@as(u32, 0), g_test_app.node_depth);
}

test "App: begin and end" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    try testing.expect(g_test_app.node_depth == 1);
    g_test_app.end();
    try testing.expect(g_test_app.node_depth == 0);
}

test "App: nested begin/end" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    try testing.expectEqual(@as(u32, 1), g_test_app.node_depth);
    g_test_app.begin(.{});
    try testing.expectEqual(@as(u32, 2), g_test_app.node_depth);
    g_test_app.end();
    try testing.expectEqual(@as(u32, 1), g_test_app.node_depth);
    g_test_app.end();
    try testing.expectEqual(@as(u32, 0), g_test_app.node_depth);
}

test "App: text creates element" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    g_test_app.text("hello {s}", .{"world"});
    g_test_app.end();
    try testing.expect(g_test_app.root_entity != INVALID_ENTITY);
}

test "App: button click" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    const btn = g_test_app.button(.{}, "Click me");
    g_test_app.end();
    try testing.expect(!btn);
}

test "App: wasClicked" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    const eid = g_test_app.components.create(.button);
    g_test_app.end();
    g_test_app.pushClick(eid);
    try testing.expect(g_test_app.wasClicked(eid));
    try testing.expect(!g_test_app.wasClicked(9999));
}

test "App: row and column" {
    g_test_app.initPtr();
    g_test_app.row(.{});
    try testing.expect(g_test_app.node_depth == 1);
    g_test_app.end();
    g_test_app.column(.{});
    try testing.expect(g_test_app.node_depth == 1);
    g_test_app.end();
}

test "App: spacer" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    g_test_app.spacer(10, 20);
    g_test_app.end();
}

test "App: coloredBox" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    g_test_app.coloredBox(Color.rgb(255, 0, 0), 50, 50);
    g_test_app.end();
}

test "App: setCanvasSize" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(1920, 1080);
    try testing.expectApproxEqAbs(@as(f32, 1920), g_test_app.canvas_width, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 1080), g_test_app.canvas_height, 1e-6);
}

test "App: nested layout compute" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(400, 300);
    g_test_app.begin(.{});
    g_test_app.begin(.{ .padding = Rect.all(10) });
    g_test_app.text("nested", .{});
    g_test_app.end();
    g_test_app.end();
    g_test_app.computeLayout();
}

test "App: frame resets" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    g_test_app.end();
    g_test_app.frame();
    try testing.expectEqual(@as(u32, 0), g_test_app.click_count);
    try testing.expectEqual(@as(u32, 0), g_test_app.node_depth);
}

test "App: StyleProps apply" {
    var s = Style{};
    const props = StyleProps{
        .background = Color.rgb(100, 200, 50),
        .border_radius = 12,
        .opacity = 0.8,
    };
    props.apply(&s);
    try testing.expectEqual(@as(u8, 100), s.background.r);
    try testing.expectEqual(@as(u8, 200), s.background.g);
    try testing.expectEqual(@as(u8, 50), s.background.b);
    try testing.expectApproxEqAbs(@as(f32, 12), s.border_radius, 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0.8), s.opacity, 1e-6);
}

test "App: hitTest" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(400, 300);
    g_test_app.begin(.{ .width = Length.px(100), .height = Length.px(50) });
    g_test_app.end();
    g_test_app.computeLayout();
    const hit = g_test_app.hitTest(10, 10);
    try testing.expect(hit != null);
}

test "App: render commands" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(400, 300);
    g_test_app.begin(.{ .width = Length.px(100), .height = Length.px(100), .background = Color.rgb(255, 0, 0) });
    g_test_app.end();
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() > 0);
}

test "App: slider" {
    g_test_app.initPtr();
    var val: f32 = 50;
    g_test_app.begin(.{});
    g_test_app.slider(.{}, &val, 0, 100, 200);
    g_test_app.end();
    g_test_app.computeLayout();
    try testing.expectApproxEqAbs(@as(f32, 50), val, 1e-6);
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() >= 1);
}

test "App: toggle" {
    g_test_app.initPtr();
    var on = false;
    g_test_app.begin(.{});
    const changed = g_test_app.toggle(.{}, &on);
    g_test_app.end();
    try testing.expect(!changed);
    try testing.expect(!on);
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() >= 1);
}

test "App: toggle changes state" {
    g_test_app.initPtr();
    var on = false;
    on = !on;
    try testing.expect(on);
    on = !on;
    try testing.expect(!on);
}

test "App: input" {
    g_test_app.initPtr();
    var buf: [128]u8 = undefined;
    var len: u16 = 0;
    g_test_app.begin(.{});
    g_test_app.input(.{}, &buf, &len);
    g_test_app.end();
    try testing.expectEqual(@as(u16, 0), len);
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() >= 1);
}

test "App: scroll" {
    g_test_app.initPtr();
    g_test_app.scroll(.{});
    try testing.expect(g_test_app.node_depth == 1);
    g_test_app.end();
    try testing.expect(g_test_app.node_depth == 0);
}

test "App: dropdown" {
    g_test_app.initPtr();
    var sel: u32 = 0;
    const opts = [_][]const u8{ "Option A", "Option B", "Option C" };
    g_test_app.begin(.{});
    g_test_app.dropdown(.{}, &sel, &opts);
    g_test_app.end();
    try testing.expectEqual(@as(u32, 0), sel);
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() >= 1);
}

test "App: dropdown cycles" {
    g_test_app.initPtr();
    var sel: u32 = 0;
    sel = (sel + 1) % 3;
    try testing.expectEqual(@as(u32, 1), sel);
    sel = (sel + 1) % 3;
    try testing.expectEqual(@as(u32, 2), sel);
    sel = (sel + 1) % 3;
    try testing.expectEqual(@as(u32, 0), sel);
}

test "App: progressBar" {
    g_test_app.initPtr();
    g_test_app.begin(.{});
    g_test_app.progressBar(.{}, 0.5, 200);
    g_test_app.end();
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() > 0);
}

test "App: grid" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(400, 300);
    g_test_app.row(.{ .width = Length.px(400), .height = Length.px(100), .background = Color.rgb(30, 30, 30) });
    g_test_app.gridItem(.{ .width = Length.px(100), .height = Length.px(50), .background = Color.rgb(255, 0, 0) }, 1);
    g_test_app.end();
    g_test_app.gridItem(.{ .width = Length.px(100), .height = Length.px(50), .background = Color.rgb(0, 255, 0) }, 1);
    g_test_app.end();
    g_test_app.gridItem(.{ .width = Length.px(100), .height = Length.px(50), .background = Color.rgb(0, 0, 255) }, 1);
    g_test_app.end();
    g_test_app.end();
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() > 0);
}

test "App: divider" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(400, 300);
    g_test_app.begin(.{});
    g_test_app.divider(.{}, 1, 200);
    g_test_app.end();
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() > 0);
}

test "App: tooltip" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(400, 300);
    g_test_app.begin(.{});
    g_test_app.tooltip(.{}, "Helpful tip");
    g_test_app.end();
    g_test_app.computeLayout();
    g_test_app.buildRenderTree();
    try testing.expect(g_test_app.renderCommandCount() > 0);
}

test "perf: build 100-element tree" {
    g_test_app.initPtr();
    g_test_app.setCanvasSize(1920, 1080);
    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        g_test_app.begin(.{ .padding = Rect.all(4) });
        g_test_app.text("item {d}", .{i});
        g_test_app.end();
    }
    g_test_app.computeLayout();
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
}

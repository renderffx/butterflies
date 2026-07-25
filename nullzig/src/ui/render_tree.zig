const std = @import("std");
const testing = std.testing;
const component_mod = @import("component.zig");
const style_mod = @import("style.zig");
const layout_mod = @import("layout.zig");

const CACHE_LINE: usize = 64;

pub const RenderCommandType = enum(u8) {
    draw_quad,
    draw_text,
    draw_shadow,
    set_clip,
    restore_clip,
    set_scissor,
};

pub const RenderCommand = extern struct {
    cmd_type: RenderCommandType,
    x: f32 = 0,
    y: f32 = 0,
    w: f32 = 0,
    h: f32 = 0,
    r: f32 = 0,
    g: f32 = 0,
    b: f32 = 0,
    a: f32 = 1,
    corner_radius: f32 = 0,
    shadow_radius: f32 = 0,
    shadow_offset_x: f32 = 0,
    shadow_offset_y: f32 = 0,
    z_index: i32 = 0,
    text_ptr: ?[*]const u8 = null,
    text_len: u32 = 0,
    font_size: f32 = 14,
    entity: u32 = 0,
};

pub const MAX_RENDER_CMDS: usize = 16384;

pub const RenderTree = struct {
    const Self = @This();

    commands: [MAX_RENDER_CMDS]RenderCommand align(CACHE_LINE) = undefined,
    cmd_count: u32 = 0,
    clip_stack: [64]RenderCommand = undefined,
    clip_depth: u32 = 0,

    pub fn init() Self {
        return .{};
    }

    pub fn reset(self: *Self) void {
        self.cmd_count = 0;
        self.clip_depth = 0;
    }

    pub fn pushCommand(self: *Self, cmd: RenderCommand) void {
        if (self.cmd_count >= MAX_RENDER_CMDS) return;
        self.commands[self.cmd_count] = cmd;
        self.cmd_count += 1;
    }

    pub fn build(self: *Self, components: *const component_mod.ComponentStore, root_id: component_mod.EntityId) void {
        self.reset();
        self.buildNode(components, root_id, 0, 0);
    }

    pub fn buildIncremental(self: *Self, components: *const component_mod.ComponentStore, root_id: component_mod.EntityId) void {
        self.build(components, root_id);
    }

    fn spliceEntity(self: *Self, entity: component_mod.EntityId, components: *const component_mod.ComponentStore, clip_x: f32, clip_y: f32) void {
        var start: i32 = -1;
        var end: i32 = -1;
        var i: u32 = 0;
        while (i < self.cmd_count) : (i += 1) {
            if (self.commands[i].entity == entity) {
                if (start == -1) start = @intCast(i);
                end = @intCast(i + 1);
            }
        }
        if (start == -1) return;
        const old_start: u32 = @intCast(start);
        const old_end: u32 = @intCast(end);
        const old_len = old_end - old_start;

        var new_cmds: [64]RenderCommand = undefined;
        var new_count: u32 = 0;
        const old_cmd_count = self.cmd_count;
        self.cmd_count = old_start;
        self.buildNode(components, entity, clip_x, clip_y);
        new_count = self.cmd_count - old_start;
        self.cmd_count = old_cmd_count;

        var j: u32 = 0;
        while (j < new_count and j < 64) : (j += 1) {
            new_cmds[j] = self.commands[old_start + j];
        }

        if (new_count != old_len) {
            const shift: i32 = @as(i32, @intCast(new_count)) - @as(i32, @intCast(old_len));
            if (shift > 0) {
                var k: u32 = old_end;
                while (k < self.cmd_count) : (k += 1) {
                    const new_idx = k + @as(u32, @intCast(shift));
                    if (new_idx < MAX_RENDER_CMDS) {
                        self.commands[new_idx] = self.commands[k];
                    }
                }
            } else if (shift < 0) {
                const abs_shift: u32 = @intCast(-shift);
                var k = old_end;
                while (k < self.cmd_count) : (k += 1) {
                    self.commands[k - abs_shift] = self.commands[k];
                }
            }
            self.cmd_count = @intCast(@as(i32, @intCast(self.cmd_count)) + shift);
        }

        j = 0;
        while (j < new_count and j < 64) : (j += 1) {
            self.commands[old_start + j] = new_cmds[j];
        }
    }

    fn buildNode(self: *Self, components: *const component_mod.ComponentStore, entity_id: component_mod.EntityId, clip_x: f32, clip_y: f32) void {
        if (!components.alive(entity_id)) return;
        const elem = components.getElement(entity_id) orelse return;
        if (!elem.visible) return;

        const layout_rect = components.getLayout(entity_id) orelse return;
        const s = components.getStyleConst(entity_id) orelse return;

        var abs_x = layout_rect.x;
        var abs_y = layout_rect.y;
        var w = layout_rect.w;
        var h = layout_rect.h;

        if (clip_x > 0 or clip_y > 0) {
            if (abs_x < clip_x) {
                const dx = clip_x - abs_x;
                abs_x = clip_x;
                w -= dx;
            }
            if (abs_y < clip_y) {
                const dy = clip_y - abs_y;
                abs_y = clip_y;
                h -= dy;
            }
        }
        if (w <= 0 or h <= 0) return;

        if (s.shadow_radius > 0) {
            self.pushCommand(.{
                .cmd_type = .draw_shadow,
                .x = abs_x + s.shadow_offset_x,
                .y = abs_y + s.shadow_offset_y,
                .w = w,
                .h = h,
                .r = @as(f32, @floatFromInt(s.shadow_color.r)) / 255.0,
                .g = @as(f32, @floatFromInt(s.shadow_color.g)) / 255.0,
                .b = @as(f32, @floatFromInt(s.shadow_color.b)) / 255.0,
                .a = @as(f32, @floatFromInt(s.shadow_color.a)) / 255.0 * s.opacity,
                .corner_radius = s.border_radius,
                .shadow_radius = s.shadow_radius,
                .z_index = s.z_index,
                .entity = entity_id,
            });
        }

        const bg = s.background;
        if (bg.a > 0) {
            self.pushCommand(.{
                .cmd_type = .draw_quad,
                .x = abs_x,
                .y = abs_y,
                .w = w,
                .h = h,
                .r = @as(f32, @floatFromInt(bg.r)) / 255.0,
                .g = @as(f32, @floatFromInt(bg.g)) / 255.0,
                .b = @as(f32, @floatFromInt(bg.b)) / 255.0,
                .a = @as(f32, @floatFromInt(bg.a)) / 255.0 * s.opacity,
                .corner_radius = s.border_radius,
                .z_index = s.z_index,
                .entity = entity_id,
            });
        }

        if (s.border_width > 0) {
            self.pushCommand(.{
                .cmd_type = .draw_quad,
                .x = abs_x,
                .y = abs_y,
                .w = w,
                .h = h,
                .r = @as(f32, @floatFromInt(s.border_color.r)) / 255.0,
                .g = @as(f32, @floatFromInt(s.border_color.g)) / 255.0,
                .b = @as(f32, @floatFromInt(s.border_color.b)) / 255.0,
                .a = @as(f32, @floatFromInt(s.border_color.a)) / 255.0 * s.opacity,
                .corner_radius = s.border_radius,
                .z_index = s.z_index - 1,
                .entity = entity_id,
            });
        }

        if (elem.element_type == .text and elem.text_len > 0) {
            const tc = s.color;
            self.pushCommand(.{
                .cmd_type = .draw_text,
                .x = abs_x + s.padding.left,
                .y = abs_y + s.padding.top,
                .w = w - s.padding.horizontal(),
                .h = h - s.padding.vertical(),
                .r = @as(f32, @floatFromInt(tc.r)) / 255.0,
                .g = @as(f32, @floatFromInt(tc.g)) / 255.0,
                .b = @as(f32, @floatFromInt(tc.b)) / 255.0,
                .a = @as(f32, @floatFromInt(tc.a)) / 255.0 * s.opacity,
                .z_index = s.z_index + 1,
                .text_ptr = @as([*]const u8, @ptrCast(&elem.text_buf)),
                .text_len = elem.text_len,
                .font_size = 14,
                .entity = entity_id,
            });
        }

        var ci: u8 = 0;
        while (ci < components.child_count[entity_id]) : (ci += 1) {
            const child = components.children[entity_id][ci];
            if (child != component_mod.INVALID_ENTITY) {
                self.buildNode(components, child, abs_x, abs_y);
            }
        }
    }

    pub fn sortByZ(self: *Self) void {
        insertionSort(self.commands[0..self.cmd_count]);
    }

    fn insertionSort(arr: []RenderCommand) void {
        var i: u32 = 1;
        while (i < arr.len) : (i += 1) {
            const key = arr[i];
            var j = i;
            while (j > 0 and arr[j - 1].z_index > key.z_index) {
                arr[j] = arr[j - 1];
                j -= 1;
            }
            arr[j] = key;
        }
    }

    pub fn getCommands(self: *const Self) []const RenderCommand {
        return self.commands[0..self.cmd_count];
    }

    pub fn commandCount(self: *const Self) u32 {
        return self.cmd_count;
    }
};

test "RenderTree: init" {
    const rt = RenderTree.init();
    try testing.expectEqual(@as(u32, 0), rt.cmd_count);
}

test "RenderTree: build empty" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(400, 300);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var rt = RenderTree.init();

    const root = cs.create(.container);
    cs.getStyle(root).?.background = style_mod.Color.rgb(255, 0, 0);
    le.compute();
    rt.build(&cs, root);
    try testing.expect(rt.cmd_count >= 1);
}

test "RenderTree: build with child" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(400, 300);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.getStyle(root).?.background = style_mod.Color.rgb(255, 0, 0);

    const child = cs.create(.text);
    cs.setText(child, "hello");
    cs.getStyle(child).?.background = style_mod.Color.rgb(0, 255, 0);
    cs.getStyle(child).?.width = style_mod.Length.px(100);
    cs.getStyle(child).?.height = style_mod.Length.px(20);

    cs.addChild(root, child);
    le.compute();

    var rt = RenderTree.init();
    rt.build(&cs, root);
    try testing.expect(rt.cmd_count >= 2);
}

test "RenderTree: hidden elements skipped" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(400, 300);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.getStyle(root).?.background = style_mod.Color.rgb(255, 0, 0);
    const child = cs.create(.container);
    cs.getElementMut(child).?.visible = false;
    cs.addChild(root, child);
    le.compute();

    var rt = RenderTree.init();
    rt.build(&cs, root);
    try testing.expect(rt.cmd_count >= 1);
    var has_child_cmd = false;
    var i: u32 = 0;
    while (i < rt.cmd_count) : (i += 1) {
        if (rt.commands[i].entity == child) has_child_cmd = true;
    }
    try testing.expect(!has_child_cmd);
}

test "RenderTree: sortByZ" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.getStyle(root).?.z_index = 10;
    cs.getStyle(root).?.background = style_mod.Color.rgb(255, 0, 0);

    const child = cs.create(.text);
    cs.getStyle(child).?.z_index = 5;
    cs.addChild(root, child);
    le.compute();

    var rt = RenderTree.init();
    rt.build(&cs, root);
    rt.sortByZ();

    if (rt.cmd_count >= 2) {
        try testing.expect(rt.commands[0].z_index <= rt.commands[1].z_index);
    }
}

test "RenderTree: text commands have correct data" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(400, 300);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.getStyle(root).?.background = style_mod.Color.rgb(20, 20, 20);
    const text = cs.create(.text);
    cs.setText(text, "test");
    cs.getStyle(text).?.width = style_mod.Length.px(100);
    cs.getStyle(text).?.height = style_mod.Length.px(20);
    cs.addChild(root, text);
    le.compute();

    var rt = RenderTree.init();
    rt.build(&cs, root);

    var found_text = false;
    var i: u32 = 0;
    while (i < rt.cmd_count) : (i += 1) {
        if (rt.commands[i].cmd_type == .draw_text) {
            found_text = true;
            try testing.expect(rt.commands[i].text_len > 0);
        }
    }
    try testing.expect(found_text);
}

test "RenderTree: incremental build" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(400, 300);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.getStyle(root).?.background = style_mod.Color.rgb(20, 20, 20);
    const child = cs.create(.text);
    cs.setText(child, "hello");
    cs.getStyle(child).?.background = style_mod.Color.rgb(0, 255, 0);
    cs.getStyle(child).?.width = style_mod.Length.px(100);
    cs.getStyle(child).?.height = style_mod.Length.px(20);
    cs.addChild(root, child);
    le.compute();

    var rt = RenderTree.init();
    rt.build(&cs, root);
    const count_before = rt.cmd_count;

    cs.setText(child, "world");
    rt.buildIncremental(&cs, root);
    try testing.expect(rt.cmd_count >= count_before);
    try testing.expect(rt.cmd_count >= 2);
}

test "RenderTree: entity field set" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(400, 300);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.getStyle(root).?.background = style_mod.Color.rgb(255, 0, 0);
    const child = cs.create(.text);
    cs.setText(child, "hi");
    cs.getStyle(child).?.background = style_mod.Color.rgb(0, 255, 0);
    cs.getStyle(child).?.width = style_mod.Length.px(50);
    cs.getStyle(child).?.height = style_mod.Length.px(20);
    cs.addChild(root, child);
    le.compute();

    var rt = RenderTree.init();
    rt.build(&cs, root);

    var found_root = false;
    var found_child = false;
    var i: u32 = 0;
    while (i < rt.cmd_count) : (i += 1) {
        if (rt.commands[i].entity == root) found_root = true;
        if (rt.commands[i].entity == child) found_child = true;
    }
    try testing.expect(found_root);
    try testing.expect(found_child);
}

test "perf: build render tree 1K nodes" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(1920, 1080);
    var cs = component_mod.ComponentStore.init(&ss, &le);

    const root = cs.create(.container);
    cs.getStyle(root).?.background = style_mod.Color.rgb(20, 20, 20);
    cs.getStyle(root).?.width = style_mod.Length.px(1920);
    cs.getStyle(root).?.height = style_mod.Length.px(1080);

    var node_count: u32 = 1;
    var i: u32 = 0;
    while (i < 32 and node_count < 1000) : (i += 1) {
        const row = cs.create(.container);
        cs.getStyle(row).?.background = style_mod.Color.rgb(30, 30, 30);
        cs.getStyle(row).?.width = style_mod.Length.px(1920);
        cs.getStyle(row).?.height = style_mod.Length.px(30);
        cs.addChild(root, row);
        node_count += 1;

        var j: u8 = 0;
        while (j < 8 and node_count < 1000) : (j += 1) {
            const box = cs.create(.container);
            cs.getStyle(box).?.background = style_mod.Color.rgb(@intCast(node_count % 256), 128, 64);
            cs.getStyle(box).?.width = style_mod.Length.px(50);
            cs.getStyle(box).?.height = style_mod.Length.px(20);
            cs.addChild(row, box);
            node_count += 1;
        }
    }
    le.compute();

    var rt = RenderTree.init();
    var timer = try std.time.Timer.start();
    rt.build(&cs, root);
    const elapsed = timer.read();
    try testing.expect(elapsed < 200_000_000);
    try testing.expect(rt.cmd_count >= 100);
}

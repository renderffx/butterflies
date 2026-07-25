const fwk = @import("root.zig");
const Signal = fwk.signal.Signal;
const EffectSystem = fwk.effect.EffectSystem;
const GpuRenderer = fwk.gpu_render.GpuRenderer;
const JsBridge = fwk.js_bridge.JsBridge;
const EventType = fwk.js_bridge.EventType;
const StyleStore = fwk.style_mod.StyleStore;
const LayoutEngine = fwk.layout_mod.LayoutEngine;
const ComponentStore = fwk.component_mod.ComponentStore;
const ElementType = fwk.component_mod.ElementType;
const RenderTree = fwk.render_tree_mod.RenderTree;
const Batch = fwk.batch.Batch;
const Profiler = fwk.profiler.Profiler;

comptime {
    @setEvalBranchQuota(30000);
}

var g_style_store = StyleStore.init();
var g_layout_engine = LayoutEngine.init(&g_style_store);
var g_components = ComponentStore.init(&g_style_store, &g_layout_engine);
var g_render_tree = RenderTree.init();
var g_gpu_renderer = GpuRenderer.init();
var g_bridge = JsBridge.init();
var g_frame_count: u32 = 0;
var g_initialized: u32 = 0;
var g_canvas_width: f32 = 800;
var g_canvas_height: f32 = 600;
var g_mouse_x: f32 = 0;
var g_mouse_y: f32 = 0;
var g_mouse_down: bool = false;
var g_needs_render: bool = true;

var g_batch = Batch(u32).init();
var g_profiler = Profiler(256).init();

pub const MAX_SIGNALS: u32 = 1024;
const MAX_TEXT_LEN: u32 = 4096;
const MAX_ENTITIES: u32 = 1024;
const MAX_SIDEBAR_ITEMS: u32 = 4;
const MAX_CARDS: u32 = 64;
const INVALID: u32 = 0xFFFFFFFF;
const HIT_SEARCH_LIMIT: u32 = 1024;
const ANCESTOR_DEPTH_LIMIT: u32 = 32;
const STATUS_UPDATE_INTERVAL: u32 = 15;

var g_signal_values: [MAX_SIGNALS]f32 = [_]f32{0} ** MAX_SIGNALS;
var g_signal_versions: [MAX_SIGNALS]u32 = [_]u32{0} ** MAX_SIGNALS;
var g_signal_count: u32 = 0;
var g_total_effects_fired: u32 = 0;
var g_total_signal_updates: u32 = 0;
var g_fps_accumulator: f64 = 0;
var g_fps_frame_count: u32 = 0;
var g_measured_fps: f64 = 60.0;

var g_root_entity: u32 = 0;
var g_demo_entities: [MAX_CARDS]u32 = [_]u32{0} ** MAX_CARDS;
var g_demo_text_entity: u32 = 0;
var g_sidebar_entity: u32 = 0;
var g_content_area: u32 = 0;
var g_grid_entity: u32 = 0;
var g_status_text: u32 = 0;

var g_sidebar_items: [MAX_SIDEBAR_ITEMS]u32 = [_]u32{0} ** MAX_SIDEBAR_ITEMS;
var g_sidebar_labels: [MAX_SIDEBAR_ITEMS]u32 = [_]u32{0} ** MAX_SIDEBAR_ITEMS;

var g_hover_entity: u32 = INVALID;
var g_prev_hover_entity: u32 = INVALID;
var g_focus_entity: u32 = INVALID;
var g_selected_card: u32 = INVALID;
var g_active_tab: u32 = 0;

const TAB_NAMES = [_][]const u8{ "Dashboard", "Analytics", "Settings", "Profile" };
const CARD_BASE_COLORS: [MAX_CARDS][3]u8 = init: {
    var result: [MAX_CARDS][3]u8 = undefined;
    var i: u32 = 0;
    while (i < MAX_CARDS) : (i += 1) {
        const brightness: u8 = @intCast(40 + (i % 20) * 2);
        result[i] = .{ brightness, brightness + 10, brightness + 20 };
    }
    break :init result;
};

fn intToAscii(buf: []u8, val: u32) []const u8 {
    if (val == 0) {
        buf[0] = '0';
        return buf[0..1];
    }
    var tmp: [10]u8 = undefined;
    var v = val;
    var len: usize = 0;
    while (v > 0) : (len += 1) {
        tmp[len] = @intCast('0' + (v % 10));
        v /= 10;
    }
    var i: usize = 0;
    while (i < len) : (i += 1) {
        buf[i] = tmp[len - 1 - i];
    }
    return buf[0..len];
}

fn appendStr(buf: []u8, pos: *usize, s: []const u8) void {
    for (s) |ch| {
        if (pos.* < buf.len) {
            buf[pos.*] = ch;
            pos.* += 1;
        }
    }
}

fn clampU8(val: u32) u8 {
    return @intCast(@min(val, 255));
}

fn safeAddOffset(val: u32, offset: i32) ?u32 {
    const result: i64 = @as(i64, @intCast(val)) + @as(i64, @intCast(offset));
    if (result < 0 or result >= MAX_CARDS) return null;
    return @intCast(result);
}

fn entityByLayoutId(lid: u32) ?u32 {
    var i: u32 = 0;
    while (i < HIT_SEARCH_LIMIT) : (i += 1) {
        if (i >= MAX_ENTITIES) break;
        if (g_components.active_mask[i] and g_components.layout_id[i] == lid) {
            return i;
        }
    }
    return null;
}

fn isDescendantOf(child: u32, parent: u32) bool {
    var cur = child;
    var depth: u32 = 0;
    while (cur != fwk.component_mod.INVALID_ENTITY and depth < ANCESTOR_DEPTH_LIMIT) : (depth += 1) {
        if (cur == parent) return true;
        cur = g_components.parent[cur];
    }
    return false;
}

fn applyHoverStyle(entity: u32, active: bool) void {
    if (!g_components.alive(entity)) return;
    const s = g_components.getStyle(entity) orelse return;
    if (active) {
        s.border_width = 2;
        s.border_color = fwk.style_mod.Color.rgb(100, 180, 255);
    } else {
        s.border_width = 0;
    }
}

fn applySelectionStyle(entity: u32, active: bool) void {
    if (!g_components.alive(entity)) return;
    const s = g_components.getStyle(entity) orelse return;
    if (active) {
        s.border_width = 3;
        s.border_color = fwk.style_mod.Color.rgb(255, 200, 50);
        s.shadow_radius = 12;
        s.shadow_color = fwk.style_mod.Color.rgba(255, 200, 50, 100);
        s.shadow_offset_x = 0;
        s.shadow_offset_y = 0;
    } else {
        s.border_width = 0;
        s.shadow_radius = 0;
    }
}

fn handleSidebarClick(clicked_item_idx: u32) void {
    if (clicked_item_idx >= MAX_SIDEBAR_ITEMS) return;
    if (g_active_tab == clicked_item_idx) return;

    var i: u32 = 0;
    while (i < MAX_SIDEBAR_ITEMS) : (i += 1) {
        if (i == clicked_item_idx) {
            if (g_components.getStyle(g_sidebar_items[i])) |s| {
                s.background = fwk.style_mod.Color.rgb(50, 60, 85);
            }
            if (g_components.getStyle(g_sidebar_labels[i])) |s| {
                s.color = fwk.style_mod.Color.rgb(255, 255, 255);
            }
        } else {
            if (g_components.getStyle(g_sidebar_items[i])) |s| {
                s.background = fwk.style_mod.Color.rgb(30, 34, 46);
            }
            if (g_components.getStyle(g_sidebar_labels[i])) |s| {
                s.color = fwk.style_mod.Color.rgb(160, 170, 190);
            }
        }
    }

    g_active_tab = clicked_item_idx;

    if (g_components.getStyle(g_demo_text_entity)) |s| {
        s.color = fwk.style_mod.Color.rgb(255, 255, 255);
    }
    g_components.setText(g_demo_text_entity, TAB_NAMES[g_active_tab]);
}

fn handleCardClick(card_idx: u32) void {
    if (card_idx >= MAX_CARDS) return;

    if (g_selected_card != INVALID and g_selected_card != card_idx) {
        applySelectionStyle(g_demo_entities[g_selected_card], false);
    }

    if (g_selected_card == card_idx) {
        applySelectionStyle(g_demo_entities[card_idx], false);
        g_selected_card = INVALID;
    } else {
        g_selected_card = card_idx;
        applySelectionStyle(g_demo_entities[card_idx], true);
    }
}

fn selectCardByOffset(offset: i32) void {
    const new_idx = if (g_selected_card == INVALID) @as(?u32, 0) else safeAddOffset(g_selected_card, offset);
    if (new_idx) |idx| {
        handleCardClick(idx);
    }
}

fn isSidebarEntity(eid: u32) bool {
    var si: u32 = 0;
    while (si < MAX_SIDEBAR_ITEMS) : (si += 1) {
        if (eid == g_sidebar_items[si] or eid == g_sidebar_labels[si]) return true;
    }
    return false;
}

fn findCardIndex(eid: u32) ?u32 {
    var ci: u32 = 0;
    while (ci < MAX_CARDS) : (ci += 1) {
        if (eid == g_demo_entities[ci] or isDescendantOf(eid, g_demo_entities[ci])) {
            return ci;
        }
    }
    return null;
}

export fn nz_init() void {
    if (g_initialized != 0) return;
    g_initialized = 1;
    g_style_store = StyleStore.init();
    g_layout_engine = LayoutEngine.init(&g_style_store);
    g_components = ComponentStore.init(&g_style_store, &g_layout_engine);
    g_render_tree = RenderTree.init();
    g_gpu_renderer = GpuRenderer.init();
    g_bridge = JsBridge.init();
    g_frame_count = 0;
    g_signal_count = 0;
    g_total_effects_fired = 0;
    g_total_signal_updates = 0;
    g_measured_fps = 60.0;
    g_fps_accumulator = 0;
    g_fps_frame_count = 0;
    g_hover_entity = INVALID;
    g_prev_hover_entity = INVALID;
    g_focus_entity = INVALID;
    g_selected_card = INVALID;
    g_active_tab = 0;
    g_layout_engine.setRootSize(g_canvas_width, g_canvas_height);

    g_root_entity = g_components.create(.container);
    var root_style = g_components.getStyle(g_root_entity).?;
    root_style.direction = .column;
    root_style.width = fwk.style_mod.Length.fill();
    root_style.height = fwk.style_mod.Length.fill();

    g_sidebar_entity = g_components.create(.container);
    var sidebar_style = g_components.getStyle(g_sidebar_entity).?;
    sidebar_style.direction = .column;
    sidebar_style.width = fwk.style_mod.Length.px(200);
    sidebar_style.height = fwk.style_mod.Length.fill();
    sidebar_style.background = fwk.style_mod.Color.rgb(20, 22, 30);
    sidebar_style.padding = fwk.style_mod.Rect.all(8);

    var si: u32 = 0;
    while (si < MAX_SIDEBAR_ITEMS) : (si += 1) {
        const item = g_components.create(.container);
        var item_style = g_components.getStyle(item).?;
        item_style.height = fwk.style_mod.Length.px(36);
        item_style.padding = fwk.style_mod.Rect{ .left = 12, .right = 12, .top = 8, .bottom = 8 };
        item_style.border_radius = 6;
        item_style.background = fwk.style_mod.Color.rgb(30, 34, 46);
        item_style.margin = fwk.style_mod.Rect{ .bottom = 4, .top = 0, .left = 0, .right = 0 };
        g_components.addChild(g_sidebar_entity, item);
        g_sidebar_items[si] = item;

        const text_e = g_components.create(.text);
        var text_style = g_components.getStyle(text_e).?;
        text_style.color = fwk.style_mod.Color.rgb(160, 170, 190);
        g_components.setText(text_e, TAB_NAMES[si]);
        g_components.addChild(item, text_e);
        g_sidebar_labels[si] = text_e;
    }
    if (g_components.getStyle(g_sidebar_items[0])) |s| {
        s.background = fwk.style_mod.Color.rgb(50, 60, 85);
    }
    if (g_components.getStyle(g_sidebar_labels[0])) |s| {
        s.color = fwk.style_mod.Color.rgb(255, 255, 255);
    }
    g_components.addChild(g_root_entity, g_sidebar_entity);

    g_content_area = g_components.create(.container);
    var content_style = g_components.getStyle(g_content_area).?;
    content_style.direction = .column;
    content_style.flex_grow = 1;
    content_style.height = fwk.style_mod.Length.fill();
    content_style.padding = fwk.style_mod.Rect.all(16);
    g_components.addChild(g_root_entity, g_content_area);

    const header = g_components.create(.container);
    var header_style = g_components.getStyle(header).?;
    header_style.direction = .row;
    header_style.height = fwk.style_mod.Length.px(48);
    header_style.align_items = .center;
    header_style.margin = fwk.style_mod.Rect{ .bottom = 16, .top = 0, .left = 0, .right = 0 };
    g_components.addChild(g_content_area, header);

    g_demo_text_entity = g_components.create(.text);
    var title_style = g_components.getStyle(g_demo_text_entity).?;
    title_style.color = fwk.style_mod.Color.rgb(255, 255, 255);
    title_style.font_size = 16;
    g_components.setText(g_demo_text_entity, "Dashboard");
    g_components.addChild(header, g_demo_text_entity);

    const spacer = g_components.create(.container);
    var spacer_style = g_components.getStyle(spacer).?;
    spacer_style.flex_grow = 1;
    g_components.addChild(header, spacer);

    g_status_text = g_components.create(.text);
    var status_style = g_components.getStyle(g_status_text).?;
    status_style.color = fwk.style_mod.Color.rgb(120, 130, 150);
    status_style.font_size = 12;
    g_components.addChild(header, g_status_text);

    g_grid_entity = g_components.create(.container);
    var grid_style = g_components.getStyle(g_grid_entity).?;
    grid_style.direction = .row;
    grid_style.flex_grow = 1;
    grid_style.wrap = .wrap;
    grid_style.align_items = .flex_start;
    g_components.addChild(g_content_area, g_grid_entity);

    var di: u32 = 0;
    while (di < MAX_CARDS) : (di += 1) {
        const card = g_components.create(.container);
        var card_style = g_components.getStyle(card).?;
        card_style.width = fwk.style_mod.Length.px(140);
        card_style.height = fwk.style_mod.Length.px(90);
        card_style.border_radius = 10;
        card_style.margin = fwk.style_mod.Rect.all(5);
        card_style.padding = fwk.style_mod.Rect.all(8);
        card_style.direction = .column;
        card_style.align_items = .center;
        card_style.justify = .center;
        const bc = CARD_BASE_COLORS[di];
        card_style.background = fwk.style_mod.Color.rgb(bc[0], bc[1], bc[2]);
        g_components.addChild(g_grid_entity, card);
        g_demo_entities[di] = card;

        const card_label = g_components.create(.text);
        var cl_style = g_components.getStyle(card_label).?;
        cl_style.color = fwk.style_mod.Color.rgb(200, 210, 230);
        if (di < 10) {
            const d0: u8 = @intCast(di % 10);
            g_components.setText(card_label, &.{ 'C', '0' + d0 });
        } else {
            const d1: u8 = @intCast(di / 10);
            const d2: u8 = @intCast(di % 10);
            g_components.setText(card_label, &.{ 'C', '0' + d1, '0' + d2 });
        }
        g_components.addChild(card, card_label);
    }
}

export fn nz_tick(dt: f32) void {
    g_frame_count += 1;
    if (dt > 0 and dt < 10000) {
        g_fps_frame_count += 1;
        g_fps_accumulator += @floatCast(dt);
        if (g_fps_accumulator >= 1.0) {
            g_measured_fps = @as(f64, @floatFromInt(g_fps_frame_count)) / g_fps_accumulator;
            g_fps_frame_count = 0;
            g_fps_accumulator = 0;
        }
    }

    if (g_signal_count > 0) {
        const beat = @as(f32, @floatCast(@sin(@as(f64, @floatFromInt(g_frame_count)) * 0.05) * 0.5 + 0.5));
        if (g_signal_values[0] != beat) {
            g_signal_values[0] = beat;
            g_signal_versions[0] +%= 1;
            g_total_signal_updates += 1;
            g_needs_render = true;
        }
    }

    g_layout_engine.compute();

    if (g_mouse_x > 0 and g_mouse_y > 0) {
        if (g_layout_engine.hitTest(g_layout_engine.activeCount() -| 1, g_mouse_x, g_mouse_y)) |hit_lid| {
            if (entityByLayoutId(hit_lid)) |hit_eid| {
                g_hover_entity = hit_eid;
            } else {
                g_hover_entity = INVALID;
            }
        } else {
            g_hover_entity = INVALID;
        }
    } else {
        g_hover_entity = INVALID;
    }

    if (g_hover_entity != g_prev_hover_entity) {
        g_prev_hover_entity = g_hover_entity;
    }

    var di: u32 = 0;
    while (di < MAX_CARDS) : (di += 1) {
        const card_id = g_demo_entities[di];
        if (card_id == 0 or !g_components.alive(card_id)) continue;
        const s = g_components.getStyle(card_id) orelse continue;
        const phase = @as(f64, @floatFromInt(g_frame_count)) * 0.015 + @as(f64, @floatFromInt(di)) * 0.25;
        const hue_f = @sin(phase) * 0.5 + 0.5;
        const r_val: u8 = @intCast(@as(u32, @intFromFloat(hue_f * 200 + 55)) & 0xFF);
        const g_val: u8 = @intCast(@as(u32, @intFromFloat((1.0 - hue_f) * 150 + 50)) & 0xFF);
        const b_val: u8 = @intCast(@as(u32, @intFromFloat((hue_f * 0.5 + 0.25) * 200 + 55)) & 0xFF);
        s.background = fwk.style_mod.Color.rgb(r_val, g_val, b_val);
        g_needs_render = true;

        if (g_mouse_x > 0 and g_mouse_y > 0) {
            const layout = g_components.getLayout(card_id) orelse continue;
            const cx = layout.x + layout.w / 2;
            const cy = layout.y + layout.h / 2;
            const dx = g_mouse_x - cx;
            const dy = g_mouse_y - cy;
            const dist = @sqrt(dx * dx + dy * dy);
            if (dist < 300) {
                const proximity = 1.0 - (dist / 300);
                s.shadow_radius = proximity * 16;
                s.shadow_offset_x = -dx * 0.02;
                s.shadow_offset_y = -dy * 0.02;
                s.shadow_color = fwk.style_mod.Color.rgba(r_val, g_val, b_val, clampU8(@intFromFloat(proximity * 180)));
            } else if (g_selected_card != di) {
                s.shadow_radius = 0;
                s.shadow_offset_x = 0;
                s.shadow_offset_y = 0;
            }
        }

        if (g_hover_entity == card_id and g_selected_card != card_id) {
            s.border_width = 1;
            s.border_color = fwk.style_mod.Color.rgb(clampU8(@as(u32, r_val) + 40), clampU8(@as(u32, g_val) + 40), clampU8(@as(u32, b_val) + 40));
        } else if (g_selected_card != card_id) {
            s.border_width = 0;
        }
    }

    var si: u32 = 0;
    while (si < MAX_SIDEBAR_ITEMS) : (si += 1) {
        if (g_hover_entity == g_sidebar_items[si] or g_hover_entity == g_sidebar_labels[si]) {
            if (g_active_tab != si) {
                if (g_components.getStyle(g_sidebar_items[si])) |s| {
                    s.background = fwk.style_mod.Color.rgb(40, 46, 62);
                    g_needs_render = true;
                }
            }
        } else {
            if (g_active_tab != si) {
                if (g_components.getStyle(g_sidebar_items[si])) |s| {
                    s.background = fwk.style_mod.Color.rgb(30, 34, 46);
                    g_needs_render = true;
                }
            }
        }
    }

    if (g_frame_count % STATUS_UPDATE_INTERVAL == 0) {
        var buf: [96]u8 = undefined;
        var idx: usize = 0;
        appendStr(&buf, &idx, TAB_NAMES[g_active_tab]);
        appendStr(&buf, &idx, " | FPS: ");
        var tmp: [10]u8 = undefined;
        appendStr(&buf, &idx, intToAscii(&tmp, @as(u32, @intFromFloat(g_measured_fps))));
        appendStr(&buf, &idx, " | Els: ");
        appendStr(&buf, &idx, intToAscii(&tmp, g_components.activeCount()));
        appendStr(&buf, &idx, " | Sig: ");
        appendStr(&buf, &idx, intToAscii(&tmp, g_total_signal_updates));
        if (g_selected_card != INVALID) {
            appendStr(&buf, &idx, " | Sel: C");
            appendStr(&buf, &idx, intToAscii(&tmp, g_selected_card));
        }
        g_components.setText(g_demo_text_entity, buf[0..idx]);

        var sbuf: [64]u8 = undefined;
        var sidx: usize = 0;
        appendStr(&sbuf, &sidx, "Hover: ");
        if (g_hover_entity != INVALID) {
            appendStr(&sbuf, &sidx, intToAscii(&tmp, g_hover_entity));
        } else {
            appendStr(&sbuf, &sidx, "none");
        }
        appendStr(&sbuf, &sidx, " | Cmds: ");
        appendStr(&sbuf, &sidx, intToAscii(&tmp, g_gpu_renderer.cmd_count));
        g_components.setText(g_status_text, sbuf[0..sidx]);
    }

    g_render_tree.build(&g_components, g_root_entity);
    g_gpu_renderer.begin();
    for (g_render_tree.getCommands()) |cmd| {
        switch (cmd.cmd_type) {
            .draw_shadow => {
                g_gpu_renderer.pushQuadWithShadow(
                    cmd.x,
                    cmd.y,
                    cmd.w,
                    cmd.h,
                    cmd.r,
                    cmd.g,
                    cmd.b,
                    cmd.a,
                    cmd.corner_radius,
                    cmd.shadow_radius,
                    cmd.shadow_offset_x,
                    cmd.shadow_offset_y,
                );
            },
            .draw_quad => {
                g_gpu_renderer.pushQuad(cmd.x, cmd.y, cmd.w, cmd.h, cmd.r, cmd.g, cmd.b, cmd.a, cmd.corner_radius);
            },
            .draw_text => {
                if (cmd.text_len > 0) {
                    g_gpu_renderer.pushQuad(cmd.x, cmd.y, cmd.w, @min(cmd.h, cmd.font_size + 2), cmd.r, cmd.g, cmd.b, cmd.a * 0.15, 2);
                }
            },
            else => {},
        }
    }
}

export fn nz_set_canvas_size(w: f32, h: f32) void {
    if (w != w or h != h or w <= 0 or h <= 0) return;
    if (w > 16384 or h > 16384) return;
    g_canvas_width = w;
    g_canvas_height = h;
    g_layout_engine.setRootSize(w, h);
    g_needs_render = true;
}

export fn nz_set_mouse(x: f32, y: f32) void {
    if (x != x or y != y) return;
    if (g_mouse_x != x or g_mouse_y != y) {
        g_mouse_x = x;
        g_mouse_y = y;
        g_needs_render = true;
    }
}

export fn nz_get_vertex_buffer_ptr() [*]const f32 {
    return @ptrCast(g_gpu_renderer.vertexDataPtr());
}

export fn nz_get_index_buffer_ptr() [*]const u32 {
    return @ptrCast(g_gpu_renderer.indexDataPtr());
}

export fn nz_get_frame_count() u32 {
    return g_frame_count;
}

export fn nz_get_renderer_vertex_count() u32 {
    return g_gpu_renderer.vertex_count;
}

export fn nz_get_renderer_index_count() u32 {
    return g_gpu_renderer.index_count;
}

export fn nz_get_renderer_cmd_count() u32 {
    return g_gpu_renderer.cmd_count;
}

export fn nz_get_element_count() u32 {
    return g_components.activeCount();
}

export fn nz_get_node_count() u32 {
    return g_layout_engine.activeCount();
}

export fn nz_get_style_count() u32 {
    return g_style_store.activeCount();
}

export fn nz_get_render_cmd_count() u32 {
    return g_render_tree.commandCount();
}

export fn nz_push_event(event_type: u32, target_id: u32, x: f32, y: f32) void {
    if (x != x or y != y) return;
    const et: EventType = switch (event_type) {
        0 => .click,
        1 => .keydown,
        2 => .keyup,
        3 => .mousemove,
        4 => .mousedown,
        5 => .mouseup,
        6 => .input,
        7 => .resize,
        8 => .scroll,
        9 => .wheel,
        10 => .focus,
        11 => .blur,
        else => return,
    };
    g_bridge.pushEvent(.{ .event_type = et, .target_id = target_id, .x = x, .y = y });
}

export fn nz_push_event_ex(event_type: u32, target_id: u32, x: f32, y: f32, key_code: u32, delta_x: f32, delta_y: f32, modifiers: u32) void {
    if (x != x or y != y) return;
    if (delta_x != delta_x or delta_y != delta_y) return;
    _ = modifiers;
    const et: EventType = switch (event_type) {
        0 => .click,
        1 => .keydown,
        2 => .keyup,
        3 => .mousemove,
        4 => .mousedown,
        5 => .mouseup,
        6 => .input,
        7 => .resize,
        8 => .scroll,
        9 => .wheel,
        10 => .focus,
        11 => .blur,
        else => return,
    };
    g_bridge.pushEvent(.{ .event_type = et, .target_id = target_id, .x = x, .y = y, .key_code = key_code, .delta_x = delta_x, .delta_y = delta_y });
    g_needs_render = true;

    switch (et) {
        .click => {
            if (g_layout_engine.hitTest(g_layout_engine.activeCount() -| 1, x, y)) |hit_lid| {
                if (entityByLayoutId(hit_lid)) |hit_eid| {
                    if (isSidebarEntity(hit_eid)) {
                        var si: u32 = 0;
                        while (si < MAX_SIDEBAR_ITEMS) : (si += 1) {
                            if (hit_eid == g_sidebar_items[si] or hit_eid == g_sidebar_labels[si]) {
                                handleSidebarClick(si);
                                return;
                            }
                        }
                    }
                    if (findCardIndex(hit_eid)) |ci| {
                        handleCardClick(ci);
                        return;
                    }
                }
            }
        },
        .keydown => {
            switch (key_code) {
                37 => selectCardByOffset(-1),
                38 => selectCardByOffset(-8),
                39 => selectCardByOffset(1),
                40 => selectCardByOffset(8),
                49 => handleSidebarClick(0),
                50 => handleSidebarClick(1),
                51 => handleSidebarClick(2),
                52 => handleSidebarClick(3),
                27 => {
                    if (g_selected_card != INVALID) {
                        applySelectionStyle(g_demo_entities[g_selected_card], false);
                        g_selected_card = INVALID;
                    }
                },
                else => {},
            }
        },
        .mousedown => {
            g_mouse_down = true;
        },
        .mouseup => {
            g_mouse_down = false;
        },
        .mousemove => {
            g_mouse_x = x;
            g_mouse_y = y;
        },
        else => {},
    }
}

export fn nz_pop_command_type() u32 {
    if (g_bridge.popCommand()) |cmd| return @intFromEnum(cmd.cmd_type);
    return 0xFFFFFFFF;
}

export fn nz_get_bridge_cmd_count() u32 {
    return g_bridge.cmd_count;
}

export fn nz_get_total_commands() u32 {
    return g_gpu_renderer.cmd_count;
}

export fn nz_get_total_signal_updates() u32 {
    return g_total_signal_updates;
}

export fn nz_get_total_effects_fired() u32 {
    return g_total_effects_fired;
}

export fn nz_get_fps() f64 {
    return g_measured_fps;
}

export fn nz_get_hover_entity() u32 {
    return g_hover_entity;
}

export fn nz_get_focus_entity() u32 {
    return g_focus_entity;
}

export fn nz_get_selected_card() u32 {
    return g_selected_card;
}

export fn nz_get_active_tab() u32 {
    return g_active_tab;
}

export fn nz_create_signal(initial: f32) u32 {
    if (initial != initial) return INVALID;
    if (g_signal_count >= MAX_SIGNALS) return INVALID;
    const id = g_signal_count;
    g_signal_values[id] = initial;
    g_signal_versions[id] = 0;
    g_signal_count += 1;
    return id;
}

export fn nz_set_signal(id: u32, value: f32) void {
    if (id >= g_signal_count) return;
    if (value != value) return;
    if (g_signal_values[id] != value) {
        g_signal_values[id] = value;
        g_signal_versions[id] +%= 1;
        g_total_signal_updates += 1;
        g_needs_render = true;
    }
}

export fn nz_get_signal(id: u32) f32 {
    if (id >= g_signal_count) return 0;
    return g_signal_values[id];
}

export fn nz_get_signal_count() u32 {
    return g_signal_count;
}

export fn nz_get_signal_version(id: u32) u32 {
    if (id >= g_signal_count) return 0;
    return g_signal_versions[id];
}

export fn nz_create_node(type_id: u32) u32 {
    const et: ElementType = switch (type_id) {
        0 => .container,
        1 => .text,
        2 => .button,
        else => .container,
    };
    return g_components.create(et);
}

export fn nz_add_child(parent_id: u32, child_id: u32) void {
    g_components.addChild(parent_id, child_id);
}

export fn nz_set_node_text(node_id: u32, text_ptr: [*]const u8, text_len: u32) void {
    if (!g_components.alive(node_id) or text_len == 0) return;
    const clamped_len = @min(text_len, MAX_TEXT_LEN);
    g_components.setText(node_id, text_ptr[0..clamped_len]);
}

export fn nz_set_node_style_bg(node_id: u32, r: u32, g: u32, b: u32, a: u32) void {
    if (g_components.getStyle(node_id)) |s| {
        s.background = fwk.style_mod.Color.rgba(clampU8(r), clampU8(g), clampU8(b), clampU8(a));
    }
}

export fn nz_set_node_style_size(node_id: u32, w: f32, h: f32) void {
    if (w != w or h != h or w < 0 or h < 0) return;
    if (w > 16384 or h > 16384) return;
    if (g_components.getStyle(node_id)) |s| {
        s.width = fwk.style_mod.Length.px(w);
        s.height = fwk.style_mod.Length.px(h);
    }
}

export fn nz_set_node_style_radius(node_id: u32, radius: f32) void {
    if (radius != radius or radius < 0) return;
    if (g_components.getStyle(node_id)) |s| s.border_radius = radius;
}

export fn nz_set_node_visible(node_id: u32, visible: u32) void {
    if (g_components.getElementMut(node_id)) |e| e.visible = visible != 0;
}

export fn nz_get_batch_depth() u32 {
    return g_batch.depth;
}

export fn nz_get_profiler_scope_count() u32 {
    return g_profiler.scopeCount();
}

export fn _start() void {
    nz_init();
}

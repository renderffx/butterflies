const std = @import("std");
const testing = std.testing;

const signal = @import("core/signal.zig");
const effect = @import("core/effect.zig");
const batch = @import("core/batch.zig");
const node_mod = @import("reactivity/node.zig");
const dirty_mod = @import("reactivity/dirty.zig");
const element = @import("primitives/element.zig");
const webgpu = @import("renderer/webgpu.zig");
const webgpu_api = @import("renderer/webgpu_api.zig");
const lockfree_queue = @import("threading/lockfree_queue.zig");
const worker_pool_mod = @import("threading/worker_pool.zig");
const web_workers_mod = @import("threading/web_workers.zig");
const js_bridge = @import("bridge/js_bridge.zig");
const simd_mod = @import("math/simd.zig");
const string_intern_mod = @import("memory/string_intern.zig");
const slab_mod = @import("memory/slab.zig");
const event_loop_mod = @import("core/event_loop.zig");
const slot_map_mod = @import("core/slot_map.zig");
const profiler_mod = @import("core/profiler.zig");
const ecs_mod = @import("core/ecs.zig");
const benchmark_mod = @import("core/benchmark.zig");
const frame_scheduler_mod = @import("core/frame_scheduler.zig");
const wasm_mod = @import("wasm/platform.zig");

test {
    _ = signal;
}
test {
    _ = effect;
}
test {
    _ = batch;
}
test {
    _ = node_mod;
}
test {
    _ = dirty_mod;
}
test {
    _ = element;
}
test {
    _ = webgpu;
}
test {
    _ = webgpu_api;
}
test {
    _ = lockfree_queue;
}
test {
    _ = worker_pool_mod;
}
test {
    _ = web_workers_mod;
}
test {
    _ = js_bridge;
}
test {
    _ = simd_mod;
}
test {
    _ = string_intern_mod;
}
test {
    _ = slab_mod;
}
test {
    _ = event_loop_mod;
}
test {
    _ = slot_map_mod;
}
test {
    _ = profiler_mod;
}
test {
    _ = ecs_mod;
}
test {
    _ = benchmark_mod;
}
test {
    _ = frame_scheduler_mod;
}
test {
    _ = wasm_mod;
}

// ====================== INTEGRATION TESTS ======================

test "integration: signal -> effect -> dirty" {
    var sys = effect.EffectSystem.init();
    var s = signal.Signal(i32).init(0);
    var dt = dirty_mod.DirtyTracker.init();
    const eff_id = sys.create();
    sys.track(eff_id, 0, s.ver());
    s.set(10);
    sys.notify(0, s.ver());
    try testing.expectEqual(effect.EffectState.dirty, sys.state(eff_id));
    dt.markDirty(0);
    dt.markDirty(1);
    try testing.expect(dt.anyDirty());
    _ = sys.flush();
    const n = dt.collectDirty();
    try testing.expectEqual(@as(u32, 2), n);
}

test "integration: ECS + renderer pipeline" {
    var reg = ecs_mod.EntityRegistry(1024, 64).init();
    var positions = ecs_mod.SparseSet(simd_mod.Vec2(f32), 1024).init();
    var renderer = webgpu.Renderer.init();

    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        const e = reg.create().?;
        reg.setComponent(e, 0);
        _ = positions.insert(e, simd_mod.Vec2(f32).init(@floatFromInt(i), @floatFromInt(i * 2)));
    }

    renderer.begin();
    const ents = positions.entities();
    const pos = positions.data();
    for (ents, 0..) |e, idx| {
        if (reg.hasComponent(e, 0)) {
            renderer.pushQuad(pos[idx].x, pos[idx].y, 8, 8, 1, 1, 1, 1);
        }
    }
    renderer.flush();
    try testing.expectEqual(@as(u32, 400), renderer.vertex_count);
}

test "integration: benchmark + profiler" {
    var prof = profiler_mod.Profiler(256).init();
    var bench = benchmark_mod.Benchmark(1024).init();

    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        var name_buf: [32]u8 = undefined;
        const name = std.fmt.bufPrint(&name_buf, "work_{d}", .{i}) catch "work";
        var h = prof.beginScope(name);
        const start = bench.startSample();
        var j: u32 = 0;
        while (j < 1000) : (j += 1) {
            std.mem.doNotOptimizeAway(j * j);
        }
        bench.endSample(start);
        h.end();
    }

    try testing.expectEqual(@as(u32, 100), prof.scopeCount());
    try testing.expectEqual(@as(u32, 100), bench.sample_count);
}

test "integration: frame scheduler + ECS + signals" {
    var sched = frame_scheduler_mod.FrameScheduler(16).init(1.0 / 60.0);
    var reg = ecs_mod.EntityRegistry(4096, 64).init();
    var sig = signal.Signal(f32).init(0.0);

    var entities: [100]ecs_mod.EntityId = undefined;
    var i: u32 = 0;
    while (i < 100) : (i += 1) {
        entities[i] = reg.create().?;
        reg.setComponent(entities[i], 0);
    }

    const noopSys = struct {
        fn f(_: ?*anyopaque, _: f64) void {}
    }.f;
    _ = sched.addSystem("render", noopSys, null, true);

    sched.update(1.0 / 60.0);
    sig.set(@as(f32, @floatFromInt(sched.frame_count)));
    try testing.expectEqual(@as(u64, 1), sched.frame_count);
    try testing.expect(sig.get() > 0);
}

test "integration: web workers + event loop" {
    var pool = web_workers_mod.WebWorkerPool(4, 256, 65536).init(2);
    var loop = event_loop_mod.EventLoop(8, 256).init();

    pool.workerStart(0);
    try testing.expectEqual(.working, pool.workerState(0));

    _ = loop.enqueueTask(.{});
    try testing.expectEqual(@as(u32, 1), loop.pendingTasks());

    pool.workerFinished(0);
    try testing.expectEqual(.idle, pool.workerState(0));
}

test "integration: WASM memory + slot map" {
    var mem = wasm_mod.WasmMemory.init(2);
    var sm = slot_map_mod.SlotMap(u32, 1024).init();

    const h = sm.insert(42).?;
    const val = sm.get(h).?;
    const bytes = std.mem.asBytes(val);
    _ = mem.writeSlice(0, bytes);
    const read_back = mem.readSlice(0, @sizeOf(u32)).?;
    try testing.expectEqual(@as(u32, 42), std.mem.bytesAsValue(u32, read_back[0..4]).*);
}

// ====================== UI PIPELINE INTEGRATION ======================

const style_mod = @import("ui/style.zig");
const layout_mod = @import("ui/layout.zig");
const component_mod = @import("ui/component.zig");
const render_tree_mod = @import("ui/render_tree.zig");
const event_dispatch_mod = @import("ui/event_dispatch.zig");
const gpu_render_mod = @import("renderer/gpu_render.zig");

test "integration: full UI pipeline - component -> layout -> render_tree -> gpu" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(1920, 1080);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var rt = render_tree_mod.RenderTree.init();
    var gpu = gpu_render_mod.GpuRenderer.init();

    const root = cs.create(.container);
    cs.getStyle(root).?.direction = .row;
    cs.getStyle(root).?.width = style_mod.Length.fill();
    cs.getStyle(root).?.height = style_mod.Length.fill();
    cs.getStyle(root).?.background = style_mod.Color.rgb(30, 30, 40);

    const sidebar = cs.create(.container);
    cs.getStyle(sidebar).?.width = style_mod.Length.px(240);
    cs.getStyle(sidebar).?.height = style_mod.Length.fill();
    cs.getStyle(sidebar).?.background = style_mod.Color.rgb(20, 22, 30);
    cs.getStyle(sidebar).?.padding = style_mod.Rect.all(8);
    cs.addChild(root, sidebar);

    var nav_items: [5]component_mod.EntityId = undefined;
    const nav_labels = [_][]const u8{ "Home", "Dashboard", "Analytics", "Settings", "Profile" };
    var ni: u32 = 0;
    while (ni < 5) : (ni += 1) {
        const item = cs.create(.container);
        cs.getStyle(item).?.height = style_mod.Length.px(36);
        cs.getStyle(item).?.padding = style_mod.Rect{ .left = 12, .right = 12, .top = 8, .bottom = 8 };
        cs.getStyle(item).?.border_radius = 6;
        cs.getStyle(item).?.background = style_mod.Color.rgb(35, 39, 52);
        cs.getStyle(item).?.margin = style_mod.Rect{ .bottom = 4 };
        cs.addChild(sidebar, item);
        nav_items[ni] = item;

        const label = cs.create(.text);
        cs.setText(label, nav_labels[ni]);
        cs.getStyle(label).?.color = style_mod.Color.rgb(180, 190, 210);
        cs.addChild(item, label);
    }

    const content = cs.create(.container);
    cs.getStyle(content).?.flex_grow = 1;
    cs.getStyle(content).?.height = style_mod.Length.fill();
    cs.getStyle(content).?.padding = style_mod.Rect.all(16);
    cs.addChild(root, content);

    const header = cs.create(.container);
    cs.getStyle(header).?.direction = .row;
    cs.getStyle(header).?.height = style_mod.Length.px(48);
    cs.getStyle(header).?.align_items = .center;
    cs.getStyle(header).?.margin = style_mod.Rect{ .bottom = 16 };
    cs.addChild(content, header);

    const title = cs.create(.text);
    cs.setText(title, "Butterflies Dashboard");
    cs.getStyle(title).?.color = style_mod.Color.WHITE;
    cs.addChild(header, title);

    const card_grid = cs.create(.container);
    cs.getStyle(card_grid).?.direction = .row;
    cs.getStyle(card_grid).?.flex_grow = 1;
    cs.addChild(content, card_grid);

    var cards: [6]component_mod.EntityId = undefined;
    var ci: u32 = 0;
    while (ci < 6) : (ci += 1) {
        const card = cs.create(.container);
        cs.getStyle(card).?.width = style_mod.Length.px(200);
        cs.getStyle(card).?.height = style_mod.Length.px(120);
        cs.getStyle(card).?.border_radius = 8;
        cs.getStyle(card).?.margin = style_mod.Rect.all(4);
        cs.getStyle(card).?.padding = style_mod.Rect.all(12);
        cs.getStyle(card).?.background = style_mod.Color.rgb(@intCast(40 + ci * 30), 50, 80);
        cs.addChild(card_grid, card);
        cards[ci] = card;

        const card_title = cs.create(.text);
        cs.setText(card_title, "Card");
        cs.getStyle(card_title).?.color = style_mod.Color.WHITE;
        cs.addChild(card, card_title);
    }

    le.compute();

    try testing.expect(cs.alive(root));
    try testing.expect(cs.alive(sidebar));
    try testing.expect(cs.alive(title));
    try testing.expect(cs.getLayout(root) != null);
    try testing.expect(cs.getLayout(content) != null);

    rt.build(&cs, root);
    try testing.expect(rt.cmd_count > 5);

    gpu.begin();
    const cmds = rt.getCommands();
    for (cmds) |cmd| {
        if (cmd.cmd_type == .draw_quad) {
            gpu.pushQuad(cmd.x, cmd.y, cmd.w, cmd.h, cmd.r, cmd.g, cmd.b, cmd.a, cmd.corner_radius);
        }
    }
    try testing.expect(gpu.vertex_count > 0);
    try testing.expect(gpu.index_count > 0);
}

test "integration: UI events - click -> dispatch -> handler" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(800, 600);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var ed = event_dispatch_mod.EventDispatch.init();

    const root = cs.create(.container);
    cs.getStyle(root).?.width = style_mod.Length.fill();
    cs.getStyle(root).?.height = style_mod.Length.fill();

    const btn = cs.create(.button);
    cs.getStyle(btn).?.width = style_mod.Length.px(200);
    cs.getStyle(btn).?.height = style_mod.Length.px(48);
    cs.getStyle(btn).?.background = style_mod.Color.rgb(50, 120, 200);
    cs.addChild(root, btn);
    le.compute();

    var click_count: u32 = 0;
    const Ctx = struct { count: *u32 };
    var ctx = Ctx{ .count = &click_count };
    ed.register(btn, .click, @ptrCast(&struct {
        fn handler(ptr: *anyopaque, _: event_dispatch_mod.UiEvent) void {
            const c: *Ctx = @ptrCast(@alignCast(ptr));
            c.count.* += 1;
        }
    }.handler), &ctx);

    ed.pushEvent(.{ .event_type = .click, .target_id = btn, .x = 100, .y = 300 });
    ed.processQueue(&cs);
    try testing.expectEqual(@as(u32, 1), click_count);

    ed.pushEvent(.{ .event_type = .click, .target_id = btn, .x = 100, .y = 300 });
    ed.pushEvent(.{ .event_type = .click, .target_id = btn, .x = 100, .y = 300 });
    ed.processQueue(&cs);
    try testing.expectEqual(@as(u32, 3), click_count);
}

test "integration: UI hover tracking" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(800, 600);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var ed = event_dispatch_mod.EventDispatch.init();

    const root = cs.create(.container);
    cs.getStyle(root).?.width = style_mod.Length.fill();
    cs.getStyle(root).?.height = style_mod.Length.fill();

    const panel_a = cs.create(.container);
    cs.getStyle(panel_a).?.width = style_mod.Length.px(400);
    cs.getStyle(panel_a).?.height = style_mod.Length.px(300);
    cs.addChild(root, panel_a);

    const panel_b = cs.create(.container);
    cs.getStyle(panel_b).?.width = style_mod.Length.px(400);
    cs.getStyle(panel_b).?.height = style_mod.Length.px(300);
    cs.addChild(root, panel_b);

    le.compute();

    var hover_enter_count: u32 = 0;
    var hover_exit_count: u32 = 0;
    const HoverCtx = struct { enters: *u32, exits: *u32 };
    var hctx = HoverCtx{ .enters = &hover_enter_count, .exits = &hover_exit_count };
    ed.register(panel_a, .hover_enter, @ptrCast(&struct {
        fn handler(ptr: *anyopaque, _: event_dispatch_mod.UiEvent) void {
            const c: *HoverCtx = @ptrCast(@alignCast(ptr));
            c.enters.* += 1;
        }
    }.handler), &hctx);
    ed.register(panel_a, .hover_exit, @ptrCast(&struct {
        fn handler(ptr: *anyopaque, _: event_dispatch_mod.UiEvent) void {
            const c: *HoverCtx = @ptrCast(@alignCast(ptr));
            c.exits.* += 1;
        }
    }.handler), &hctx);

    ed.updateHover(panel_a, &cs);
    try testing.expectEqual(@as(u32, 1), hover_enter_count);

    ed.updateHover(panel_b, &cs);
    try testing.expectEqual(@as(u32, 1), hover_exit_count);
}

test "integration: reactive signal -> effect -> UI update -> render" {
    var sig = signal.Signal(f32).init(0.0);
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(800, 600);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var rt = render_tree_mod.RenderTree.init();

    const root = cs.create(.container);
    cs.getStyle(root).?.width = style_mod.Length.fill();
    cs.getStyle(root).?.height = style_mod.Length.fill();

    const indicator = cs.create(.container);
    cs.getStyle(indicator).?.width = style_mod.Length.px(100);
    cs.getStyle(indicator).?.height = style_mod.Length.px(100);
    cs.getStyle(indicator).?.background = style_mod.Color.rgb(255, 0, 0);
    cs.addChild(root, indicator);
    le.compute();

    sig.set(50.0);

    if (cs.getStyle(indicator)) |s| {
        const val = sig.get();
        s.background = style_mod.Color.rgb(@intFromFloat(val), 100, 200);
    }

    rt.build(&cs, root);
    try testing.expect(rt.cmd_count >= 1);
}

test "integration: dynamic UI - create/destroy/update elements" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(1920, 1080);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var rt = render_tree_mod.RenderTree.init();
    var gpu = gpu_render_mod.GpuRenderer.init();

    const root = cs.create(.container);
    cs.getStyle(root).?.direction = .row;
    cs.getStyle(root).?.width = style_mod.Length.fill();
    cs.getStyle(root).?.height = style_mod.Length.fill();
    cs.addChild(root, cs.create(.container));

    var items: [20]component_mod.EntityId = undefined;
    var i: u32 = 0;
    while (i < 20) : (i += 1) {
        const item = cs.create(.container);
        cs.getStyle(item).?.width = style_mod.Length.px(100);
        cs.getStyle(item).?.height = style_mod.Length.px(50);
        cs.getStyle(item).?.background = style_mod.Color.rgb(@intCast(i * 12), 100, 200);
        cs.addChild(root, item);
        items[i] = item;
    }

    le.compute();
    rt.build(&cs, root);
    const initial_count = rt.cmd_count;

    cs.destroy(items[5]);
    cs.destroy(items[10]);
    cs.destroy(items[15]);
    le.compute();
    rt.build(&cs, root);
    try testing.expect(rt.cmd_count < initial_count);

    for (items) |item| {
        if (cs.alive(item)) {
            if (cs.getStyle(item)) |s| {
                s.background = style_mod.Color.rgb(200, 50, 50);
            }
        }
    }

    le.compute();
    rt.build(&cs, root);
    gpu.begin();
    const cmds = rt.getCommands();
    for (cmds) |cmd| {
        if (cmd.cmd_type == .draw_quad) {
            gpu.pushQuad(cmd.x, cmd.y, cmd.w, cmd.h, cmd.r, cmd.g, cmd.b, cmd.a, cmd.corner_radius);
        }
    }
    try testing.expect(gpu.vertex_count >= 4);
}

test "integration: event bubbling through parent chain" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(800, 600);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var ed = event_dispatch_mod.EventDispatch.init();

    const root = cs.create(.container);
    const parent = cs.create(.container);
    const child = cs.create(.button);
    cs.addChild(root, parent);
    cs.addChild(parent, child);
    le.compute();

    var root_clicks: u32 = 0;
    var parent_clicks: u32 = 0;
    var child_clicks: u32 = 0;
    const BubbleCtx = struct { rc: *u32, pc: *u32, cc: *u32 };
    var bctx = BubbleCtx{ .rc = &root_clicks, .pc = &parent_clicks, .cc = &child_clicks };

    ed.register(root, .click, @ptrCast(&struct {
        fn handler(ptr: *anyopaque, _: event_dispatch_mod.UiEvent) void {
            const c: *BubbleCtx = @ptrCast(@alignCast(ptr));
            c.rc.* += 1;
        }
    }.handler), &bctx);
    ed.register(parent, .click, @ptrCast(&struct {
        fn handler(ptr: *anyopaque, _: event_dispatch_mod.UiEvent) void {
            const c: *BubbleCtx = @ptrCast(@alignCast(ptr));
            c.pc.* += 1;
        }
    }.handler), &bctx);
    ed.register(child, .click, @ptrCast(&struct {
        fn handler(ptr: *anyopaque, _: event_dispatch_mod.UiEvent) void {
            const c: *BubbleCtx = @ptrCast(@alignCast(ptr));
            c.cc.* += 1;
        }
    }.handler), &bctx);

    ed.pushEvent(.{ .event_type = .click, .target_id = child });
    ed.processQueue(&cs);

    try testing.expectEqual(@as(u32, 1), child_clicks);
    try testing.expectEqual(@as(u32, 1), parent_clicks);
    try testing.expectEqual(@as(u32, 1), root_clicks);
}

test "integration: GPU renderer + render tree full frame" {
    var ss = style_mod.StyleStore.init();
    var le = layout_mod.LayoutEngine.init(&ss);
    le.setRootSize(1920, 1080);
    var cs = component_mod.ComponentStore.init(&ss, &le);
    var rt = render_tree_mod.RenderTree.init();
    var gpu = gpu_render_mod.GpuRenderer.init();

    const root = cs.create(.container);
    cs.getStyle(root).?.direction = .row;
    cs.getStyle(root).?.flex_grow = 1;
    cs.getStyle(root).?.width = style_mod.Length.fill();
    cs.getStyle(root).?.height = style_mod.Length.fill();
    cs.getStyle(root).?.background = style_mod.Color.rgb(15, 15, 25);

    const sidebar = cs.create(.container);
    cs.getStyle(sidebar).?.width = style_mod.Length.px(220);
    cs.getStyle(sidebar).?.height = style_mod.Length.fill();
    cs.getStyle(sidebar).?.background = style_mod.Color.rgb(20, 22, 32);
    cs.addChild(root, sidebar);

    var si: u32 = 0;
    while (si < 8) : (si += 1) {
        const nav = cs.create(.container);
        cs.getStyle(nav).?.height = style_mod.Length.px(32);
        cs.getStyle(nav).?.margin = style_mod.Rect{ .bottom = 2 };
        cs.getStyle(nav).?.padding = style_mod.Rect.all(6);
        cs.getStyle(nav).?.border_radius = 4;
        cs.getStyle(nav).?.background = style_mod.Color.rgb(30, 34, 48);
        cs.addChild(sidebar, nav);
    }

    const main = cs.create(.container);
    cs.getStyle(main).?.flex_grow = 1;
    cs.getStyle(main).?.height = style_mod.Length.fill();
    cs.getStyle(main).?.padding = style_mod.Rect.all(12);
    cs.addChild(root, main);

    var ci2: u32 = 0;
    while (ci2 < 12) : (ci2 += 1) {
        const card = cs.create(.container);
        cs.getStyle(card).?.width = style_mod.Length.px(150);
        cs.getStyle(card).?.height = style_mod.Length.px(100);
        cs.getStyle(card).?.margin = style_mod.Rect.all(4);
        cs.getStyle(card).?.border_radius = 8;
        cs.getStyle(card).?.background = style_mod.Color.rgb(@intCast(30 + ci2 * 8), 40, 70);
        cs.addChild(main, card);
    }

    le.compute();
    rt.build(&cs, root);
    rt.sortByZ();

    gpu.begin();
    const cmds = rt.getCommands();
    for (cmds) |cmd| {
        if (cmd.cmd_type == .draw_quad) {
            gpu.pushQuad(cmd.x, cmd.y, cmd.w, cmd.h, cmd.r, cmd.g, cmd.b, cmd.a, cmd.corner_radius);
        }
    }

    try testing.expect(gpu.vertex_count > 0);
    try testing.expect(gpu.index_count > 0);
    try testing.expect(gpu.cmd_count > 0);
    try testing.expectEqual(gpu.vertex_count, gpu.index_count * 2 / 3);
}

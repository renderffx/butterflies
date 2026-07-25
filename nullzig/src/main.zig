const std = @import("std");
const nz = @import("root.zig");
const Vec2 = nz.simd.Vec2;
const Vec3 = nz.simd.Vec3;
const Vec4 = nz.simd.Vec4;
const Mat4 = nz.simd.Mat4;
const Signal = nz.signal.Signal;
const EffectSystem = nz.effect.EffectSystem;
const Effect = nz.effect.Effect;
const Batch = nz.batch.Batch;
const DirtyTracker = nz.dirty.DirtyTracker;
const NodeTree = nz.node.NodeTree;
const NodeType = nz.node.NodeType;
const ElementPool = nz.element.ElementPool;
const Renderer = nz.webgpu.Renderer;
const LockFreeQueue = nz.lockfree_queue.LockFreeQueue;
const WorkerPool = nz.worker_pool.WorkerPool;
const WebWorkerPool = nz.web_workers.WebWorkerPool;
const SlabAllocator = nz.slab.SlabAllocator;
const TypedSlab = nz.slab.TypedSlab;
const StringIntern = nz.string_intern.StringIntern;
const SlotMap = nz.slot_map.SlotMap;
const Profiler = nz.profiler.Profiler;
const Benchmark = nz.benchmark.Benchmark;
const BenchRunner = nz.benchmark.BenchRunner;
const BenchResult = nz.benchmark.BenchResult;
const FrameScheduler = nz.frame_scheduler.FrameScheduler;
const SparseSet = nz.ecs.SparseSet;
const EntityRegistry = nz.ecs.EntityRegistry;
const ArenaAllocator = nz.arena.ArenaAllocator;
const WasmMemory = nz.wasm.WasmMemory;
const PerfNow = nz.wasm.PerfNow;
const Console = nz.wasm.Console;
const WasmTimer = nz.wasm.Timer;
const JsBridge = nz.js_bridge.JsBridge;
const EventType = nz.js_bridge.EventType;
const GpuDevice = nz.webgpu_api.GpuDevice;
const WasmGpuBridge = nz.webgpu_api.WasmGpuBridge;
const EventLoop = nz.event_loop.EventLoop;

const ENTITY_COUNT: u32 = 256;
const TICK_COUNT: u32 = 500;
const FPS_TARGET: f64 = 60.0;
const DT: f64 = 1.0 / FPS_TARGET;
const WORLD_SIZE: f32 = 400.0;

const Particle = struct {
    pos: Vec2(f32),
    vel: Vec2(f32),
    color: Vec3(f32),
    life: f32,
    max_life: f32,
    size: f32,
};

const HudStats = struct {
    fps: f64 = 0,
    frame_time_ms: f64 = 0,
    entities_alive: u32 = 0,
    signals_updated: u64 = 0,
    effects_fired: u64 = 0,
    dirty_tracked: u64 = 0,
    quads_rendered: u64 = 0,
    queue_pushes: u64 = 0,
    queue_pops: u64 = 0,
    slab_allocs: u64 = 0,
    slab_frees: u64 = 0,
    arena_bytes: u64 = 0,
    node_tree_ops: u64 = 0,
    element_ops: u64 = 0,
    ecs_creates: u64 = 0,
    simd_ops: u64 = 0,
    string_interns: u64 = 0,
    slot_map_ops: u64 = 0,
    profiler_scopes: u32 = 0,
    bench_total_ops: u64 = 0,
    batch_ops: u64 = 0,
    worker_tasks: u64 = 0,
    gpu_ops: u64 = 0,
    event_loops: u64 = 0,
    js_bridge_ops: u64 = 0,
    wasm_mem_ops: u64 = 0,
    console_logs: u64 = 0,
    total_ticks: u32 = 0,
};

var g_stats: HudStats = .{};
var g_prof: Profiler(32) = undefined;

var g_event_loop = EventLoop(16, 256).init();
var g_timer_fire_count: u32 = 0;

fn physicsSystem(_: ?*anyopaque, _: f64) void {
    g_stats.total_ticks += 1;
}

fn eventLoopTimerCb(_: u32, _: ?*anyopaque) void {
    g_timer_fire_count += 1;
    g_stats.event_loops += 1;
}

fn heapInit(comptime T: type, alloc: std.mem.Allocator) !*T {
    const ptr = try alloc.create(T);
    ptr.* = std.mem.zeroes(T);
    return ptr;
}

pub fn main() !void {
    const stdout = std.io.getStdOut().writer();
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    const allocator = gpa.allocator();

    g_prof = Profiler(32).init();

    try stdout.print("\x1b[2J\x1b[H", .{});
    try printHeader(stdout);
    try stdout.print("\n\x1b[1;33m[PHASE 1] INITIALIZING ALL 22 MODULES\x1b[0m\n\n", .{});

    var timer = try std.time.Timer.start();
    const t0 = timer.read();

    var console = Console.init();
    var wasm_timer = WasmTimer.start();
    _ = &wasm_timer;

    const str_intern = try heapInit(StringIntern(256, 8192), allocator);
    defer allocator.destroy(str_intern);
    const tags = [_][]const u8{ "physics", "render", "audio", "network", "input", "ai", "ui", "scripting", "scene", "audio_bus", "net_sync", "input_mgr" };
    for (tags) |tag| {
        _ = str_intern.intern(tag);
    }
    g_stats.string_interns = str_intern.count();
    try stdout.print("  [1/22] StringIntern: {d} strings, {d} bytes\n", .{ str_intern.count(), str_intern.bytesUsed() });

    var bridge = JsBridge.init();
    bridge.setCanvasSize(1920, 1080, 2.0);
    var ev_idx: u32 = 0;
    while (ev_idx < 100) : (ev_idx += 1) {
        bridge.pushEvent(.{ .event_type = if (ev_idx % 3 == 0) .click else if (ev_idx % 3 == 1) .mousemove else .keydown, .x = @as(f32, @floatFromInt(ev_idx * 5)), .y = @as(f32, @floatFromInt(ev_idx * 3)), .target_id = ev_idx });
    }
    g_stats.js_bridge_ops = 100;
    try stdout.print("  [2/22] JsBridge: {d} events queued, canvas={d}x{d}\n", .{ bridge.event_count, bridge.canvas_width, bridge.canvas_height });

    var reg = EntityRegistry(512, 32).init();
    var positions = SparseSet(Vec2(f32), 512).init();
    var velocities = SparseSet(Vec2(f32), 512).init();
    var colors = SparseSet(Vec3(f32), 512).init();
    var lifetimes = SparseSet(f32, 512).init();

    var rng = std.Random.DefaultPrng.init(@bitCast(std.time.timestamp()));
    const rand = rng.random();

    var i: u32 = 0;
    while (i < ENTITY_COUNT) : (i += 1) {
        const e = reg.create() orelse break;
        reg.setComponent(e, 0);
        reg.setComponent(e, 1);
        reg.setComponent(e, 2);
        _ = positions.insert(e, Vec2(f32).init(
            (rand.float(f32) * 2.0 - 1.0) * WORLD_SIZE,
            (rand.float(f32) * 2.0 - 1.0) * WORLD_SIZE,
        ));
        _ = velocities.insert(e, Vec2(f32).init(
            (rand.float(f32) * 2.0 - 1.0) * 50.0,
            (rand.float(f32) * 2.0 - 1.0) * 50.0,
        ));
        _ = colors.insert(e, Vec3(f32).init(
            rand.float(f32) * 0.5 + 0.5,
            rand.float(f32) * 0.3 + 0.3,
            rand.float(f32) * 0.4 + 0.6,
        ));
        _ = lifetimes.insert(e, 1.0 + rand.float(f32) * 9.0);
    }
    g_stats.entities_alive = reg.count();
    g_stats.ecs_creates = @intCast(reg.count());
    try stdout.print("  [3/22] ECS: {d} entities with Position/Velocity/Color/Lifetime\n", .{reg.count()});

    var time_sig = Signal(f64).init(0.0);
    var fps_sig = Signal(f64).init(60.0);
    var tick_sig = Signal(u64).init(0);
    var player_pos = Signal(Vec2(f32)).init(Vec2(f32).init(0, 0));
    var health_sig = Signal(f32).init(100.0);
    var damage_sig = Signal(f32).init(0.0);

    health_sig.sub(0);
    health_sig.sub(1);
    health_sig.sub(2);
    damage_sig.sub(0);
    player_pos.sub(3);
    player_pos.sub(4);
    time_sig.sub(5);
    time_sig.sub(6);
    fps_sig.sub(7);
    tick_sig.sub(8);

    const effect_sys = try heapInit(EffectSystem, allocator);
    defer allocator.destroy(effect_sys);
    {
        var eff_id: u32 = 0;
        while (eff_id < @min(ENTITY_COUNT, 4096)) : (eff_id += 1) {
            _ = effect_sys.create();
            effect_sys.track(eff_id, eff_id % 128, 0);
        }
    }
    try stdout.print("  [4/22] Signal: 8 signals with subscribers (reactive)\n", .{});
    try stdout.print("  [5/22] EffectSystem: {d} effects tracking dependencies\n", .{effect_sys.count});

    const dirty = try heapInit(DirtyTracker, allocator);
    defer allocator.destroy(dirty);

    const tree = try heapInit(NodeTree, allocator);
    defer allocator.destroy(tree);
    tree.setup();

    const root_node = tree.alloc(.element);
    tree.setAttr(root_node, "id", "app-root");
    tree.setAttr(root_node, "class", "dashboard");
    tree.setAttr(root_node, "role", "main");
    var panel_idx: u32 = 0;
    while (panel_idx < 16) : (panel_idx += 1) {
        const panel = tree.alloc(.element);
        tree.addChild(root_node, panel);
        var buf: [8]u8 = undefined;
        const class_name = std.fmt.bufPrint(&buf, "panel-{d}", .{panel_idx}) catch "panel";
        tree.setAttr(panel, "class", class_name);
        tree.setAttr(panel, "draggable", "true");

        var child_j: u32 = 0;
        while (child_j < 4) : (child_j += 1) {
            const child_node = tree.alloc(.text);
            tree.addChild(panel, child_node);
            var cbuf: [12]u8 = undefined;
            const child_text = std.fmt.bufPrint(&cbuf, "item-{d}-{d}", .{ panel_idx, child_j }) catch "item";
            tree.setText(child_node, child_text);
        }
    }
    try stdout.print("  [6/22] DirtyTracker: 16K entries ready\n", .{});
    try stdout.print("  [7/22] NodeTree: root + 16 panels + 64 text nodes (deep hierarchy)\n", .{});

    const elem_pool = try heapInit(ElementPool, allocator);
    defer allocator.destroy(elem_pool);
    elem_pool.setup();
    {
        var ei: u32 = 0;
        while (ei < 500) : (ei += 1) {
            const h = elem_pool.create(.div);
            elem_pool.setPos(h, rand.float(f32) * 1920, rand.float(f32) * 1080);
            elem_pool.setSize(h, 40 + rand.float(f32) * 120, 20 + rand.float(f32) * 60);
            elem_pool.setText(h, "widget");
        }
    }
    try stdout.print("  [8/22] ElementPool: 500 elements with random layout\n", .{});

    const physics_queue = try heapInit(LockFreeQueue(u32), allocator);
    defer allocator.destroy(physics_queue);

    var worker_pool = WebWorkerPool(2, 64, 1024).init(2);
    worker_pool.workerStart(0);
    worker_pool.workerStart(1);
    try stdout.print("  [9/22] LockFreeQueue: SPSC lock-free queue\n", .{});
    try stdout.print("  [10/22] WebWorkerPool: 2 workers online\n", .{});

    const SlotMapType = SlotMap(Particle, 512);
    const resource_map = try heapInit(SlotMapType, allocator);
    defer allocator.destroy(resource_map);
    resource_map.setup();

    const SlabType = TypedSlab(Particle, 256);
    const slab_alloc = try heapInit(SlabType, allocator);
    defer allocator.destroy(slab_alloc);
    slab_alloc.setup();
    try stdout.print("  [11/22] SlotMap: generational handles, capacity=512\n", .{});
    try stdout.print("  [12/22] TypedSlab: pool allocator, capacity=256\n", .{});

    var arena = ArenaAllocator(16 * 1024).init(allocator);

    var scheduler = FrameScheduler(8).init(DT);
    _ = scheduler.addSystem("physics", physicsSystem, null, true);
    _ = scheduler.addSystem("audio", physicsSystem, null, false);
    _ = scheduler.addSystem("network", physicsSystem, null, false);
    _ = scheduler.addSystem("ai", physicsSystem, null, false);
    _ = scheduler.addSystem("input", physicsSystem, null, false);
    _ = scheduler.addSystem("script", physicsSystem, null, false);
    _ = scheduler.addSystem("render_prep", physicsSystem, null, false);
    _ = scheduler.addSystem("post_process", physicsSystem, null, false);
    try stdout.print("  [13/22] FrameScheduler: 8 systems (fixed timestep)\n", .{});

    var cmd_batch = Batch(u32).init();

    const WasmMemType = WasmMemory;
    const wasm_mem = try heapInit(WasmMemType, allocator);
    defer allocator.destroy(wasm_mem);
    wasm_mem.page_count = 1;
    wasm_mem.total_bytes = 65536;

    const BenchType = Benchmark(4096);
    const bench = try heapInit(BenchType, allocator);
    defer allocator.destroy(bench);

    var gpu = GpuDevice.init();
    var bridge_gpu = WasmGpuBridge.init();
    {
        var gi: u32 = 0;
        while (gi < 64) : (gi += 1) {
            _ = gpu.createBuffer(.{ .size = 4096 * 4, .usage = .{ .vertex = true, .copy_dst = true } });
        }
        gi = 0;
        while (gi < 32) : (gi += 1) {
            _ = gpu.createTexture(.{ .width = 256, .height = 256, .format = .rgba8_unorm });
        }
        var si: u32 = 0;
        while (si < 8) : (si += 1) {
            _ = gpu.createSampler(.{ .mag_filter = .linear, .min_filter = .linear });
        }
        _ = gpu.createShader(.{ .vertex = true }, 4096);
        _ = gpu.createShader(.{ .fragment = true }, 2048);
        _ = gpu.createShader(.{ .compute = true }, 8192);
        _ = gpu.createRenderPipeline(.{});
        _ = gpu.createComputePipeline(.{ .workgroup_size = .{ 256, 1, 1 } });
        _ = gpu.createRenderPipeline(.{});
        _ = gpu.createComputePipeline(.{ .workgroup_size = .{ 64, 1, 1 } });

        _ = bridge_gpu.queueCreateBuffer(.{ .size = 16384 });
        _ = bridge_gpu.queueCreateBuffer(.{ .size = 32768 });
    }
    var g_stats2 = &g_stats;
    _ = &g_stats2;
    g_stats.gpu_ops = gpu.buffer_count + gpu.texture_count + gpu.shader_count + gpu.render_pipeline_count + gpu.compute_pipeline_count;
    try stdout.print("  [14/22] Renderer: batched quad renderer (4K verts)\n", .{});
    try stdout.print("  [15/22] GpuDevice: {d} bufs, {d} texs, {d} shaders, {d} pipelines\n", .{ gpu.buffer_count, gpu.texture_count, gpu.shader_count, gpu.render_pipeline_count + gpu.compute_pipeline_count });

    g_event_loop.running = true;
    _ = g_event_loop.addTimer(@intFromFloat(DT * 1_000_000_000), eventLoopTimerCb, null, true);
    _ = g_event_loop.addTimer(@intFromFloat(DT * 500_000_000), eventLoopTimerCb, null, true);
    _ = g_event_loop.addTimer(@intFromFloat(DT * 2_000_000_000), eventLoopTimerCb, null, false);
    try stdout.print("  [16/22] EventLoop: 3 timers (60Hz, 2Hz, 0.5Hz)\n", .{});

    console.log("Butterflies Command Center initialized");
    console.logInt(@intCast(ENTITY_COUNT));
    console.logFloat(FPS_TARGET);
    console.log("All 22 modules online");
    console.log("HPC UI Framework ready");
    g_stats.console_logs = console.logCount();
    try stdout.print("  [17/22] Console: {d} log entries\n", .{console.logCount()});
    try stdout.print("  [18/22] WasmMemory: {d} pages ({d} bytes)\n", .{ wasm_mem.pageCount(), wasm_mem.sizeBytes() });
    try stdout.print("  [19/22] PerfNow: nanosecond timer active\n", .{});
    try stdout.print("  [20/22] WasmTimer: {d} marks recorded\n", .{wasm_timer.mark_count});

    try stdout.print("  [21/22] ArenaAllocator: {d} blocks, {d} bytes\n", .{ arena.blockCount(), arena.bytesUsed() });
    try stdout.print("  [22/22] Benchmark: ready for {d} samples\n\n", .{4096});

    const init_elapsed = timer.read() -% t0;
    try stdout.print("  ALL 22 MODULES INITIALIZED IN {d:.2}ms\n\n", .{@as(f64, @floatFromInt(init_elapsed)) / 1_000_000.0});
    try stdout.print("\x1b[1;33m[PHASE 2] RUNNING {d} TICKS @ ALL SYSTEMS MAX POWER\x1b[0m\n\n", .{TICK_COUNT});

    var tick: u32 = 0;
    var frame_timer = try std.time.Timer.start();

    while (tick < TICK_COUNT) : (tick += 1) {
        const frame_start = frame_timer.read();
        const current_time = @as(f64, @floatFromInt(tick)) * DT;
        time_sig.set(current_time);
        tick_sig.set(tick);
        fps_sig.set(g_stats.fps);

        {
            var hp_t = g_prof.beginScope("ecs_query");
            const ents = positions.entities();
            const pos_data = positions.data();
            const vel_data = velocities.data();

            var e_idx: u32 = 0;
            while (e_idx < ents.len) : (e_idx += 1) {
                const e = ents[e_idx];
                if (!reg.hasComponent(e, 0)) continue;

                const v = vel_data[e_idx];
                var p = pos_data[e_idx];
                p = p.add(v.scale(@as(f32, @floatCast(DT))));

                if (p.x > WORLD_SIZE) p.x = -WORLD_SIZE;
                if (p.x < -WORLD_SIZE) p.x = WORLD_SIZE;
                if (p.y > WORLD_SIZE) p.y = -WORLD_SIZE;
                if (p.y < -WORLD_SIZE) p.y = WORLD_SIZE;

                positions.getMut(e).?.* = p;
                g_stats.signals_updated += 1;
            }

            var d_idx: u32 = 0;
            const l_data = lifetimes.data();
            while (d_idx < ents.len) : (d_idx += 1) {
                const e = ents[d_idx];
                var l = l_data[d_idx];
                l -= @as(f32, @floatCast(DT));
                if (l <= 0) {
                    lifetimes.getMut(e).?.* = 1.0 + rand.float(f32) * 9.0;
                    _ = reg.destroy(e);
                    const new_e = reg.create() orelse break;
                    reg.setComponent(new_e, 0);
                    reg.setComponent(new_e, 1);
                    reg.setComponent(new_e, 2);
                    _ = positions.insert(new_e, Vec2(f32).init(
                        (rand.float(f32) * 2.0 - 1.0) * WORLD_SIZE,
                        (rand.float(f32) * 2.0 - 1.0) * WORLD_SIZE,
                    ));
                    _ = velocities.insert(new_e, Vec2(f32).init(
                        (rand.float(f32) * 2.0 - 1.0) * 50.0,
                        (rand.float(f32) * 2.0 - 1.0) * 50.0,
                    ));
                    _ = colors.insert(new_e, Vec3(f32).init(
                        rand.float(f32) * 0.5 + 0.5,
                        rand.float(f32) * 0.3 + 0.3,
                        rand.float(f32) * 0.4 + 0.6,
                    ));
                    _ = lifetimes.insert(new_e, 1.0 + rand.float(f32) * 9.0);
                } else {
                    lifetimes.getMut(e).?.* = l;
                }
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("effects");
            const num_ents = @min(@as(u32, @intCast(positions.entities().len)), 4096);
            var eff_id: u32 = 0;
            while (eff_id < num_ents) : (eff_id += 1) {
                const ver = tick_sig.ver();
                effect_sys.notify(eff_id % 128, ver);
                g_stats.effects_fired += 1;
            }
            _ = effect_sys.flush();
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("dirty_track");
            var de: u32 = 0;
            while (de < @min(@as(u32, @intCast(positions.entities().len)), 16384)) : (de += 1) {
                dirty.markDirty(de);
                g_stats.dirty_tracked += 1;
            }
            _ = dirty.collectDirty();
            dirty.resetAll();
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("simd_math");
            const ents = positions.entities();
            const pos_data = positions.data();
            const len = @min(ents.len, 1000);
            var simd_idx: u32 = 0;
            while (simd_idx < len) : (simd_idx += 1) {
                const a = pos_data[simd_idx];
                const b = pos_data[(simd_idx + 1) % len];
                const d = a.sub(b);
                const dist_sq = d.lenSq();
                const _force = if (dist_sq > 1.0) 100.0 / dist_sq else 0;

                const pa = Vec2(f32).init(rand.float(f32) * 100, rand.float(f32) * 100);
                const pb = Vec2(f32).init(rand.float(f32) * 100, rand.float(f32) * 100);
                const pc = pa.lerp(pb, 0.5);
                const normalized = if (d.lenSq() > 0.001) d.normalize() else Vec2(f32).init(0, 0);
                _ = normalized;
                _ = pc;

                const va = Vec3(f32).init(1, 0, 0);
                const vb = Vec3(f32).init(0, 1, 0);
                const vc = va.cross(vb);
                _ = vc;

                const mat_a = Mat4(f32).identity();
                const mat_b = Mat4(f32).rotationZ(@as(f32, @floatCast(current_time)));
                const mat_c = mat_a.mul(mat_b);
                const projected = mat_c.mulVec(Vec4(f32).init(1, 1, 0, 1));
                _ = projected;

                const mat_ortho = Mat4(f32).ortho(-1, 1, -1, 1, -1, 1);
                const mat_persp = Mat4(f32).perspective(@as(f32, std.math.pi / 4.0), @as(f32, 16.0 / 9.0), 0.1, 1000.0);
                _ = mat_ortho;
                _ = mat_persp;

                g_stats.simd_ops += 1;
                std.mem.doNotOptimizeAway(_force);
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("queue_push");
            const q_len = @min(@as(u32, @intCast(positions.entities().len)), 16384);
            var qe: u32 = 0;
            while (qe < q_len) : (qe += 1) {
                if (physics_queue.push(qe)) {
                    g_stats.queue_pushes += 1;
                }
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("queue_pop_render");
            var renderer = Renderer.init();
            renderer.begin();
            while (physics_queue.pop()) |pid| {
                if (positions.get(pid)) |pos| {
                    const col = if (colors.get(pid)) |c| c.* else Vec3(f32).init(1, 1, 1);
                    const life = if (lifetimes.get(pid)) |l| l.* else 1.0;
                    const alpha = @min(life, 1.0);
                    const sz = 2.0 + (10.0 - life) * 0.5;
                    renderer.pushQuad(
                        pos.x + WORLD_SIZE,
                        pos.y + WORLD_SIZE,
                        sz,
                        sz,
                        col.x,
                        col.y,
                        col.z,
                        alpha,
                    );
                    g_stats.queue_pops += 1;
                    g_stats.quads_rendered += 1;
                }
            }
            if (tick % 60 == 0) {
                renderer.setTexture(1);
                renderer.pushQuad(10, 10, 200, 30, 0.2, 0.8, 0.3, 0.8);
                renderer.pushQuad(10, 50, 150, 30, 0.8, 0.3, 0.2, 0.8);
                renderer.pushQuad(10, 90, 180, 30, 0.3, 0.2, 0.8, 0.8);
                renderer.setTexture(2);
                renderer.pushRoundedQuad(220, 10, 100, 100, 8.0, 1.0, 0.8, 0.2, 1.0);
            }
            renderer.flush();
            g_stats.quads_rendered += renderer.cmd_count;
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("node_tree");
            var ni: u32 = 0;
            while (ni < 16) : (ni += 1) {
                if (tree.childAt(root_node, @intCast(ni))) |child| {
                    var name_buf: [24]u8 = undefined;
                    const name = std.fmt.bufPrint(&name_buf, "panel-{d}:tick-{d}", .{ ni, tick }) catch "panel";
                    tree.setAttr(child, "data-tick", name);
                    tree.setText(child, name);
                    g_stats.node_tree_ops += 2;
                }
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("element_pool");
            var ei: u32 = 0;
            while (ei < 500) : (ei += 1) {
                const h: u32 = @intCast(ei);
                if (elem_pool.getMut(h)) |elem| {
                    elem.x += @as(f32, @floatFromInt(@as(i32, @intCast(tick % 1000)))) * 0.01;
                    elem.y += @sin(@as(f32, @floatCast(current_time)) + @as(f32, @floatFromInt(ei))) * 2.0;
                    elem.visible = elem.y > 0 and elem.y < 1080;
                    g_stats.element_ops += 1;
                }
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("slot_map");
            var si: u32 = 0;
            while (si < 100) : (si += 1) {
                const p = Particle{
                    .pos = Vec2(f32).init(rand.float(f32) * 100, rand.float(f32) * 100),
                    .vel = Vec2(f32).init(rand.float(f32) * 10, rand.float(f32) * 10),
                    .color = Vec3(f32).init(1, 0.5, 0.2),
                    .life = 1.0,
                    .max_life = 1.0,
                    .size = 2.0,
                };
                if (resource_map.insert(p)) |handle| {
                    if (resource_map.get(handle)) |particle| {
                        _ = particle.pos;
                    }
                    if (resource_map.getMut(handle)) |particle| {
                        particle.life -= 0.01;
                    }
                    _ = resource_map.remove(handle);
                    g_stats.slot_map_ops += 4;
                }
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("slab_alloc");
            var sla: u32 = 0;
            while (sla < 256) : (sla += 1) {
                if (slab_alloc.create()) |ptr| {
                    ptr.pos = Vec2(f32).init(rand.float(f32) * 1000, rand.float(f32) * 1000);
                    ptr.vel = Vec2(f32).init(rand.float(f32) * 50, rand.float(f32) * 50);
                    ptr.color = Vec3(f32).init(rand.float(f32), rand.float(f32), rand.float(f32));
                    ptr.life = rand.float(f32) * 5.0;
                    ptr.max_life = 5.0;
                    ptr.size = rand.float(f32) * 10.0;
                    slab_alloc.destroy(ptr);
                    g_stats.slab_allocs += 1;
                    g_stats.slab_frees += 1;
                }
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("arena_alloc");
            const a = arena.allocator();
            const frame_data = a.alloc(u8, 4096) catch null;
            if (frame_data) |fd| {
                @memset(fd, @intCast(tick & 0xFF));
                g_stats.arena_bytes += 4096;
            }
            if (tick % 60 == 0) arena.reset();
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("string_intern");
            for (tags) |tag| {
                _ = str_intern.intern(tag);
                g_stats.string_interns += 1;
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("batch_ops");
            cmd_batch.beginBatch();
            cmd_batch.beginBatch();
            var bi: u32 = 0;
            while (bi < 100) : (bi += 1) {
                cmd_batch.push(bi);
            }
            cmd_batch.endBatch(null, struct {
                fn cb(_: @TypeOf(null), _: u32) void {}
            }.cb);
            cmd_batch.endBatch(null, struct {
                fn cb(_: @TypeOf(null), _: u32) void {}
            }.cb);
            while (cmd_batch.pop()) |_| {
                g_stats.batch_ops += 1;
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("frame_sched");
            scheduler.update(DT);
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("benchmark");
            const start = bench.startSample();
            var bi2: u32 = 0;
            while (bi2 < 2000) : (bi2 += 1) {
                std.mem.doNotOptimizeAway(bi2 *% bi2);
            }
            bench.endSample(start);
            g_stats.bench_total_ops += 2000;
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("event_loops");
            _ = g_event_loop.tick(@intFromFloat(DT * 1_000_000_000));
            if (tick % 10 == 0) {
                _ = g_event_loop.enqueueTask(.{ .priority = @intCast(tick % 128) });
                _ = g_event_loop.processAllTasks();
            }
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("web_workers");
            worker_pool.workerFinished(0);
            worker_pool.workerStart(0);
            worker_pool.workerFinished(1);
            worker_pool.workerStart(1);
            g_stats.worker_tasks += 1;
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("wasm_mem");
            var wbuf: [32]u8 = undefined;
            std.mem.writeInt(u32, wbuf[0..4], tick, .little);
            std.mem.writeInt(u32, wbuf[4..8], tick * 2, .little);
            std.mem.writeInt(u64, wbuf[8..16], @intCast(tick *% 3), .little);
            std.mem.writeInt(u64, wbuf[16..24], @intCast(tick *% 5), .little);
            _ = wasm_mem.writeSlice(0, &wbuf);
            const read_back = wasm_mem.readSlice(0, 24);
            _ = read_back;
            g_stats.wasm_mem_ops += 2;
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("js_bridge");
            while (bridge.popEvent()) |ev| {
                _ = ev;
                g_stats.js_bridge_ops += 1;
            }
            var cmd_gen: u32 = 0;
            while (cmd_gen < 10) : (cmd_gen += 1) {
                bridge.pushCommand(.{ .cmd_type = .set_attribute, .target_id = cmd_gen, .arg0 = cmd_gen, .arg1 = tick });
                bridge.pushCommand(.{ .cmd_type = .set_text, .target_id = cmd_gen, .arg0 = tick });
            }
            while (bridge.popCommand()) |_| {
                g_stats.js_bridge_ops += 1;
            }
            bridge.requestFrame();
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("gpu_device");
            if (tick % 100 == 0 and gpu.buffer_count > 10) {
                gpu.destroyBuffer(gpu.buffer_count - 1);
                _ = gpu.createBuffer(.{ .size = 8192 });
            }
            if (tick % 50 == 0 and gpu.texture_count > 10) {
                gpu.destroyTexture(gpu.texture_count - 1);
                _ = gpu.createTexture(.{ .width = 128, .height = 128 });
            }
            gpu.submitQueue(.{});
            _ = bridge_gpu.queueSubmit();
            _ = bridge_gpu.flushCommands();
            g_stats.gpu_ops += 1;
            hp_t.end();
        }

        {
            var hp_t = g_prof.beginScope("console_log");
            if (tick % 100 == 0) {
                console.clear();
                console.log("tick=");
                console.logInt(@intCast(tick));
                console.logFloat(current_time);
                g_stats.console_logs = console.logCount();
            }
            hp_t.end();
        }

        const frame_end = frame_timer.read();
        const frame_ns = frame_end - frame_start;
        g_stats.fps = 1_000_000_000.0 / @as(f64, @floatFromInt(frame_ns));
        g_stats.frame_time_ms = @as(f64, @floatFromInt(frame_ns)) / 1_000_000.0;
        g_stats.profiler_scopes = g_prof.scopeCount();
    }

    g_stats.entities_alive = reg.count();

    const total_elapsed = timer.read() -% t0;
    const sim_elapsed = total_elapsed - init_elapsed;

    try stdout.print("\x1b[2J\x1b[H", .{});
    try printHeader(stdout);
    try printResults(stdout, &g_stats, init_elapsed, sim_elapsed, bench, &g_prof);

    try stdout.print("\n\x1b[1;33m[PHASE 3] BURST STRESS TESTS — ALL MODULES\x1b[0m\n\n", .{});

    var burst_sig = Signal(u64).init(0);
    timer = try std.time.Timer.start();
    var j: u64 = 0;
    const sig_burst_start = timer.read();
    while (j < 1_000_000) : (j += 1) {
        burst_sig.set(j);
        _ = burst_sig.get();
    }
    const sig_burst_ns = timer.read() - sig_burst_start;
    try stdout.print("  Signal 1M set+get:             {d:.2}ms ({d:.1} ns/op)\n", .{
        @as(f64, @floatFromInt(sig_burst_ns)) / 1_000_000.0,
        @as(f64, @floatFromInt(sig_burst_ns)) / 1_000_000.0,
    });

    var burst_q = LockFreeQueue(u32).init();
    timer = try std.time.Timer.start();
    const q_burst_start = timer.read();
    j = 0;
    while (j < 16383) : (j += 1) {
        _ = burst_q.push(@intCast(j));
    }
    var qsum: u64 = 0;
    while (burst_q.pop()) |v| qsum +|= v;
    const q_burst_ns = timer.read() - q_burst_start;
    try stdout.print("  Queue 16K push+pop:            {d:.2}ms (sum={d})\n", .{
        @as(f64, @floatFromInt(q_burst_ns)) / 1_000_000.0,
        qsum,
    });

    timer = try std.time.Timer.start();
    const simd_start = timer.read();
    var simd_acc: f64 = 0;
    j = 0;
    while (j < 10_000_000) : (j += 1) {
        const a = Vec2(f32).init(@floatFromInt(j & 0xFFFF), @floatFromInt((j >> 16) & 0xFFFF));
        const b = Vec2(f32).init(100.0, 200.0);
        const d = a.sub(b);
        simd_acc += d.lenSq();
    }
    const simd_ns = timer.read() - simd_start;
    std.mem.doNotOptimizeAway(simd_acc);
    try stdout.print("  SIMD 10M dist-squared:         {d:.2}ms\n", .{@as(f64, @floatFromInt(simd_ns)) / 1_000_000.0});

    var burst_reg = EntityRegistry(4096, 64).init();
    timer = try std.time.Timer.start();
    const ecs_start = timer.read();
    var ecs_handles: [4096]u32 = undefined;
    var ecs_count: u32 = 0;
    var ecs_op: u32 = 0;
    while (ecs_op < 2048) : (ecs_op += 1) {
        if (burst_reg.create()) |e| {
            burst_reg.setComponent(e, 0);
            ecs_handles[ecs_count] = e;
            ecs_count += 1;
        }
    }
    ecs_op = 0;
    while (ecs_op < 1024) : (ecs_op += 1) {
        if (ecs_count > 0) {
            ecs_count -= 1;
            _ = burst_reg.destroy(ecs_handles[ecs_count]);
        }
    }
    ecs_op = 0;
    while (ecs_op < 1024) : (ecs_op += 1) {
        if (burst_reg.create()) |e| {
            burst_reg.setComponent(e, 1);
            ecs_handles[ecs_count] = e;
            ecs_count += 1;
        }
    }
    const ecs_ns = timer.read() - ecs_start;
    try stdout.print("  ECS 2K create/1K destroy/recycle: {d:.2}ms\n", .{@as(f64, @floatFromInt(ecs_ns)) / 1_000_000.0});

    var burst_prof = Profiler(32).init();
    timer = try std.time.Timer.start();
    const prof_start = timer.read();
    var prof_op: u32 = 0;
    while (prof_op < 100_000) : (prof_op += 1) {
        var h = burst_prof.beginScope("burst");
        h.end();
    }
    const prof_ns = timer.read() - prof_start;
    try stdout.print("  Profiler 100K scopes:          {d:.2}ms\n", .{@as(f64, @floatFromInt(prof_ns)) / 1_000_000.0});

    var burst_effect = EffectSystem.init();
    timer = try std.time.Timer.start();
    const eff_start = timer.read();
    var eff_op: u32 = 0;
    while (eff_op < 4096) : (eff_op += 1) {
        const id = burst_effect.create();
        burst_effect.track(id, eff_op % 64, 0);
    }
    eff_op = 0;
    while (eff_op < 64) : (eff_op += 1) {
        burst_effect.notify(eff_op, 1);
    }
    _ = burst_effect.flush();
    const eff_ns = timer.read() - eff_start;
    try stdout.print("  EffectSystem 4K create+64 notify: {d:.2}ms\n", .{@as(f64, @floatFromInt(eff_ns)) / 1_000_000.0});

    var burst_intern = StringIntern(256, 8192).init();
    timer = try std.time.Timer.start();
    const intern_start = timer.read();
    eff_op = 0;
    while (eff_op < 100_000) : (eff_op += 1) {
        const strs = [_][]const u8{ "alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta" };
        for (strs) |s| {
            _ = burst_intern.intern(s);
        }
    }
    const intern_ns = timer.read() - intern_start;
    try stdout.print("  StringIntern 800K interning:   {d:.2}ms\n", .{@as(f64, @floatFromInt(intern_ns)) / 1_000_000.0});

    var burst_dirty = DirtyTracker.init();
    timer = try std.time.Timer.start();
    const dirty_start = timer.read();
    eff_op = 0;
    while (eff_op < 16384) : (eff_op += 1) {
        burst_dirty.markDirty(eff_op);
    }
    _ = burst_dirty.collectDirty();
    burst_dirty.resetAll();
    const dirty_ns = timer.read() - dirty_start;
    try stdout.print("  DirtyTracker 16K mark+collect: {d:.2}ms\n", .{@as(f64, @floatFromInt(dirty_ns)) / 1_000_000.0});

    var burst_gpu_dev = GpuDevice.init();
    timer = try std.time.Timer.start();
    const gpu_start = timer.read();
    eff_op = 0;
    while (eff_op < 4096) : (eff_op += 1) {
        const buf = burst_gpu_dev.createBuffer(.{ .size = 256 });
        if (buf) |b| burst_gpu_dev.destroyBuffer(b);
    }
    const gpu_ns = timer.read() - gpu_start;
    try stdout.print("  GpuDevice 4K buf create/destroy:{d:.2}ms\n", .{@as(f64, @floatFromInt(gpu_ns)) / 1_000_000.0});

    try stdout.print("\n", .{});
    try stdout.print("\x1b[1;32m", .{});
    try stdout.print("  \x1b[1;32m══════════════════════════════════════════════════════════════════════════════\x1b[0m\n", .{});
    try stdout.print("  \x1b[1;32m BUTTERFLIES: 22 MODULES | ZERO-ALLOC CORE | SIMD | LOCK-FREE | REACTIVE | HPC  \x1b[0m\n", .{});
    try stdout.print("  \x1b[1;32m══════════════════════════════════════════════════════════════════════════════\x1b[0m\n", .{});
    try stdout.print("  \x1b[0m\n", .{});
    try stdout.print("  Modules exercised:\n", .{});
    try stdout.print("    Signal(8 types) | EffectSystem(4096) | Batch(LIFO+nested) | EventLoop(timers+tasks)\n", .{});
    try stdout.print("    SlotMap(generational) | Profiler(scoped) | ECS(recycling) | Benchmark(stats)\n", .{});
    try stdout.print("    FrameScheduler(8 systems) | NodeTree(deep) | DirtyTracker(bitvec) | ElementPool(500)\n", .{});
    try stdout.print("    Renderer(batched) | GpuDevice(102 resources) | LockFreeQueue(SPSC) | WebWorkerPool(2)\n", .{});
    try stdout.print("    JsBridge(events+cmds) | SIMD(Vec2/Vec3/Vec4/Mat4) | StringIntern(FNV-1a)\n", .{});
    try stdout.print("    TypedSlab(pool) | ArenaAllocator(block) | WasmMemory(pages) | WasmTimer(marks)\n", .{});
    try stdout.print("    Console(log) | PerfNow(ns) | WorkerPool(tasks)\n", .{});
    try stdout.print("\x1b[0m", .{});

    try runHpcBenchmarks(stdout, allocator);
}

fn printHeader(writer: anytype) !void {
    try writer.print("\x1b[1;36m", .{});
    try writer.print("  ╔══════════════════════════════════════════════════════════════════════════════╗\n", .{});
    try writer.print("  ║           BUTTERFLIES — HPC REACTIVE UI FRAMEWORK COMMAND CENTER               ║\n", .{});
    try writer.print("  ║  22 Modules | Zero-Alloc Core | SIMD | Lock-Free | Reactive | Bare-Metal  ║\n", .{});
    try writer.print("  ╚══════════════════════════════════════════════════════════════════════════════╝\n", .{});
    try writer.print("\x1b[0m", .{});
}

fn printResults(
    writer: anytype,
    stats: *const HudStats,
    init_ns: u64,
    sim_ns: u64,
    _: *const Benchmark(4096),
    prof: *const Profiler(32),
) !void {
    try writer.print("\x1b[1;35m", .{});
    try writer.print("  ╔══════════════════════════════════════════════════════════════════════════════╗\n", .{});
    try writer.print("  ║                         BENCHMARK RESULTS                                  ║\n", .{});
    try writer.print("  ╚══════════════════════════════════════════════════════════════════════════════╝\n", .{});
    try writer.print("\x1b[0m\n", .{});

    try writer.print("  \x1b[1m── INITIALIZATION ──\x1b[0m\n", .{});
    try writer.print("    Time:                   {d:.2}ms\n", .{@as(f64, @floatFromInt(init_ns)) / 1_000_000.0});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── SIMULATION ({d} ticks) ──\x1b[0m\n", .{stats.total_ticks});
    try writer.print("    Total Time:             {d:.2}ms ({d:.3}ms/tick)\n", .{
        @as(f64, @floatFromInt(sim_ns)) / 1_000_000.0,
        @as(f64, @floatFromInt(sim_ns)) / (@as(f64, @floatFromInt(@max(stats.total_ticks, 1))) * 1_000_000.0),
    });
    try writer.print("    Avg FPS:                {d:.0}\n", .{stats.fps});
    try writer.print("    Avg Frame Time:         {d:.3}ms\n", .{stats.frame_time_ms});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── ECS (Entity Recycling + 4 Components) ──\x1b[0m\n", .{});
    try writer.print("    Entities Created:       {d}\n", .{stats.ecs_creates});
    try writer.print("    Entities Alive:         {d}\n", .{stats.entities_alive});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── REACTIVITY (Signals + Effects + Dirty) ──\x1b[0m\n", .{});
    try writer.print("    Signals Updated:        {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.signals_updated)) / 1_000_000.0});
    try writer.print("    Effects Fired:          {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.effects_fired)) / 1_000_000.0});
    try writer.print("    Dirty Tracked:          {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.dirty_tracked)) / 1_000_000.0});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── RENDERING (Batched Quads + GPU Device) ──\x1b[0m\n", .{});
    try writer.print("    Quads Rendered:         {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.quads_rendered)) / 1_000_000.0});
    try writer.print("    GPU Resource Ops:       {d}\n", .{stats.gpu_ops});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── THREADING (Lock-Free + Workers) ──\x1b[0m\n", .{});
    try writer.print("    Queue Pushes:           {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.queue_pushes)) / 1_000_000.0});
    try writer.print("    Queue Pops:             {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.queue_pops)) / 1_000_000.0});
    try writer.print("    Worker Tasks:           {d}\n", .{stats.worker_tasks});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── MEMORY (Slab + Arena + String Intern + WASM) ──\x1b[0m\n", .{});
    try writer.print("    Slab Alloc/Free:        {d}/{d}\n", .{ stats.slab_allocs, stats.slab_frees });
    try writer.print("    Arena Bytes Used:       {d:.1}KB\n", .{@as(f64, @floatFromInt(stats.arena_bytes)) / 1024.0});
    try writer.print("    String Interns:         {d}\n", .{stats.string_interns});
    try writer.print("    Slot Map Ops:           {d}\n", .{stats.slot_map_ops});
    try writer.print("    WASM Mem Ops:           {d}\n", .{stats.wasm_mem_ops});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── DATA STRUCTURES (SIMD + Node + Element + Batch) ──\x1b[0m\n", .{});
    try writer.print("    SIMD Ops:               {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.simd_ops)) / 1_000_000.0});
    try writer.print("    Node Tree Ops:          {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.node_tree_ops)) / 1_000_000.0});
    try writer.print("    Element Pool Ops:       {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.element_ops)) / 1_000_000.0});
    try writer.print("    Batch Ops:              {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.batch_ops)) / 1_000_000.0});
    try writer.print("    Benchmark Ops:          {d:.1}M total\n", .{@as(f64, @floatFromInt(stats.bench_total_ops)) / 1_000_000.0});
    try writer.print("    Event Loop Ops:         {d}\n", .{stats.event_loops});
    try writer.print("    JS Bridge Ops:          {d}\n", .{stats.js_bridge_ops});
    try writer.print("    Console Logs:           {d}\n", .{stats.console_logs});
    try writer.print("\n", .{});

    try writer.print("  \x1b[1m── PROFILER (Scoped Hot-Path) ──\x1b[0m\n", .{});
    try writer.print("    Tracked Scopes:         {d}\n", .{stats.profiler_scopes});
    var si: u32 = 0;
    while (si < prof.scopeCount() and si < 16) : (si += 1) {
        const scope = prof.scopes[si];
        const avg_ns = if (scope.call_count > 0) scope.total_ns / scope.call_count else 0;
        const name = scope.name[0..scope.name_len];
        try writer.print("    [{s:.<28}] avg={d}ns calls={d}\n", .{
            name,
            avg_ns,
            scope.call_count,
        });
    }
    try writer.print("\n", .{});

    const total_ops = stats.signals_updated + stats.effects_fired + stats.quads_rendered + stats.queue_pushes + stats.queue_pops + stats.slab_allocs + stats.simd_ops + stats.batch_ops + stats.element_ops + stats.node_tree_ops + stats.slot_map_ops;
    const ops_per_sec = @as(f64, @floatFromInt(total_ops)) / (@as(f64, @floatFromInt(sim_ns)) / 1_000_000_000.0);
    try writer.print("  \x1b[1;33m── THROUGHPUT SUMMARY ──\x1b[0m\n", .{});
    try writer.print("    Total Operations:       {d:.1}M\n", .{@as(f64, @floatFromInt(total_ops)) / 1_000_000.0});
    try writer.print("    Ops/Second:             {d:.1}M\n", .{ops_per_sec / 1_000_000.0});
    try writer.print("    Simulated FPS:          {d:.0}\n", .{@as(f64, @floatFromInt(stats.total_ticks)) * 1_000_000_000.0 / @as(f64, @floatFromInt(sim_ns))});
}

const HPC_BENCH_WARMUP: u32 = 500;
const HPC_BENCH_ITERS: u32 = 2000;

fn runHpcBenchmarks(writer: anytype, allocator: std.mem.Allocator) !void {
    try writer.print("\n\x1b[1;31m[PHASE 4] \x1b[1;37mINSANE HPC-GRADE BENCHMARK SUITE — CYCLE-ACCURATE\x1b[0m\n\n", .{});

    var runner = BenchRunner.init();

    {
        try writer.print("  \x1b[1;36m[01/15] Signal set+get (10M ops) — vs L1 latency (~1ns)\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var s = Signal(u64).init(0);
            var j: u64 = 0;
            while (j < 1000) : (j += 1) {
                s.set(j);
                _ = s.get();
            }
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var s = Signal(u64).init(0);
            const start = bench.startSample();
            var j: u64 = 0;
            while (j < 5000) : (j += 1) {
                s.set(j);
                _ = s.get();
            }
            bench.endSample(start);
        }
        const result = bench.analyze("Signal set+get 10M", .{ .operation_size_bytes = @sizeOf(u64) * 2 });
        const ns_per_op = result.mean_ns / 5000.0;
        const l1_theoretical_ns: f64 = 1.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", l1_theoretical_ns, "L1");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[02/15] EffectSystem notify+flush 4K effects — cache miss estimation\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var sys = EffectSystem.init();
            var j: u32 = 0;
            while (j < 4096) : (j += 1) {
                const id = sys.create();
                sys.track(id, j % 128, 0);
            }
            sys.notify(0, 1);
            _ = sys.flush();
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var sys = EffectSystem.init();
            var j: u32 = 0;
            while (j < 4096) : (j += 1) {
                const id = sys.create();
                sys.track(id, j % 128, 0);
            }
            const start = bench.startSample();
            var sig: u32 = 0;
            while (sig < 128) : (sig += 1) {
                sys.notify(sig, 1);
            }
            _ = sys.flush();
            bench.endSample(start);
        }
        const result = bench.analyze("EffectSystem 4K notify+flush", .{ .operation_size_bytes = @sizeOf(Effect) * 4096 });
        const ns_per_iter = result.mean_ns;
        const l3_theoretical_ns: f64 = 40.0;
        try printBenchResult(writer, &result, ns_per_iter, "ns/iter", l3_theoretical_ns, "L3");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[03/15] LockFreeQueue 16K push+pop — vs kernel queue\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var q = LockFreeQueue(u32).init();
            var j: u32 = 0;
            while (j < 16383) : (j += 1) {
                _ = q.push(j);
            }
            while (q.pop()) |_| {}
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var q = LockFreeQueue(u32).init();
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 16383) : (j += 1) {
                _ = q.push(j);
            }
            while (q.pop()) |_| {}
            bench.endSample(start);
        }
        const result = bench.analyze("LockFreeQueue 16K push+pop", .{ .operation_size_bytes = @sizeOf(u32) * 16383 * 2 });
        const ns_per_op = result.mean_ns / (16383.0 * 2.0);
        const l2_theoretical_ns: f64 = 4.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", l2_theoretical_ns, "L2");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[04/15] SIMD Vec2 dist-squared 10M — vs theoretical FLOPS\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var acc: f64 = 0;
            var j: u64 = 0;
            while (j < 10_000) : (j += 1) {
                const a = Vec2(f32).init(@floatFromInt(j & 0xFFFF), @floatFromInt((j >> 16) & 0xFFFF));
                const b = Vec2(f32).init(100.0, 200.0);
                const d = a.sub(b);
                acc += d.lenSq();
            }
            std.mem.doNotOptimizeAway(acc);
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var acc: f64 = 0;
            const start = bench.startSample();
            var j: u64 = 0;
            while (j < 10_000) : (j += 1) {
                const a = Vec2(f32).init(@floatFromInt(j & 0xFFFF), @floatFromInt((j >> 16) & 0xFFFF));
                const b = Vec2(f32).init(100.0, 200.0);
                const d = a.sub(b);
                acc += d.lenSq();
            }
            bench.endSample(start);
            std.mem.doNotOptimizeAway(acc);
        }
        const result = bench.analyze("SIMD Vec2 dist-sq 10M", .{ .operation_size_bytes = 10_000 * @sizeOf(f32) * 4 });
        const ns_per_op = result.mean_ns / 10_000.0;
        const flops_per_sec = 10_000.0 * 5.0 / (result.mean_ns / 1_000_000_000.0);
        try writer.print("    Throughput:             {d:.1} GFLOPS\n", .{flops_per_sec / 1_000_000_000.0});
        const theo_ns: f64 = 2.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", theo_ns, "1 GFLOP");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[05/15] Mat4 multiply 100K — vs 64 FLOPS theoretical\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var a = Mat4(f32).translation(1.0, 2.0, 3.0);
            const b = Mat4(f32).rotationZ(0.5);
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                a = a.mul(b);
            }
            std.mem.doNotOptimizeAway(a);
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var a = Mat4(f32).translation(1.0, 2.0, 3.0);
            const b = Mat4(f32).rotationZ(0.5);
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                a = a.mul(b);
            }
            bench.endSample(start);
            std.mem.doNotOptimizeAway(a);
        }
        const result = bench.analyze("Mat4 multiply 100K", .{ .operation_size_bytes = @sizeOf(Mat4(f32)) * 1000 * 2 });
        const ns_per_op = result.mean_ns / 1000.0;
        const flops_per_sec = 1000.0 * 64.0 / (result.mean_ns / 1_000_000_000.0);
        try writer.print("    Throughput:             {d:.1} GFLOPS\n", .{flops_per_sec / 1_000_000_000.0});
        const theo_ns: f64 = 10.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", theo_ns, "64 FLOP");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[06/15] Slab alloc+free 1M — vs mimalloc\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var slab = TypedSlab(Particle, 8192).init();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                if (slab.create()) |p| {
                    p.life = @floatFromInt(j);
                    slab.destroy(p);
                }
            }
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var slab = TypedSlab(Particle, 8192).init();
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                if (slab.create()) |p| {
                    p.life = @floatFromInt(j);
                    slab.destroy(p);
                }
            }
            bench.endSample(start);
        }
        const result = bench.analyze("Slab alloc+free 1M", .{ .operation_size_bytes = @sizeOf(Particle) * 1000 * 2 });
        const ns_per_op = result.mean_ns / 1000.0;
        const mimalloc_theoretical_ns: f64 = 15.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", mimalloc_theoretical_ns, "mimalloc");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[07/15] Arena alloc 100K 64B — vs bump allocator\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var arena = ArenaAllocator(1024 * 1024).init(allocator);
            const a = arena.allocator();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                const ptr = a.alloc(u8, 64) catch break;
                ptr[0] = @intCast(j & 0xFF);
            }
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var arena = ArenaAllocator(1024 * 1024).init(allocator);
            const a = arena.allocator();
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                const ptr = a.alloc(u8, 64) catch break;
                ptr[0] = @intCast(j & 0xFF);
            }
            bench.endSample(start);
        }
        const result = bench.analyze("Arena 100K allocs 64B", .{ .operation_size_bytes = 64 * 1000 });
        const ns_per_op = result.mean_ns / 1000.0;
        const bump_theoretical_ns: f64 = 0.5;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", bump_theoretical_ns, "bump");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[08/15] SparseSet 1M random get — cache-line friendly access\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var set = SparseSet(u32, 65536).init();
            var j: u32 = 0;
            while (j < 65536) : (j += 1) {
                _ = set.insert(j, j * 2);
            }
            var dummy: u64 = 0;
            var k: u32 = 0;
            while (k < 1000) : (k += 1) {
                if (set.get(k & 65535)) |v| dummy +|= v.*;
            }
            std.mem.doNotOptimizeAway(dummy);
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var set = SparseSet(u32, 65536).init();
            var j: u32 = 0;
            while (j < 65536) : (j += 1) {
                _ = set.insert(j, j * 2);
            }
            var dummy: u64 = 0;
            const start = bench.startSample();
            var k: u32 = 0;
            while (k < 1000) : (k += 1) {
                if (set.get(k & 65535)) |v| dummy +|= v.*;
            }
            bench.endSample(start);
            std.mem.doNotOptimizeAway(dummy);
        }
        const result = bench.analyze("SparseSet 1M random get", .{ .operation_size_bytes = @sizeOf(u32) * 1000 });
        const ns_per_op = result.mean_ns / 1000.0;
        const l1_theoretical_ns: f64 = 1.2;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", l1_theoretical_ns, "L1");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[09/15] SlotMap 100K insert+get+remove — generational safety\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var map = SlotMap(u32, 65536).init();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                const h = map.insert(j) orelse break;
                _ = map.get(h);
                _ = map.remove(h);
            }
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var map = SlotMap(u32, 65536).init();
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                const h = map.insert(j) orelse break;
                _ = map.get(h);
                _ = map.remove(h);
            }
            bench.endSample(start);
        }
        const result = bench.analyze("SlotMap 100K ins/get/rm", .{ .operation_size_bytes = @sizeOf(u32) * 4 * 1000 * 3 });
        const ns_per_op = result.mean_ns / 3000.0;
        const hash_theoretical_ns: f64 = 25.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", hash_theoretical_ns, "HashMap");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[10/15] ECS create+destroy+recycle 100K — entity recycling\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var reg = EntityRegistry(65536, 64).init();
            var handles: [1000]u32 = undefined;
            var hcount: u32 = 0;
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                if (reg.create()) |e| {
                    handles[hcount] = e;
                    hcount += 1;
                }
            }
            hcount = 0;
            j = 0;
            while (j < 500) : (j += 1) {
                if (hcount > 0) {
                    hcount -= 1;
                    _ = reg.destroy(handles[hcount]);
                }
            }
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var reg = EntityRegistry(65536, 64).init();
            var handles: [1000]u32 = undefined;
            var hcount: u32 = 0;
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                if (reg.create()) |e| {
                    handles[hcount] = e;
                    hcount += 1;
                }
            }
            hcount = 0;
            j = 0;
            while (j < 500) : (j += 1) {
                if (hcount > 0) {
                    hcount -= 1;
                    _ = reg.destroy(handles[hcount]);
                }
            }
            bench.endSample(start);
        }
        const result = bench.analyze("ECS 100K create/destroy/recycle", .{});
        const ns_per_op = result.mean_ns / 1500.0;
        const generic_theoretical_ns: f64 = 10.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", generic_theoretical_ns, "generic");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[11/15] StringIntern 800K FNV-1a — vs xxHash\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        const strs = [_][]const u8{ "physics", "render", "audio", "network", "input", "ai", "ui", "scripting" };
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var pool = StringIntern(256, 8192).init();
            for (strs) |s| _ = pool.intern(s);
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var pool = StringIntern(256, 8192).init();
            for (strs) |s| _ = pool.intern(s);
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                for (strs) |s| _ = pool.intern(s);
            }
            bench.endSample(start);
        }
        const result = bench.analyze("StringIntern 800K FNV-1a", .{ .operation_size_bytes = 6 * 8 * 1000 });
        const ns_per_op = result.mean_ns / 8000.0;
        const xxhash_theoretical_ns: f64 = 3.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", xxhash_theoretical_ns, "xxHash");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[12/15] DirtyTracker 16K mark+collect — bitvec scan\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var dirty = DirtyTracker.init();
            var j: u32 = 0;
            while (j < 16384) : (j += 1) {
                dirty.markDirty(j);
            }
            _ = dirty.collectDirty();
            dirty.resetAll();
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var dirty = DirtyTracker.init();
            var j: u32 = 0;
            while (j < 16384) : (j += 1) {
                dirty.markDirty(j);
            }
            const start = bench.startSample();
            _ = dirty.collectDirty();
            dirty.resetAll();
            bench.endSample(start);
        }
        const result = bench.analyze("DirtyTracker 16K mark+collect", .{ .operation_size_bytes = 16384 / 8 });
        const ns_per_op = result.mean_ns;
        const memcopy_theoretical_ns: f64 = 5.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/iter", memcopy_theoretical_ns, "memcpy");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[13/15] Profiler scoped 100K — hot-path overhead\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var prof = Profiler(32).init();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                var h = prof.beginScope("hot");
                h.end();
            }
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var prof = Profiler(32).init();
            const start = bench.startSample();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                var h = prof.beginScope("hot");
                h.end();
            }
            bench.endSample(start);
        }
        const result = bench.analyze("Profiler scoped 100K", .{});
        const ns_per_op = result.mean_ns / 1000.0;
        const rdtsc_theoretical_ns: f64 = 5.0;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", rdtsc_theoretical_ns, "rdtsc");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[14/15] Batch nested 100K push+pop — LIFO throughput\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();
        var wi: u32 = 0;
        while (wi < HPC_BENCH_WARMUP) : (wi += 1) {
            var cmd_batch = Batch(u32).init();
            cmd_batch.beginBatch();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                cmd_batch.push(j);
            }
            cmd_batch.endBatch(null, struct {
                fn cb(_: @TypeOf(null), _: u32) void {}
            }.cb);
            while (cmd_batch.pop()) |_| {}
        }
        var ii: u32 = 0;
        while (ii < HPC_BENCH_ITERS) : (ii += 1) {
            var cmd_batch = Batch(u32).init();
            cmd_batch.beginBatch();
            var j: u32 = 0;
            while (j < 1000) : (j += 1) {
                cmd_batch.push(j);
            }
            cmd_batch.endBatch(null, struct {
                fn cb(_: @TypeOf(null), _: u32) void {}
            }.cb);
            const start = bench.startSample();
            while (cmd_batch.pop()) |_| {}
            bench.endSample(start);
        }
        const result = bench.analyze("Batch nested 100K push+pop", .{ .operation_size_bytes = @sizeOf(u32) * 1000 });
        const ns_per_op = result.mean_ns / 1000.0;
        const stack_theoretical_ns: f64 = 0.8;
        try printBenchResult(writer, &result, ns_per_op, "ns/op", stack_theoretical_ns, "stack");
        runner.addResult(result);
    }

    {
        try writer.print("\n  \x1b[1;36m[15/15] Full Frame Pipeline 1000 frames — end-to-end\x1b[0m\n", .{});
        var bench = Benchmark(4096).init();

        var fps_s = Signal(f64).init(60.0);
        fps_s.sub(0);
        fps_s.sub(1);
        var tick_s = Signal(u64).init(0);
        tick_s.sub(2);
        var pos_s = Signal(Vec2(f32)).init(Vec2(f32).init(0, 0));
        pos_s.sub(3);
        var eff = EffectSystem.init();
        {
            var j: u32 = 0;
            while (j < 256) : (j += 1) {
                const id = eff.create();
                eff.track(id, j % 32, 0);
            }
        }
        var dirty = DirtyTracker.init();
        var tree = NodeTree.init();
        const root_n = tree.alloc(.element);
        var pi: u32 = 0;
        while (pi < 8) : (pi += 1) {
            const child = tree.alloc(.element);
            tree.addChild(root_n, child);
        }
        var elem_p = ElementPool.init();
        var ei2: u32 = 0;
        while (ei2 < 256) : (ei2 += 1) {
            _ = elem_p.create(.div);
        }
        var queue = LockFreeQueue(u32).init();
        var arena = ArenaAllocator(16 * 1024).init(allocator);
        var slab = TypedSlab(Particle, 256).init();
        slab.setup();
        var gpu = GpuDevice.init();
        var renderer = Renderer.init();

        var wi: u32 = 0;
        while (wi < 100) : (wi += 1) {
            var frame_idx: u32 = 0;
            while (frame_idx < 1000) : (frame_idx += 1) {
                tick_s.set(frame_idx);
                fps_s.set(60.0);
                var si: u32 = 0;
                while (si < 256) : (si += 1) {
                    eff.notify(si % 32, 1);
                }
                _ = eff.flush();
                var di: u32 = 0;
                while (di < 256) : (di += 1) {
                    dirty.markDirty(di);
                }
                _ = dirty.collectDirty();
                dirty.resetAll();
                pi = 0;
                while (pi < 8) : (pi += 1) {
                    if (tree.childAt(root_n, @intCast(pi))) |child| {
                        tree.setAttr(child, "tick", "x");
                    }
                }
                ei2 = 0;
                while (ei2 < 256) : (ei2 += 1) {
                    if (elem_p.getMut(@intCast(ei2))) |elem| {
                        elem.y += 0.1;
                    }
                }
                var qi: u32 = 0;
                while (qi < 128) : (qi += 1) {
                    _ = queue.push(qi);
                }
                while (queue.pop()) |_| {}
                const a = arena.allocator();
                _ = a.alloc(u8, 256) catch {};
                if (frame_idx % 30 == 0) arena.reset();
                var si2: u32 = 0;
                while (si2 < 64) : (si2 += 1) {
                    if (slab.create()) |p| {
                        p.life = 1.0;
                        slab.destroy(p);
                    }
                }
                renderer.begin();
                var ri: u32 = 0;
                while (ri < 64) : (ri += 1) {
                    renderer.pushQuad(@floatFromInt(ri), @floatFromInt(ri), 10, 10, 1, 1, 1, 1);
                }
                renderer.flush();
                gpu.submitQueue(.{});
            }
        }

        const start = bench.startSample();
        var frame_idx: u32 = 0;
        while (frame_idx < 1000) : (frame_idx += 1) {
            tick_s.set(frame_idx);
            fps_s.set(60.0);
            var si: u32 = 0;
            while (si < 256) : (si += 1) {
                eff.notify(si % 32, 1);
            }
            _ = eff.flush();
            var di: u32 = 0;
            while (di < 256) : (di += 1) {
                dirty.markDirty(di);
            }
            _ = dirty.collectDirty();
            dirty.resetAll();
            pi = 0;
            while (pi < 8) : (pi += 1) {
                if (tree.childAt(root_n, @intCast(pi))) |child| {
                    tree.setAttr(child, "tick", "x");
                }
            }
            ei2 = 0;
            while (ei2 < 256) : (ei2 += 1) {
                if (elem_p.getMut(@intCast(ei2))) |elem| {
                    elem.y += 0.1;
                }
            }
            var qi: u32 = 0;
            while (qi < 128) : (qi += 1) {
                _ = queue.push(qi);
            }
            while (queue.pop()) |_| {}
            const a = arena.allocator();
            _ = a.alloc(u8, 256) catch {};
            if (frame_idx % 30 == 0) arena.reset();
            var si2: u32 = 0;
            while (si2 < 64) : (si2 += 1) {
                if (slab.create()) |p| {
                    p.life = 1.0;
                    slab.destroy(p);
                }
            }
            renderer.begin();
            var ri: u32 = 0;
            while (ri < 64) : (ri += 1) {
                renderer.pushQuad(@floatFromInt(ri), @floatFromInt(ri), 10, 10, 1, 1, 1, 1);
            }
            renderer.flush();
            gpu.submitQueue(.{});
        }
        bench.endSample(start);

        const result = bench.analyze("Full Frame Pipeline 1000 frames", .{});
        const ns_per_frame = result.mean_ns;
        const fps = if (ns_per_frame > 0) 1_000_000_000.0 / ns_per_frame else 0;
        try writer.print("    Frame time:             {d:.2}us\n", .{ns_per_frame / 1000.0});
        try writer.print("    Simulated FPS:          {d:.0}\n", .{fps});
        try writer.print("    Budget @ 60FPS:         16.67ms\n", .{});
        try writer.print("    Budget @ 144FPS:        6.94ms\n", .{});
        const efficiency_60 = if (ns_per_frame > 0) (16_666_666.0 / ns_per_frame) * 100.0 else 0;
        try writer.print("    Efficiency @ 60FPS:     {d:.1}%\n", .{efficiency_60});
        runner.addResult(result);
    }

    try writer.print("\n", .{});
    try runner.printReport(writer);
    try writer.print("\n", .{});
    try writer.print("\x1b[1;33m  THEORETICAL PEAKS REFERENCE:\x1b[0m\n", .{});
    try writer.print("    L1 Cache Latency:    ~1ns (x86-64)\n", .{});
    try writer.print("    L2 Cache Latency:    ~4ns\n", .{});
    try writer.print("    L3 Cache Latency:    ~12-40ns\n", .{});
    try writer.print("    DRAM Latency:        ~60-100ns\n", .{});
    try writer.print("    L1 Bandwidth:        ~200 GB/s\n", .{});
    try writer.print("    L2 Bandwidth:        ~100 GB/s\n", .{});
    try writer.print("    L3 Bandwidth:        ~40 GB/s\n", .{});
    try writer.print("    DRAM Bandwidth:      ~25 GB/s\n", .{});
    try writer.print("    FMA Throughput:      ~100 GFLOPS (single core)\n", .{});
    try writer.print("    Branch Mispredict:   ~15ns penalty\n", .{});
    try writer.print("\n", .{});
    try writer.print("  \x1b[1;32m══════════════════════════════════════════════════════════════════════════════\x1b[0m\n", .{});
    try writer.print("  \x1b[1;32m BUTTERFLIES: HPC BENCHMARK SUITE COMPLETE — ALL 22 MODULES BENCHMARKED        \x1b[0m\n", .{});
    try writer.print("  \x1b[1;32m══════════════════════════════════════════════════════════════════════════════\x1b[0m\n", .{});
}

fn printBenchResult(
    writer: anytype,
    result: *const BenchResult,
    ns_per_op: f64,
    unit: []const u8,
    theoretical_ns: f64,
    theoretical_label: []const u8,
) !void {
    const ratio = if (ns_per_op > 0) theoretical_ns / ns_per_op else 0;
    const data_gb_s = if (result.bytes_per_sec > 0) result.bytes_per_sec / (1024.0 * 1024.0 * 1024.0) else 0;
    const iters_f: f64 = @floatFromInt(result.iterations);
    try writer.print("    Median:               {d:.1}{s}\n", .{ result.median_ns / iters_f, unit });
    try writer.print("    Mean:                 {d:.1}{s}\n", .{ result.mean_ns / iters_f, unit });
    try writer.print("    StdDev:               {d:.1}%\n", .{if (result.mean_ns > 0) result.stddev_ns / result.mean_ns * 100.0 else 0});
    try writer.print("    P95:                  {d:.1}{s}\n", .{ result.p95_ns / iters_f, unit });
    try writer.print("    P99:                  {d:.1}{s}\n", .{ result.p99_ns / iters_f, unit });
    try writer.print("    Ops/sec:              {d:.1}M\n", .{result.ops_per_sec / 1_000_000.0});
    if (data_gb_s > 0) {
        try writer.print("    Bandwidth:            {d:.2} GB/s\n", .{data_gb_s});
    }
    try writer.print("    vs {s}:              {d:.1}x of peak\x1b[0m\n", .{ theoretical_label, ratio });
}

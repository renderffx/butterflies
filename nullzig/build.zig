const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // ── Static Library ──────────────────────────────────────────────────
    const lib = b.addStaticLibrary(.{
        .name = "butterflies",
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    lib.linkSystemLibrary("c");
    b.installArtifact(lib);

    // ── Native Executable ───────────────────────────────────────────────
    const exe = b.addExecutable(.{
        .name = "butterflies",
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_cmd.addArgs(args);
    const run_step = b.step("run", "Run butterflies benchmark");
    run_step.dependOn(&run_cmd.step);

    // ── Unit + Integration Tests ────────────────────────────────────────
    const unit_tests = b.addTest(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = optimize,
    });
    const run_unit_tests = b.addRunArtifact(unit_tests);
    const test_step = b.step("test", "Run all unit + integration tests");
    test_step.dependOn(&run_unit_tests.step);

    // ── WASM32-WASI Library ─────────────────────────────────────────────
    const wasm_target = b.resolveTargetQuery(.{ .cpu_arch = .wasm32, .os_tag = .wasi });
    const wasm_lib = b.addStaticLibrary(.{
        .name = "butterflies-wasm",
        .root_source_file = b.path("src/root.zig"),
        .target = wasm_target,
        .optimize = .ReleaseFast,
    });
    b.installArtifact(wasm_lib);
    const wasm_step = b.step("wasm", "Build WASM target (wasm32-wasi)");
    wasm_step.dependOn(&wasm_lib.step);

    // ── WASM Browser Module (Production) ────────────────────────────────
    const wasm_exports = &[_][]const u8{
        "--export=nz_init",                     "--export=nz_tick",
        "--export=nz_set_canvas_size",          "--export=nz_set_mouse",
        "--export=nz_get_vertex_buffer_ptr",    "--export=nz_get_index_buffer_ptr",
        "--export=nz_get_frame_count",          "--export=nz_get_renderer_vertex_count",
        "--export=nz_get_renderer_index_count", "--export=nz_get_renderer_cmd_count",
        "--export=nz_get_element_count",        "--export=nz_get_node_count",
        "--export=nz_get_style_count",          "--export=nz_get_render_cmd_count",
        "--export=nz_push_event",               "--export=nz_pop_command_type",
        "--export=nz_get_bridge_cmd_count",     "--export=nz_get_total_commands",
        "--export=nz_get_total_signal_updates", "--export=nz_get_total_effects_fired",
        "--export=nz_get_fps",                  "--export=nz_create_signal",
        "--export=nz_set_signal",               "--export=nz_get_signal",
        "--export=nz_get_signal_count",         "--export=nz_get_signal_version",
        "--export=nz_create_node",              "--export=nz_add_child",
        "--export=nz_set_node_text",            "--export=nz_set_node_style_bg",
        "--export=nz_set_node_style_size",      "--export=nz_set_node_style_radius",
        "--export=nz_set_node_visible",         "--export=nz_get_batch_depth",
        "--export=nz_get_profiler_scope_count", "--export=nz_push_event_ex",
        "--export=nz_get_hover_entity",         "--export=nz_get_focus_entity",
        "--export=nz_get_selected_card",        "--export=nz_get_active_tab",
    };
    var wasm_cmd_buf: [10 + wasm_exports.len][]const u8 = undefined;
    wasm_cmd_buf[0] = b.graph.zig_exe;
    wasm_cmd_buf[1] = "build-exe";
    wasm_cmd_buf[2] = "src/wasm_entry.zig";
    wasm_cmd_buf[3] = "-target";
    wasm_cmd_buf[4] = "wasm32-freestanding";
    wasm_cmd_buf[5] = "-fno-entry";
    wasm_cmd_buf[6] = "-OReleaseSmall";
    wasm_cmd_buf[7] = "-femit-bin=zig-out/wasm/butterflies-browser.wasm";
    wasm_cmd_buf[8] = "--export-memory";
    wasm_cmd_buf[9] = "--no-gc-sections";
    for (wasm_exports, 0..) |exp, i| wasm_cmd_buf[10 + i] = exp;
    const wasm_browser_cmd = b.addSystemCommand(&wasm_cmd_buf);
    wasm_browser_cmd.setCwd(b.path("."));
    const wasm_browser_step = b.step("wasm-browser", "Build WASM browser module (wasm32-freestanding, ReleaseSmall)");
    wasm_browser_step.dependOn(&wasm_browser_cmd.step);

    // ── WASM Browser Dev (Debug) ────────────────────────────────────────
    var wasm_dev_cmd_buf: [10 + wasm_exports.len][]const u8 = undefined;
    wasm_dev_cmd_buf[0] = b.graph.zig_exe;
    wasm_dev_cmd_buf[1] = "build-exe";
    wasm_dev_cmd_buf[2] = "src/wasm_entry.zig";
    wasm_dev_cmd_buf[3] = "-target";
    wasm_dev_cmd_buf[4] = "wasm32-freestanding";
    wasm_dev_cmd_buf[5] = "-fno-entry";
    wasm_dev_cmd_buf[6] = "-ODebug";
    wasm_dev_cmd_buf[7] = "-femit-bin=zig-out/wasm/butterflies-browser.wasm";
    wasm_dev_cmd_buf[8] = "--export-memory";
    wasm_dev_cmd_buf[9] = "--no-gc-sections";
    for (wasm_exports, 0..) |exp, i| wasm_dev_cmd_buf[10 + i] = exp;
    const wasm_dev_cmd = b.addSystemCommand(&wasm_dev_cmd_buf);
    wasm_dev_cmd.setCwd(b.path("."));
    const wasm_dev_step = b.step("wasm-dev", "Build WASM browser module (Debug, fast iteration)");
    wasm_dev_step.dependOn(&wasm_dev_cmd.step);

    // ── Release Native Library ──────────────────────────────────────────
    const release_lib = b.addStaticLibrary(.{
        .name = "butterflies-release",
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    b.installArtifact(release_lib);
    const release_step = b.step("release", "Build ReleaseFast native library");
    release_step.dependOn(&release_lib.step);

    // ── ReleaseFast Tests ───────────────────────────────────────────────
    const release_tests = b.addTest(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    const run_release_tests = b.addRunArtifact(release_tests);
    const perf_test_step = b.step("test-perf", "Run tests in ReleaseFast mode");
    perf_test_step.dependOn(&run_release_tests.step);

    // ── ReleaseSafe Executable ──────────────────────────────────────────
    const safe_exe = b.addExecutable(.{
        .name = "butterflies-safe",
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = .ReleaseSafe,
    });
    b.installArtifact(safe_exe);
    const safe_step = b.step("release-safe", "Build ReleaseSafe native executable");
    safe_step.dependOn(&safe_exe.step);

    // ── ReleaseSafe Tests ───────────────────────────────────────────────
    const safe_tests = b.addTest(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = .ReleaseSafe,
    });
    const run_safe_tests = b.addRunArtifact(safe_tests);
    const safe_test_step = b.step("test-safe", "Run tests in ReleaseSafe mode");
    safe_test_step.dependOn(&run_safe_tests.step);

    // ── ReleaseSmall Executable ─────────────────────────────────────────
    const small_exe = b.addExecutable(.{
        .name = "butterflies-small",
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = .ReleaseSmall,
    });
    b.installArtifact(small_exe);
    const small_step = b.step("release-small", "Build ReleaseSmall native executable");
    small_step.dependOn(&small_exe.step);

    // ── Benchmark ───────────────────────────────────────────────────────
    const bench_step = b.step("bench", "Run benchmark (ReleaseFast)");
    const bench_exe = b.addExecutable(.{
        .name = "butterflies-bench",
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    b.installArtifact(bench_exe);
    const run_bench = b.addRunArtifact(bench_exe);
    run_bench.step.dependOn(b.getInstallStep());
    bench_step.dependOn(&run_bench.step);
}

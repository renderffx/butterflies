// @ts-check
const { test, expect } = require('@playwright/test');

const WASM_PATH = '../zig-out/wasm/butterflies-browser.wasm';
const PAGE_URL = 'http://localhost:8765/web/index.html';

test.describe('Full Architecture Integration', () => {
  test('complete pipeline: WASM -> Signal -> Effect -> Layout -> Render -> GPU', async ({
    page,
  }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    const result = await page.evaluate(async (wasmPath) => {
      const response = await fetch(wasmPath);
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      // Create signals that drive the UI
      const colorSignal = mod.nz_create_signal(128.0);
      const sizeSignal = mod.nz_create_signal(100.0);
      const opacitySignal = mod.nz_create_signal(1.0);

      // Create node tree
      const root = mod.nz_create_node(0);
      const sidebar = mod.nz_create_node(1);
      const content = mod.nz_create_node(1);
      mod.nz_add_child(root, sidebar);
      mod.nz_add_child(root, content);

      for (let i = 0; i < 5; i++) {
        const navItem = mod.nz_create_node(1);
        mod.nz_add_child(sidebar, navItem);
        mod.nz_set_node_text(navItem, 'Nav ' + i);
        mod.nz_set_node_style_bg(navItem, 40, 44, 60, 255);
      }

      // Simulate reactive updates
      for (let frame = 0; frame < 100; frame++) {
        mod.nz_set_signal(colorSignal, Math.sin(frame * 0.1) * 127 + 128);
        mod.nz_set_signal(sizeSignal, 100 + Math.sin(frame * 0.05) * 50);
        mod.nz_set_signal(opacitySignal, 0.5 + Math.sin(frame * 0.02) * 0.5);
        mod.nz_tick(16.667);
      }

      return {
        frames: mod.nz_get_frame_count(),
        signals: mod.nz_get_signal_count(),
        nodes: mod.nz_get_node_count(),
        elements: mod.nz_get_element_count(),
        vertices: mod.nz_get_renderer_vertex_count(),
        indices: mod.nz_get_renderer_index_count(),
        cmds: mod.nz_get_renderer_cmd_count(),
        effects: mod.nz_get_total_effects_fired(),
        signalUpdates: mod.nz_get_total_signal_updates(),
        totalCmds: mod.nz_get_total_commands(),
      };
    }, WASM_PATH);

    expect(errors).toEqual([]);
    expect(result.frames).toBe(100);
    expect(result.signals).toBeGreaterThanOrEqual(3);
    expect(result.nodes).toBeGreaterThan(0);
    expect(result.elements).toBeGreaterThan(0);
    expect(result.vertices).toBeGreaterThan(0);
    expect(result.indices).toBeGreaterThan(0);
    expect(result.cmds).toBeGreaterThan(0);
  });

  test('event-driven UI update cycle', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    const result = await page.evaluate(async (wasmPath) => {
      const response = await fetch(wasmPath);
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const btnId = mod.nz_create_signal(0);

      for (let frame = 0; frame < 50; frame++) {
        if (frame % 10 === 0) {
          mod.nz_push_event(0, 1, 100, 200);
        }
        mod.nz_tick(16.667);
      }

      const currentVal = mod.nz_get_signal(btnId);
      const bridgeCmds = mod.nz_get_bridge_cmd_count();
      const totalCmds = mod.nz_get_total_commands();

      return {
        frames: mod.nz_get_frame_count(),
        bridgeCmds,
        totalCmds,
        ok: totalCmds > 0,
      };
    }, WASM_PATH);

    expect(errors).toEqual([]);
    expect(result.ok).toBe(true);
  });

  test('full render tree with nested components', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    const result = await page.evaluate(async (wasmPath) => {
      const response = await fetch(wasmPath);
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      mod.nz_set_canvas_size(1920, 1080);

      const root = mod.nz_create_node(0);
      mod.nz_set_node_style_bg(root, 20, 22, 30, 255);

      const sidebar = mod.nz_create_node(1);
      mod.nz_set_node_style_size(sidebar, 240, 1080);
      mod.nz_set_node_style_bg(sidebar, 25, 27, 38, 255);
      mod.nz_add_child(root, sidebar);

      for (let i = 0; i < 8; i++) {
        const nav = mod.nz_create_node(1);
        mod.nz_set_node_style_size(nav, 220, 36);
        mod.nz_set_node_style_bg(nav, 35, 39, 52, 255);
        mod.nz_set_node_style_radius(nav, 6);
        mod.nz_add_child(sidebar, nav);
        mod.nz_set_node_text(nav, 'Navigation ' + i);
      }

      const content = mod.nz_create_node(1);
      mod.nz_set_node_style_size(content, 1680, 1080);
      mod.nz_set_node_style_bg(content, 30, 30, 40, 255);
      mod.nz_add_child(root, content);

      for (let i = 0; i < 12; i++) {
        const card = mod.nz_create_node(1);
        mod.nz_set_node_style_size(card, 200, 150);
        mod.nz_set_node_style_bg(card, 40 + i * 10, 50, 80, 255);
        mod.nz_set_node_style_radius(card, 8);
        mod.nz_add_child(content, card);
      }

      for (let frame = 0; frame < 60; frame++) {
        mod.nz_tick(16.667);
      }

      return {
        frames: mod.nz_get_frame_count(),
        nodes: mod.nz_get_node_count(),
        vertices: mod.nz_get_renderer_vertex_count(),
        indices: mod.nz_get_renderer_index_count(),
        cmds: mod.nz_get_renderer_cmd_count(),
        renderCmds: mod.nz_get_render_cmd_count(),
      };
    }, WASM_PATH);

    expect(errors).toEqual([]);
    expect(result.frames).toBe(60);
    expect(result.vertices).toBeGreaterThan(0);
    expect(result.indices).toBeGreaterThan(0);
    expect(result.cmds).toBeGreaterThan(0);
  });

  test('dynamic UI create/destroy/update over time', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    const result = await page.evaluate(async (wasmPath) => {
      const response = await fetch(wasmPath);
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const signals = [];
      for (let i = 0; i < 50; i++) {
        signals.push(mod.nz_create_signal(i));
      }

      for (let frame = 0; frame < 200; frame++) {
        if (frame % 20 === 0) {
          mod.nz_create_node(frame % 5);
        }
        for (let s = 0; s < signals.length; s++) {
          if (signals[s] !== 0xffffffff) {
            mod.nz_set_signal(signals[s], frame + s);
          }
        }
        mod.nz_set_mouse(Math.random() * 1920, Math.random() * 1080);
        mod.nz_tick(16.667);
      }

      return {
        frames: mod.nz_get_frame_count(),
        nodes: mod.nz_get_node_count(),
        signals: mod.nz_get_signal_count(),
      };
    }, WASM_PATH);

    expect(errors).toEqual([]);
    expect(result.frames).toBe(200);
  });

  test('profiler + benchmark + frame scheduler integration', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    const result = await page.evaluate(async (wasmPath) => {
      const response = await fetch(wasmPath);
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      for (let i = 0; i < 100; i++) {
        mod.nz_tick(16.667);
      }

      return {
        frames: mod.nz_get_frame_count(),
        profilerScopes: mod.nz_get_profiler_scope_count(),
        fps: mod.nz_get_fps(),
        batchDepth: mod.nz_get_batch_depth(),
      };
    }, WASM_PATH);

    expect(errors).toEqual([]);
    expect(result.frames).toBe(100);
    expect(result.batchDepth).toBe(0);
  });
});

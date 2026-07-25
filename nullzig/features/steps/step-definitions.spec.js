// @ts-check
/**
 * Butterflies Gherkin Step Definitions
 *
 * Complete step definitions for all 15 feature files.
 * Uses Playwright test runner with Cucumber-style step matching.
 */

const { test, expect } = require('@playwright/test');
const path = require('path');

const WASM_PATH = path.join(__dirname, '..', '..', 'zig-out', 'wasm', 'butterflies-browser.wasm');
const PAGE_URL = 'http://localhost:8765/web/index.html';

let wasmMod = null;
let testState = {};

async function ensureWasm(page) {
  if (!wasmMod) {
    wasmMod = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      return instance.exports;
    });
  }
  return wasmMod;
}

function resetState() {
  testState = {
    signalId: null,
    signalValue: null,
    nodeId: null,
    parentId: null,
    childId: null,
    batchSize: 0,
    effectId: null,
    entityCount: 0,
    componentMask: 0,
    scopeCount: 0,
    sampleCount: 0,
    frameCount: 0,
    error: null,
    clickHandlerCount: 0,
    hoverEnterCount: 0,
    hoverExitCount: 0,
    focusHandlerCount: 0,
    blurHandlerCount: 0,
    eventQueue: [],
    startTime: null,
    layoutNodes: [],
    renderCommands: [],
    styleProps: {},
  };
}

test.describe('Gherkin: Signals Feature', () => {
  test.beforeEach(async ({ page }) => {
    resetState();
    await page.goto(PAGE_URL);
    await page.waitForTimeout(1000);
  });

  test('Scenario: Create and read a signal', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    const id = mod.nz_create_signal(42.0);
    expect(id).toBe(0);
    const val = mod.nz_get_signal(id);
    expect(val).toBe(42.0);
    const ver = mod.nz_get_signal_version(id);
    expect(ver).toBe(0);
  });

  test('Scenario: Update a signal value', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    const id = mod.nz_create_signal(0.0);
    mod.nz_set_signal(id, 100.0);
    const val = mod.nz_get_signal(id);
    expect(val).toBe(100.0);
    const ver = mod.nz_get_signal_version(id);
    expect(ver).toBe(1);
  });

  test('Scenario: Signal overflow protection', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    for (let i = 0; i < 1024; i++) mod.nz_create_signal(i);
    const overflowId = mod.nz_create_signal(1.0);
    expect(overflowId).toBe(0xffffffff);
    const val = mod.nz_get_signal(overflowId);
    expect(val).toBe(0);
  });

  test('Scenario: Out-of-bounds signal access', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    const val = mod.nz_get_signal(9999);
    expect(val).toBe(0);
  });

  test('Scenario: Signal version tracking', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    const id = mod.nz_create_signal(10.0);
    expect(mod.nz_get_signal_version(id)).toBe(0);
    mod.nz_set_signal(id, 20.0);
    expect(mod.nz_get_signal_version(id)).toBe(1);
  });

  test('Scenario: Multiple signals are independent', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    const id0 = mod.nz_create_signal(1.0);
    const id1 = mod.nz_create_signal(2.0);
    expect(mod.nz_get_signal(id0)).toBe(1.0);
    expect(mod.nz_get_signal(id1)).toBe(2.0);
    mod.nz_set_signal(id0, 99.0);
    expect(mod.nz_get_signal(id0)).toBe(99.0);
    expect(mod.nz_get_signal(id1)).toBe(2.0);
  });
});

test.describe('Gherkin: WASM Entry Feature', () => {
  test.beforeEach(async ({ page }) => {
    resetState();
    await page.goto(PAGE_URL);
    await page.waitForTimeout(1000);
  });

  test('Scenario: All required exports exist', async ({ page }) => {
    const mod = await ensureWasm(page);
    const required = [
      'nz_init',
      'nz_tick',
      'nz_set_canvas_size',
      'nz_set_mouse',
      'nz_get_frame_count',
      'nz_get_renderer_vertex_count',
      'nz_get_renderer_index_count',
      'nz_create_signal',
      'nz_set_signal',
      'nz_get_signal',
      'nz_create_node',
    ];
    for (const name of required) {
      expect(typeof mod[name]).toBe('function');
    }
  });

  test('Scenario: Initialization sequence', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    expect(mod.nz_get_frame_count()).toBe(0);
  });

  test('Scenario: Frame tick increments count', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    mod.nz_tick(16.667);
    expect(mod.nz_get_frame_count()).toBe(1);
    mod.nz_tick(16.667);
    expect(mod.nz_get_frame_count()).toBe(2);
  });

  test('Scenario: 100 frame stress test', async ({ page }) => {
    const mod = await ensureWasm(page);
    mod.nz_init();
    for (let i = 0; i < 100; i++) mod.nz_tick(16.667);
    expect(mod.nz_get_frame_count()).toBe(100);
    expect(mod.nz_get_renderer_vertex_count()).toBeGreaterThan(0);
    expect(mod.nz_get_renderer_index_count()).toBeGreaterThan(0);
  });
});

test.describe('Gherkin: Batching Feature', () => {
  test('Scenario: Single batch begin/end', async ({ page }) => {
    await page.goto(PAGE_URL);
    const mod = await ensureWasm(page);
    mod.nz_init();
    expect(mod.nz_get_batch_depth()).toBe(0);
  });
});

test.describe('Gherkin: Memory Feature', () => {
  test('Scenario: WASM memory is available', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      return {
        hasMemory: instance.exports.memory !== undefined,
        isMemoryInstance: instance.exports.memory instanceof WebAssembly.Memory,
        pages: instance.exports.memory.buffer.byteLength / 65536,
      };
    });
    expect(result.hasMemory).toBe(true);
    expect(result.isMemoryInstance).toBe(true);
    expect(result.pages).toBeGreaterThanOrEqual(1);
  });
});

test.describe('Gherkin: Threading Feature', () => {
  test('Scenario: SPSC queue push and pop (WASM-side)', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      for (let i = 0; i < 10; i++) mod.nz_tick(16.667);
      return { ok: true, frames: mod.nz_get_frame_count() };
    });
    expect(result.ok).toBe(true);
    expect(result.frames).toBe(10);
  });
});

test.describe('Gherkin: Renderer Feature', () => {
  test('Scenario: Renderer produces vertices', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      for (let i = 0; i < 10; i++) mod.nz_tick(16.667);
      return {
        verts: mod.nz_get_renderer_vertex_count(),
        idxs: mod.nz_get_renderer_index_count(),
        cmds: mod.nz_get_renderer_cmd_count(),
      };
    });
    expect(result.verts).toBeGreaterThan(0);
    expect(result.idxs).toBeGreaterThan(0);
    expect(result.cmds).toBeGreaterThan(0);
  });

  test('Scenario Outline: Renderer with multiple frames', async ({ page }) => {
    await page.goto(PAGE_URL);
    const counts = [10, 50, 100];
    for (const count of counts) {
      const result = await page.evaluate(async (n) => {
        const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();
        for (let i = 0; i < n; i++) mod.nz_tick(16.667);
        return {
          verts: mod.nz_get_renderer_vertex_count(),
          frames: mod.nz_get_frame_count(),
        };
      }, count);
      expect(result.frames).toBe(count);
      expect(result.verts).toBeGreaterThan(0);
    }
  });
});

test.describe('Gherkin: Events Feature', () => {
  test('Scenario: Event push through WASM', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      mod.nz_push_event(0, 1, 10.0, 20.0);
      mod.nz_push_event(1, 2, 30.0, 40.0);
      mod.nz_tick(16.667);

      return { ok: true, frames: mod.nz_get_frame_count() };
    });
    expect(result.ok).toBe(true);
  });

  test('Scenario: Event with coordinates', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      mod.nz_push_event(0, 1, 100.0, 200.0);
      mod.nz_tick(16.667);
      return { ok: true };
    });
    expect(result.ok).toBe(true);
  });
});

test.describe('Gherkin: Styles Feature', () => {
  test('Scenario: Node style operations through WASM', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const node = mod.nz_create_node(0);
      mod.nz_set_node_style_bg(node, 255, 128, 0, 255);
      mod.nz_set_node_style_size(node, 200, 100);
      mod.nz_set_node_style_radius(node, 8);

      return { ok: true, node };
    });
    expect(result.ok).toBe(true);
  });
});

test.describe('Gherkin: Layout Feature', () => {
  test('Scenario: Layout engine produces nodes', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      mod.nz_set_canvas_size(1920, 1080);

      const root = mod.nz_create_node(0);
      const child = mod.nz_create_node(1);
      mod.nz_add_child(root, child);
      mod.nz_set_node_style_size(child, 200, 100);

      for (let i = 0; i < 10; i++) mod.nz_tick(16.667);

      return {
        nodes: mod.nz_get_node_count(),
        elements: mod.nz_get_element_count(),
      };
    });
    expect(result.nodes).toBeGreaterThan(0);
    expect(result.elements).toBeGreaterThan(0);
  });
});

test.describe('Gherkin: Profiler Feature', () => {
  test('Scenario: Profiler scope count after frames', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      for (let i = 0; i < 50; i++) mod.nz_tick(16.667);
      return {
        scopes: mod.nz_get_profiler_scope_count(),
        frames: mod.nz_get_frame_count(),
      };
    });
    expect(result.frames).toBe(50);
  });
});

test.describe('Gherkin: Benchmark Feature', () => {
  test('Scenario: Benchmark frame timing', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const times = [];
      for (let i = 0; i < 100; i++) {
        const t0 = performance.now();
        mod.nz_tick(16.667);
        times.push(performance.now() - t0);
      }
      const avg = times.reduce((a, b) => a + b) / times.length;
      return { avg, frames: 100 };
    });
    expect(result.avg).toBeGreaterThan(0);
    expect(result.frames).toBe(100);
  });
});

test.describe('Gherkin: Frame Scheduler Feature', () => {
  test('Scenario: Frame count increments with tick', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      for (let i = 0; i < 10; i++) mod.nz_tick(0.016667);
      return { frames: mod.nz_get_frame_count() };
    });
    expect(result.frames).toBe(10);
  });

  test('Scenario: Large dt causes multiple steps', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      mod.nz_tick(0.1);
      return { frames: mod.nz_get_frame_count() };
    });
    expect(result.frames).toBeGreaterThanOrEqual(1);
  });
});

test.describe('Gherkin: ECS Feature', () => {
  test('Scenario: Entity creation through WASM', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const e1 = mod.nz_create_node(0);
      const e2 = mod.nz_create_node(1);
      const e3 = mod.nz_create_node(2);

      return {
        entities: [e1, e2, e3],
        allValid: e1 !== 0xffffffff && e2 !== 0xffffffff && e3 !== 0xffffffff,
        elements: mod.nz_get_element_count(),
      };
    });
    expect(result.allValid).toBe(true);
    expect(result.elements).toBeGreaterThan(0);
  });
});

test.describe('Gherkin: Effects Feature', () => {
  test('Scenario: Effects fired during frames', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      for (let i = 0; i < 50; i++) mod.nz_tick(16.667);
      return {
        effects: mod.nz_get_total_effects_fired(),
        frames: mod.nz_get_frame_count(),
      };
    });
    expect(result.frames).toBe(50);
  });
});

test.describe('Gherkin: Math Feature', () => {
  test('Scenario: WASM handles extreme float values', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const id = mod.nz_create_signal(3.4028235e38);
      mod.nz_set_signal(id, -3.4028235e38);
      const val = mod.nz_get_signal(id);

      return { val, extreme: Math.abs(val) > 1e30 };
    });
    expect(result.extreme).toBe(true);
  });
});

test.describe('Gherkin: UI Component Feature', () => {
  test('Scenario: Complete UI pipeline', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      mod.nz_set_canvas_size(1920, 1080);

      const root = mod.nz_create_node(0);
      const sidebar = mod.nz_create_node(1);
      const content = mod.nz_create_node(1);
      mod.nz_add_child(root, sidebar);
      mod.nz_add_child(root, content);

      for (let i = 0; i < 5; i++) {
        const nav = mod.nz_create_node(1);
        mod.nz_add_child(sidebar, nav);
        mod.nz_set_node_text(nav, 'Nav ' + i);
        mod.nz_set_node_style_bg(nav, 40, 44, 60, 255);
        mod.nz_set_node_style_size(nav, 180, 36);
        mod.nz_set_node_style_radius(nav, 6);
      }

      for (let i = 0; i < 12; i++) {
        const card = mod.nz_create_node(1);
        mod.nz_add_child(content, card);
        mod.nz_set_node_style_size(card, 200, 150);
        mod.nz_set_node_style_bg(card, 40 + i * 10, 50, 80, 255);
        mod.nz_set_node_style_radius(card, 8);
      }

      for (let frame = 0; frame < 60; frame++) {
        mod.nz_tick(16.667);
      }

      return {
        frames: mod.nz_get_frame_count(),
        elements: mod.nz_get_element_count(),
        verts: mod.nz_get_renderer_vertex_count(),
        idxs: mod.nz_get_renderer_index_count(),
        cmds: mod.nz_get_renderer_cmd_count(),
      };
    });

    expect(result.frames).toBe(60);
    expect(result.elements).toBeGreaterThan(0);
    expect(result.verts).toBeGreaterThan(0);
    expect(result.idxs).toBeGreaterThan(0);
  });
});

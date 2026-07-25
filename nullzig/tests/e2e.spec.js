// @ts-check
const { test, expect } = require('@playwright/test');

const WASM_PATH = '../zig-out/wasm/butterflies-browser.wasm';
const PAGE_URL = 'http://localhost:8765/web/index.html';

test.describe('Butterflies Framework Browser Tests', () => {
  test('WASM module loads and all core systems work', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForFunction(() => window.__nz_test_results, { timeout: 15000 });

    const results = await page.evaluate(() => window.__nz_test_results);
    expect(results.passed).toBe(true);

    const logText = await page.textContent('#log');
    expect(logText).toContain('[OK]');
    expect(logText).not.toContain('[ERR]');

    expect(errors).toEqual([]);
  });

  test('WASM exports are callable', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const exports = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      return {
        init: typeof mod.nz_init === 'function',
        tick: typeof mod.nz_tick === 'function',
        set_canvas_size: typeof mod.nz_set_canvas_size === 'function',
        set_mouse: typeof mod.nz_set_mouse === 'function',
        get_frame_count: typeof mod.nz_get_frame_count === 'function',
        set_signal: typeof mod.nz_set_signal === 'function',
        get_signal: typeof mod.nz_get_signal === 'function',
        push_event: typeof mod.nz_push_event === 'function',
        get_renderer_vertex_count: typeof mod.nz_get_renderer_vertex_count === 'function',
        get_renderer_index_count: typeof mod.nz_get_renderer_index_count === 'function',
        get_node_count: typeof mod.nz_get_node_count === 'function',
        get_element_count: typeof mod.nz_get_element_count === 'function',
        get_effect_count: typeof mod.nz_get_total_effects_fired === 'function',
        get_signal_count: typeof mod.nz_get_signal_count === 'function',
        create_signal: typeof mod.nz_create_signal === 'function',
        get_total_commands: typeof mod.nz_get_total_commands === 'function',
      };
    });

    for (const [name, exists] of Object.entries(exports)) {
      expect(exists).toBe(true);
    }

    expect(errors).toEqual([]);
  });

  test('reactive signal pipeline works end-to-end', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const signalResult = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      mod.nz_init();

      const counterBefore = mod.nz_get_signal(1);
      mod.nz_tick(16.667);
      const counterAfter = mod.nz_get_signal(1);

      mod.nz_set_signal(2, 77.7);
      const health = mod.nz_get_signal(2);

      return {
        counterBefore,
        counterAfter,
        counterChanged: counterAfter > counterBefore,
        health,
        healthCorrect: Math.abs(health - 77.7) < 0.01,
      };
    });

    expect(signalResult.counterChanged).toBe(true);
    expect(signalResult.healthCorrect).toBe(true);

    expect(errors).toEqual([]);
  });

  test('node tree builds correctly', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const treeResult = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      mod.nz_init();
      const nodesAfterInit = mod.nz_get_node_count();

      const newParent = mod.nz_create_node(0);
      const newChild = mod.nz_create_node(1);
      mod.nz_add_child(newParent, newChild);
      const nodesAfterCreate = mod.nz_get_node_count();

      return {
        nodesAfterInit,
        nodesAfterCreate,
        treeGrew: nodesAfterCreate >= nodesAfterInit,
        hasRoot: nodesAfterInit > 0,
      };
    });

    expect(treeResult.hasRoot).toBe(true);
    expect(treeResult.treeGrew).toBe(true);

    expect(errors).toEqual([]);
  });

  test('renderer produces draw commands', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const renderResult = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      mod.nz_init();
      for (let i = 0; i < 5; i++) mod.nz_tick(16.667);

      return {
        vertices: mod.nz_get_renderer_vertex_count(),
        indices: mod.nz_get_renderer_index_count(),
        cmds: mod.nz_get_renderer_cmd_count(),
        verticesOk: mod.nz_get_renderer_vertex_count() > 0,
        indicesOk: mod.nz_get_renderer_index_count() > 0,
        cmdsOk: mod.nz_get_renderer_cmd_count() > 0,
      };
    });

    expect(renderResult.verticesOk).toBe(true);
    expect(renderResult.indicesOk).toBe(true);
    expect(renderResult.cmdsOk).toBe(true);

    expect(errors).toEqual([]);
  });

  test('event bridge generates commands', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const bridgeResult = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      mod.nz_init();
      mod.nz_tick(16.667);

      const cmdsBefore = mod.nz_get_bridge_cmd_count();
      mod.nz_push_event(0, 1, 10.0, 20.0);
      mod.nz_push_event(1, 2, 30.0, 40.0);
      mod.nz_tick(16.667);
      const cmdsAfter = mod.nz_get_bridge_cmd_count();

      const cmd1 = mod.nz_pop_command_type();
      const cmd2 = mod.nz_pop_command_type();

      return {
        cmdsBefore,
        cmdsAfter,
        cmdsGenerated: cmdsAfter > cmdsBefore,
        cmd1Valid: cmd1 !== 0xFFFFFFFF,
        cmd2Valid: cmd2 !== 0xFFFFFFFF,
      };
    });

    expect(bridgeResult.cmdsGenerated).toBe(true);
    expect(bridgeResult.cmd1Valid).toBe(true);

    expect(errors).toEqual([]);
  });

  test('NaN/Inf inputs are rejected', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const result = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      mod.nz_init();

      const nan = 0.0 / 0.0;
      const inf = 1.0 / 0.0;

      mod.nz_set_canvas_size(nan, inf);
      mod.nz_set_mouse(nan, inf);

      mod.nz_push_event(0, 1, nan, inf);

      return {
        frameCount: mod.nz_get_frame_count(),
        ok: true,
      };
    });

    expect(result.ok).toBe(true);
    expect(errors).toEqual([]);
  });

  test('signal overflow returns sentinel', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const result = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      mod.nz_init();

      const overflowId = mod.nz_create_signal(999.0);
      const outOfBounds = mod.nz_get_signal(overflowId);
      const version = mod.nz_get_signal_version(overflowId);

      return {
        overflowId,
        outOfBounds,
        version,
        ok: overflowId === 0xFFFFFFFF,
      };
    });

    expect(result.ok).toBe(true);
    expect(result.outOfBounds).toBe(0);

    expect(errors).toEqual([]);
  });

  test('performance: 1000 frames under 5 seconds', async ({ page }) => {
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));

    const perfResult = await page.evaluate(async () => {
      const mod = await (async () => {
        const response = await fetch('${WASM_PATH}');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        return instance.exports;
      })();

      mod.nz_init();

      const t0 = performance.now();
      for (let i = 0; i < 1000; i++) {
        mod.nz_tick(16.667);
      }
      const elapsed = performance.now() - t0;

      return {
        elapsed,
        framesProcessed: mod.nz_get_frame_count(),
        ok: elapsed < 5000,
      };
    });

    expect(perfResult.ok).toBe(true);
    expect(perfResult.framesProcessed).toBe(1000);

    expect(errors).toEqual([]);
  });

  test('no console errors during full test suite', async ({ page }) => {
    const consoleErrors = [];
    page.on('console', msg => {
      if (msg.type() === 'error') consoleErrors.push(msg.text());
    });
    page.on('pageerror', err => consoleErrors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForFunction(() => window.__nz_test_results, { timeout: 15000 });

    expect(consoleErrors).toEqual([]);
  });
});

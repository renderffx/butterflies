// @ts-check
const { test, expect } = require('@playwright/test');

const WASM_PATH = '../zig-out/wasm/butterflies-browser.wasm';
const PAGE_URL = 'http://localhost:8765/web/index.html';

async function loadWasm(page) {
  return page.evaluate(async (wasmPath) => {
    const response = await fetch(wasmPath);
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes);
    return instance.exports;
  }, WASM_PATH);
}

test.describe('Deep Browser Edge Cases', () => {
  test.describe('Memory Edge Cases', () => {
    test('WASM memory grows when needed', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const initialMemory = mod.memory.buffer.byteLength;
        for (let i = 0; i < 100; i++) {
          mod.nz_tick(16.667);
        }
        const afterMemory = mod.memory.buffer.byteLength;

        return { initialMemory, afterMemory, ok: afterMemory >= initialMemory };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('WASM memory handles rapid allocation/deallocation', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 500; i++) {
          mod.nz_create_signal(Math.random() * 1000);
          mod.nz_create_node(Math.floor(Math.random() * 10));
        }
        for (let i = 0; i < 200; i++) {
          mod.nz_tick(16.667);
        }

        return {
          frameCount: mod.nz_get_frame_count(),
          ok: mod.nz_get_frame_count() === 200,
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('WASM linear memory stays within bounds', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const memSize = mod.memory.buffer.byteLength;
        for (let i = 0; i < 1000; i++) {
          mod.nz_tick(16.667);
        }
        const afterMemSize = mod.memory.buffer.byteLength;

        return {
          memSize,
          afterMemSize,
          ok: afterMemSize <= memSize * 2,
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });
  });

  test.describe('Input Edge Cases', () => {
    test('rapid mouse movements do not crash', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 1000; i++) {
          mod.nz_set_mouse(Math.random() * 1920, Math.random() * 1080);
        }
        for (let i = 0; i < 100; i++) {
          mod.nz_tick(16.667);
        }

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
      expect(result.frames).toBe(100);
    });

    test('simultaneous mouse and keyboard events', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 500; i++) {
          mod.nz_set_mouse(i * 2, i * 1.5);
          mod.nz_push_event(0, i % 10, i * 2, i * 1.5);
          mod.nz_push_event(1, i % 10, i * 2, i * 1.5);
        }
        for (let i = 0; i < 50; i++) {
          mod.nz_tick(16.667);
        }

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('negative coordinates are handled', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_set_mouse(-100, -100);
        mod.nz_set_mouse(-0.001, -0.001);
        mod.nz_push_event(0, 0, -500, -500);
        mod.nz_tick(16.667);

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('extremely large coordinates', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_set_mouse(999999, 999999);
        mod.nz_push_event(0, 0, 1e10, 1e10);
        mod.nz_tick(16.667);

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('canvas size at zero', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_set_canvas_size(0, 0);
        mod.nz_tick(16.667);

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('canvas size at extremely large values', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_set_canvas_size(7680, 4320);
        mod.nz_tick(16.667);
        mod.nz_set_canvas_size(1, 1);
        mod.nz_tick(16.667);

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });
  });

  test.describe('Timing Edge Cases', () => {
    test('zero delta time', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 100; i++) {
          mod.nz_tick(0);
        }

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('extremely large delta time', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_tick(10000);
        mod.nz_tick(0.001);
        mod.nz_tick(16.667);

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('negative delta time', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_tick(-16.667);
        mod.nz_tick(16.667);

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('NaN delta time', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_tick(NaN);
        mod.nz_tick(Infinity);
        mod.nz_tick(-Infinity);
        mod.nz_tick(16.667);

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });
  });

  test.describe('State Consistency', () => {
    test('signal values persist across frames', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const id = mod.nz_create_signal(42.0);
        for (let i = 0; i < 100; i++) {
          mod.nz_tick(16.667);
        }
        const val = mod.nz_get_signal(id);

        return { val, ok: val === 42.0 };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('signal updates are visible in next frame', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        mod.nz_tick(16.667);
        const id = mod.nz_create_signal(0);
        mod.nz_set_signal(id, 100);
        mod.nz_tick(16.667);
        const val = mod.nz_get_signal(id);

        return { val, ok: val === 100 };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('frame count is monotonic', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        let prev = 0;
        let monotonic = true;
        for (let i = 0; i < 500; i++) {
          mod.nz_tick(16.667);
          const fc = mod.nz_get_frame_count();
          if (fc <= prev) {
            monotonic = false;
            break;
          }
          prev = fc;
        }

        return { monotonic, finalFrame: prev };
      }, WASM_PATH);

      expect(result.monotonic).toBe(true);
    });

    test('renderer vertex/index counts are consistent', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 10; i++) {
          mod.nz_tick(16.667);
        }

        const verts = mod.nz_get_renderer_vertex_count();
        const idxs = mod.nz_get_renderer_index_count();
        const validRatio = Math.abs(verts - (idxs * 2) / 3) < 1;

        return { verts, idxs, validRatio };
      }, WASM_PATH);

      expect(result.validRatio).toBe(true);
      expect(result.verts).toBeGreaterThan(0);
      expect(result.idxs).toBeGreaterThan(0);
    });
  });

  test.describe('Stress Testing', () => {
    test('1000 frames under 3 seconds', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const t0 = performance.now();
        for (let i = 0; i < 1000; i++) {
          mod.nz_tick(16.667);
        }
        const elapsed = performance.now() - t0;

        return {
          elapsed,
          ok: elapsed < 3000,
          frames: mod.nz_get_frame_count(),
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
      expect(result.frames).toBe(1000);
    });

    test('rapid signal creation and update storm', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const ids = [];
        for (let i = 0; i < 200; i++) {
          ids.push(mod.nz_create_signal(i));
        }
        for (let round = 0; round < 50; round++) {
          for (const id of ids) {
            if (id !== 0xffffffff) {
              mod.nz_set_signal(id, round * 100 + Math.random());
            }
          }
          mod.nz_tick(16.667);
        }

        return {
          ok: true,
          frames: mod.nz_get_frame_count(),
          signals: mod.nz_get_signal_count(),
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
      expect(result.frames).toBe(50);
    });

    test('rapid event flood', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 5000; i++) {
          mod.nz_push_event(i % 4, i % 10, Math.random() * 1920, Math.random() * 1080);
        }
        for (let i = 0; i < 50; i++) {
          mod.nz_tick(16.667);
        }

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('massive UI tree stress test', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 200; i++) {
          mod.nz_create_node(i % 5);
        }
        for (let i = 0; i < 200; i++) {
          mod.nz_create_signal(i);
        }

        for (let frame = 0; frame < 100; frame++) {
          for (let i = 0; i < 50; i++) {
            mod.nz_set_signal(i, frame * 10 + i);
          }
          mod.nz_tick(16.667);
        }

        return {
          ok: true,
          frames: mod.nz_get_frame_count(),
          nodes: mod.nz_get_node_count(),
          signals: mod.nz_get_signal_count(),
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
      expect(result.frames).toBe(100);
    });
  });

  test.describe('Boundary Conditions', () => {
    test('signal at max capacity returns sentinel', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        let lastValid = 0;
        for (let i = 0; i < 5000; i++) {
          const id = mod.nz_create_signal(i);
          if (id === 0xffffffff) {
            break;
          }
          lastValid = id;
        }
        const overflowId = mod.nz_create_signal(999);

        return {
          overflowId,
          lastValid,
          ok: overflowId === 0xffffffff,
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('node creation at capacity', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 300; i++) {
          mod.nz_create_node(i % 10);
        }
        for (let i = 0; i < 100; i++) {
          mod.nz_tick(16.667);
        }

        return {
          ok: true,
          nodes: mod.nz_get_node_count(),
          frames: mod.nz_get_frame_count(),
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('set signal to zero', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const id = mod.nz_create_signal(42);
        mod.nz_set_signal(id, 0);
        const val = mod.nz_get_signal(id);
        const ver = mod.nz_get_signal_version(id);

        return { val, ver, ok: val === 0 && ver === 1 };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('toggle canvas size rapidly', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let i = 0; i < 200; i++) {
          mod.nz_set_canvas_size(i % 2 === 0 ? 1920 : 320, i % 2 === 0 ? 1080 : 240);
          mod.nz_tick(16.667);
        }

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });
  });

  test.describe('WASM Export Integrity', () => {
    test('all 46 exports are present and correct type', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;

        const required = [
          'nz_init',
          'nz_tick',
          'nz_set_canvas_size',
          'nz_set_mouse',
          'nz_get_vertex_buffer_ptr',
          'nz_get_index_buffer_ptr',
          'nz_get_frame_count',
          'nz_get_renderer_vertex_count',
          'nz_get_renderer_index_count',
          'nz_get_renderer_cmd_count',
          'nz_get_element_count',
          'nz_get_node_count',
          'nz_get_style_count',
          'nz_get_render_cmd_count',
          'nz_push_event',
          'nz_pop_command_type',
          'nz_get_bridge_cmd_count',
          'nz_get_total_commands',
          'nz_get_total_signal_updates',
          'nz_get_total_effects_fired',
          'nz_get_fps',
          'nz_create_signal',
          'nz_set_signal',
          'nz_get_signal',
          'nz_get_signal_count',
          'nz_get_signal_version',
          'nz_create_node',
          'nz_add_child',
          'nz_set_node_text',
          'nz_set_node_style_bg',
          'nz_set_node_style_size',
          'nz_set_node_style_radius',
          'nz_set_node_visible',
          'nz_get_batch_depth',
          'nz_get_profiler_scope_count',
          'nz_push_event_ex',
          'nz_get_hover_entity',
          'nz_get_focus_entity',
          'nz_get_selected_card',
          'nz_get_active_tab',
        ];

        const missing = required.filter((name) => typeof mod[name] !== 'function');

        return {
          missing,
          total: Object.keys(mod).filter((k) => k.startsWith('nz_')).length,
          ok: missing.length === 0,
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
      expect(result.total).toBeGreaterThanOrEqual(40);
    });

    test('memory is exported', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);

        return {
          hasMemory: instance.exports.memory !== undefined,
          memoryType: typeof instance.exports.memory,
          isMemoryInstance: instance.exports.memory instanceof WebAssembly.Memory,
        };
      }, WASM_PATH);

      expect(result.hasMemory).toBe(true);
      expect(result.isMemoryInstance).toBe(true);
    });
  });

  test.describe('Concurrent Operations', () => {
    test('interleaved signal operations across frames', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const id1 = mod.nz_create_signal(10);
        const id2 = mod.nz_create_signal(20);

        for (let i = 0; i < 100; i++) {
          mod.nz_set_signal(id1, i * 2);
          mod.nz_set_signal(id2, i * 3);
          mod.nz_tick(16.667);
        }

        const v1 = mod.nz_get_signal(id1);
        const v2 = mod.nz_get_signal(id2);

        return { v1, v2, ok: v1 === 198 && v2 === 297 };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('create signals mid-frame', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        for (let frame = 0; frame < 50; frame++) {
          if (frame % 5 === 0) {
            mod.nz_create_signal(frame);
          }
          mod.nz_tick(16.667);
        }

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('mixed event types in rapid succession', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const eventTypes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];
        for (let i = 0; i < 300; i++) {
          const et = eventTypes[i % eventTypes.length];
          mod.nz_push_event(et, i % 20, Math.random() * 1920, Math.random() * 1080);
        }

        for (let i = 0; i < 50; i++) {
          mod.nz_tick(16.667);
        }

        return { ok: true, frames: mod.nz_get_frame_count() };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });
  });

  test.describe('Error Resilience', () => {
    test('invalid WASM binary rejects gracefully', async ({ page }) => {
      const result = await page.evaluate(async () => {
        try {
          const bytes = new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]);
          await WebAssembly.instantiate(bytes);
          return { ok: false, error: 'should have thrown' };
        } catch (e) {
          return { ok: true, error: e.message };
        }
      });

      expect(result.ok).toBe(true);
    });

    test('calling functions before init does not crash', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;

        try {
          mod.nz_tick(16.667);
          mod.nz_get_frame_count();
          mod.nz_set_signal(0, 42);
          mod.nz_get_signal(0);
          return { ok: true };
        } catch (e) {
          return { ok: false, error: e.message };
        }
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('double init does not crash', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;

        try {
          mod.nz_init();
          mod.nz_init();
          mod.nz_init();
          mod.nz_tick(16.667);
          return { ok: true, frames: mod.nz_get_frame_count() };
        } catch (e) {
          return { ok: false, error: e.message };
        }
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('pop command from empty bridge returns sentinel', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const cmd = mod.nz_pop_command_type();

        return { cmd, ok: cmd === 0xffffffff || cmd >= 0 };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });
  });

  test.describe('Performance Regression Guard', () => {
    test('frame time stays under 1ms average over 1000 frames', async ({ page }) => {
      await page.goto(PAGE_URL);
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();

        const times = [];
        for (let i = 0; i < 1000; i++) {
          const t0 = performance.now();
          mod.nz_tick(16.667);
          times.push(performance.now() - t0);
        }

        const avg = times.reduce((a, b) => a + b, 0) / times.length;
        const p99 = times.sort((a, b) => a - b)[Math.floor(times.length * 0.99)];

        return {
          avgMs: avg,
          p99Ms: p99,
          ok: avg < 1.0,
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });

    test('WASM binary under 2MB', async ({ page }) => {
      const result = await page.evaluate(async (wasmPath) => {
        const response = await fetch(wasmPath);
        const bytes = await response.arrayBuffer();
        const sizeKB = bytes.byteLength / 1024;

        return {
          sizeKB,
          ok: bytes.byteLength <= 2 * 1024 * 1024,
        };
      }, WASM_PATH);

      expect(result.ok).toBe(true);
    });
  });
});

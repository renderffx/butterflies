// @ts-check
/**
 * Butterflies CDP (Chrome DevTools Protocol) Test Utilities
 *
 * Deep browser integration using CDP for:
 * - Performance metrics collection (Performance domain)
 * - Memory profiling (HeapProfiler domain)
 * - Network interception (Network domain)
 * - Runtime evaluation with detailed feedback
 * - Console message capture with full metadata
 * - JavaScript error isolation
 * - WebAssembly debugging support
 */

const WASM_PATH = '../zig-out/wasm/butterflies-browser.wasm';
const PAGE_URL = 'http://localhost:8765/web/index.html';

/**
 * Load the WASM module in a page context and return exports
 */
async function loadWasmModule(page, wasmPath = WASM_PATH) {
  return page.evaluate(async (path) => {
    const response = await fetch(path);
    if (!response.ok) throw new Error(`WASM fetch failed: ${response.status}`);
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes, {
      wasi_snapshot_preview1: { proc_exit: () => {}, fd_write: () => 0, fd_seek: () => 0, fd_close: () => 0 },
    });
    return { exports: instance.exports, memory: instance.exports.memory };
  }, wasmPath);
}

/**
 * Initialize WASM module and return ready-to-use exports
 */
async function initWasmModule(page, wasmPath = WASM_PATH) {
  const result = await loadWasmModule(page, wasmPath);
  result.exports.nz_init();
  return result;
}

/**
 * Collect CDP Performance metrics
 */
async function getPerformanceMetrics(page) {
  const client = await page.context().newCDPSession(page);
  await client.send('Performance.enable');
  const { metrics } = await client.send('Performance.getMetrics');
  await client.send('Performance.disable');
  await client.detach();
  const map = {};
  for (const m of metrics) {
    map[m.name] = m.value;
  }
  return map;
}

/**
 * Collect CDP memory/heap metrics
 */
async function getMemoryMetrics(page) {
  const client = await page.context().newCDPSession(page);
  await client.send('HeapProfiler.enable');
  await client.send('HeapProfiler.collectGarbage');
  const { usage } = await client.send('Runtime.getHeapUsage');
  await client.send('HeapProfiler.disable');
  await client.detach();
  return {
    usedSize: usage.usedSize,
    totalSize: usage.totalSize,
    allocatedSize: usage.allocatedSize,
  };
}

/**
 * Collect WASM-specific performance data via CDP
 */
async function getWasmPerformanceMetrics(page) {
  const client = await page.context().newCDPSession(page);
  await client.send('Performance.enable');
  const { metrics } = await client.send('Performance.getMetrics');
  const map = {};
  for (const m of metrics) {
    map[m.name] = m.value;
  }
  await client.send('Performance.disable');
  await client.detach();
  return {
    jsHeapUsed: map.JSHeapUsedSize || 0,
    jsHeapTotal: map.JSHeapTotalSize || 0,
    documents: map.Documents || 0,
    frames: map.Frames || 0,
    domNodes: map.JSDOMNodes || 0,
    layoutCount: map.LayoutCount || 0,
    layoutDuration: map.LayoutDuration || 0,
    scriptDuration: map.ScriptDuration || 0,
    taskDuration: map.TaskDuration || 0,
    gpuMemory: map.GPUmemory || 0,
  };
}

/**
 * Intercept network requests for WASM loading verification
 */
async function interceptNetworkRequests(page, options = {}) {
  const requests = [];
  const client = await page.context().newCDPSession(page);
  await client.send('Network.enable');

  client.on('Network.requestWillBeSent', (params) => {
    requests.push({
      url: params.request.url,
      method: params.request.method,
      type: params.type,
      timestamp: params.timestamp,
    });
  });

  return {
    getRequests: () => requests,
    getWasmRequests: () => requests.filter(r => r.url.includes('.wasm')),
    getRequestCount: () => requests.length,
    cleanup: async () => {
      await client.send('Network.disable');
      await client.detach();
    },
  };
}

/**
 * Capture console messages with full CDP metadata
 */
async function captureConsoleMessages(page) {
  const messages = [];
  const client = await page.context().newCDPSession(page);
  await client.send('Log.enable');

  client.on('Log.entryAdded', (params) => {
    messages.push({
      level: params.entry.level,
      text: params.entry.text,
      source: params.entry.source,
      timestamp: params.entry.timestamp,
      url: params.entry.url || '',
      lineNumber: params.entry.lineNumber || 0,
    });
  });

  return {
    getMessages: () => messages,
    getErrors: () => messages.filter(m => m.level === 'error' || m.level === 'warning'),
    getWasmErrors: () => messages.filter(m => m.text.includes('wasm') || m.text.includes('WebAssembly')),
    cleanup: async () => {
      await client.send('Log.disable');
      await client.detach();
    },
  };
}

/**
 * Run JavaScript with detailed CDP runtime evaluation
 */
async function evaluateWithCDP(page, expression) {
  const client = await page.context().newCDPSession(page);
  const result = await client.send('Runtime.evaluate', {
    expression,
    returnByValue: true,
    awaitPromise: true,
    userGesture: true,
  });
  await client.detach();

  return {
    value: result.result?.value,
    type: result.result?.type,
    description: result.result?.description,
    exceptionDetails: result.exceptionDetails,
    hasException: !!result.exceptionDetails,
  };
}

/**
 * Profile WASM execution using CDP
 */
async function profileWasmExecution(page, fn, iterations = 100) {
  const client = await page.context().newCDPSession(page);
  await client.send('Profiler.enable');

  await client.send('Profiler.startTypeProfile');
  await client.send('Runtime.evaluate', {
    expression: `
      (() => {
        const t0 = performance.now();
        for (let i = 0; i < ${iterations}; i++) { ${fn}; }
        return performance.now() - t0;
      })()
    `,
    returnByValue: true,
  });

  const { profile } = await client.send('Profiler.stopTypeProfile');
  await client.send('Profiler.disable');
  await client.detach();

  return { profile };
}

/**
 * Monitor WASM memory growth via CDP
 */
async function monitorWasmMemory(page, tickFn, frames = 100) {
  const client = await page.context().newCDPSession(page);
  await client.send('HeapProfiler.enable');

  const snapshots = [];
  const before = await client.send('Runtime.evaluate', {
    expression: `WebAssembly.Memory`,
    returnByValue: true,
  });

  for (let i = 0; i < frames; i++) {
    await client.send('Runtime.evaluate', {
      expression: tickFn,
      returnByValue: true,
    });
    if (i % 10 === 0) {
      await client.send('HeapProfiler.collectGarbage');
      const { usage } = await client.send('Runtime.getHeapUsage');
      snapshots.push({ frame: i, usedSize: usage.usedSize, totalSize: usage.totalSize });
    }
  }

  await client.send('HeapProfiler.disable');
  await client.detach();
  return snapshots;
}

/**
 * Verify WebGPU availability via CDP
 */
async function checkWebGPUAvailability(page) {
  return page.evaluate(async () => {
    if (!navigator.gpu) return { available: false, reason: 'navigator.gpu not found' };
    try {
      const adapter = await navigator.gpu.requestAdapter();
      if (!adapter) return { available: false, reason: 'No adapter returned' };
      const device = await adapter.requestDevice();
      device.destroy();
      return { available: true, adapter: adapter.name || 'unknown' };
    } catch (e) {
      return { available: false, reason: e.message };
    }
  });
}

/**
 * Check CSP headers via CDP
 */
async function checkCSPHeaders(page) {
  const client = await page.context().newCDPSession(page);
  await client.send('Network.enable');

  const cspHeaders = [];
  client.on('Network.responseReceived', (params) => {
    if (params.response.headers['content-security-policy']) {
      cspHeaders.push(params.response.headers['content-security-policy']);
    }
  });

  await page.reload({ waitUntil: 'networkidle' });
  await new Promise(r => setTimeout(r, 1000));

  await client.send('Network.disable');
  await client.detach();

  return {
    hasCSP: cspHeaders.length > 0,
    policies: cspHeaders,
    hasUnsafeEval: cspHeaders.some(h => h.includes("'unsafe-eval'")),
    hasUnsafeInline: cspHeaders.some(h => h.includes("'unsafe-inline'")),
    hasWasmEval: cspHeaders.some(h => h.includes("wasm-unsafe-eval")),
  };
}

/**
 * Run a complete WASM performance benchmark via CDP
 */
async function benchmarkWasmViaCDP(page, wasmPath = WASM_PATH) {
  const result = await page.evaluate(async (path) => {
    const response = await fetch(path);
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes);
    const mod = instance.exports;
    mod.nz_init();

    const FRAME_BUDGET_MS = 16.667;
    const WARMUP_FRAMES = 10;
    const BENCH_FRAMES = 1000;

    for (let i = 0; i < WARMUP_FRAMES; i++) {
      mod.nz_tick(FRAME_BUDGET_MS);
    }

    const frameTimes = [];
    for (let i = 0; i < BENCH_FRAMES; i++) {
      const t0 = performance.now();
      mod.nz_tick(FRAME_BUDGET_MS);
      frameTimes.push(performance.now() - t0);
    }

    frameTimes.sort((a, b) => a - b);
    const sum = frameTimes.reduce((a, b) => a + b, 0);

    return {
      frames: BENCH_FRAMES,
      totalTime: sum,
      avgMs: sum / BENCH_FRAMES,
      medianMs: frameTimes[Math.floor(BENCH_FRAMES / 2)],
      p95Ms: frameTimes[Math.floor(BENCH_FRAMES * 0.95)],
      p99Ms: frameTimes[Math.floor(BENCH_FRAMES * 0.99)],
      minMs: frameTimes[0],
      maxMs: frameTimes[BENCH_FRAMES - 1],
      fps: 1000 / (sum / BENCH_FRAMES),
      vertices: mod.nz_get_renderer_vertex_count(),
      indices: mod.nz_get_renderer_index_count(),
      cmds: mod.nz_get_renderer_cmd_count(),
      underBudget: frameTimes.every(t => t < FRAME_BUDGET_MS * 2),
    };
  }, wasmPath);

  return result;
}

/**
 * Test WASM resilience to adversarial inputs via CDP
 */
async function testWasmAdversarialInputs(page) {
  return page.evaluate(async () => {
    const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes);
    const mod = instance.exports;
    mod.nz_init();

    const results = [];

    const adversarialTests = [
      { name: 'NaN canvas', fn: () => mod.nz_set_canvas_size(NaN, NaN) },
      { name: 'Inf canvas', fn: () => mod.nz_set_canvas_size(Infinity, -Infinity) },
      { name: 'NaN mouse', fn: () => mod.nz_set_mouse(NaN, NaN) },
      { name: 'NaN signal', fn: () => mod.nz_create_signal(NaN) },
      { name: 'Inf signal', fn: () => mod.nz_create_signal(Infinity) },
      { name: 'Negative tick', fn: () => mod.nz_tick(-16.667) },
      { name: 'Huge tick', fn: () => mod.nz_tick(1e10) },
      { name: 'NaN tick', fn: () => mod.nz_tick(NaN) },
      { name: 'Max u32 event', fn: () => mod.nz_push_event(0xFFFFFFFF, 0xFFFFFFFF, NaN, NaN) },
      { name: 'Negative signal id', fn: () => mod.nz_get_signal(0xFFFFFFFF) },
      { name: 'Overflow signal create', fn: () => { for (let i = 0; i < 2000; i++) mod.nz_create_signal(i); } },
      { name: 'Invalid node create', fn: () => mod.nz_create_node(999999) },
      { name: 'Zero canvas', fn: () => mod.nz_set_canvas_size(0, 0) },
      { name: 'Negative canvas', fn: () => mod.nz_set_canvas_size(-100, -100) },
      { name: 'Huge canvas', fn: () => mod.nz_set_canvas_size(99999, 99999) },
    ];

    for (const test of adversarialTests) {
      try {
        test.fn();
        results.push({ name: test.name, passed: true, error: null });
      } catch (e) {
        results.push({ name: test.name, passed: false, error: e.message });
      }
    }

    const frameCount = mod.nz_get_frame_count();
    const survived = results.every(r => r.passed);
    return { results, survived, frameCount };
  });
}

module.exports = {
  WASM_PATH,
  PAGE_URL,
  loadWasmModule,
  initWasmModule,
  getPerformanceMetrics,
  getMemoryMetrics,
  getWasmPerformanceMetrics,
  interceptNetworkRequests,
  captureConsoleMessages,
  evaluateWithCDP,
  profileWasmExecution,
  monitorWasmMemory,
  checkWebGPUAvailability,
  checkCSPHeaders,
  benchmarkWasmViaCDP,
  testWasmAdversarialInputs,
};

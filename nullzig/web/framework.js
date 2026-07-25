(async function () {
  'use strict';

  var canvas = document.getElementById('canvas');
  var fpsEl = document.getElementById('fps');
  var logEl = document.getElementById('log');

  var MAX_LOG_LINES = 200;
  var WASM_PATH = 'zig-out/wasm/butterflies-browser.wasm';
  var MAX_VERTICES = 4 * 1024;
  var MAX_INDICES = 6 * 1024;
  var DRAIN_LIMIT = 256;
  var FRAME_HISTORY_SIZE = 60;
  var STATS_INTERVAL = 500;
  var MAX_FRAME_DT_MS = 200;
  var WASM_SIZE_BUDGET = 2 * 1024 * 1024;

  function escapeHtml(str) {
    var div = document.createElement('div');
    div.appendChild(document.createTextNode(str));
    return div.innerHTML;
  }

  function log(msg, ok) {
    var cls = ok !== false ? 'pass' : 'fail';
    var prefix = ok !== false ? '[OK]' : '[ERR]';
    if (logEl) {
      var span = document.createElement('span');
      span.className = cls;
      span.textContent = prefix;
      var line = document.createTextNode(' ' + msg + '\n');
      logEl.appendChild(span);
      logEl.appendChild(line);
      while (logEl.childNodes.length > MAX_LOG_LINES * 2) {
        logEl.removeChild(logEl.firstChild);
      }
      logEl.scrollTop = logEl.scrollHeight;
    }
    if (ok !== false) {
      console.log('[Butterflies]', msg);
    } else {
      console.error('[Butterflies]', msg);
    }
  }

  function showErrorScreen(message) {
    if (fpsEl) {
      fpsEl.textContent = 'Error';
      fpsEl.style.color = '#ff4444';
    }
    log(message, false);
    var overlay = document.createElement('div');
    overlay.setAttribute(
      'style',
      'position:fixed;top:0;left:0;right:0;bottom:0;display:flex;align-items:center;' +
        'justify-content:center;background:#0f1117;color:#ff4444;font-family:monospace;' +
        'font-size:16px;text-align:center;padding:20px;z-index:9999;',
    );
    overlay.textContent = message;
    document.body.appendChild(overlay);
  }

  var device = null;
  var context = null;
  var pipeline = null;
  var uniformBuffer = null;
  var uniformBindGroup = null;
  var vertexBuffer = null;
  var indexBuffer = null;
  var canvasWidth = 0;
  var canvasHeight = 0;
  var wasmMod = null;
  var running = false;
  var frameId = null;
  var deviceLost = false;

  function validateNumber(n, name) {
    if (typeof n !== 'number' || !isFinite(n)) {
      console.warn('[Butterflies] Invalid ' + name + ':', n);
      return false;
    }
    return true;
  }

  async function initWebGPU() {
    if (!navigator.gpu) {
      showErrorScreen(
        'WebGPU is not supported in this browser. Please use Chrome 113+ or Edge 113+.',
      );
      return false;
    }
    var adapter;
    try {
      adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
    } catch (e) {
      showErrorScreen('Failed to request GPU adapter: ' + e.message);
      return false;
    }
    if (!adapter) {
      showErrorScreen('No GPU adapter found. Your device may not support WebGPU.');
      return false;
    }
    try {
      device = await adapter.requestDevice({
        requiredLimits: {
          maxBufferSize: Math.min(adapter.limits.maxBufferSize, 256 * 1024 * 1024),
        },
      });
    } catch (e) {
      showErrorScreen('Failed to create GPU device: ' + e.message);
      return false;
    }
    device.lost.then(function (info) {
      log('WebGPU device lost: ' + info.message, false);
      device = null;
      deviceLost = true;
      stopRenderLoop();
    });
    log('WebGPU device created (' + (adapterInfoName(adapter) || 'unknown GPU') + ')', true);

    context = canvas.getContext('webgpu');
    if (!context) {
      showErrorScreen('Failed to get WebGPU context from canvas.');
      return false;
    }
    var format = navigator.gpu.getPreferredCanvasFormat();
    context.configure({
      device: device,
      format: format,
      alphaMode: 'premultiplied',
    });

    var shaderCode;
    try {
      var response = await fetch('shaders.wgsl');
      if (!response.ok) throw new Error('HTTP ' + response.status);
      shaderCode = await response.text();
    } catch (e) {
      showErrorScreen('Failed to load shader: ' + e.message);
      return false;
    }
    var shaderModule = device.createShaderModule({ code: shaderCode });
    var compilationInfo = await shaderModule.getCompilationInfo();
    if (
      compilationInfo.messages.some(function (m) {
        return m.type === 'error';
      })
    ) {
      showErrorScreen(
        'Shader compilation error: ' +
          compilationInfo.messages
            .filter(function (m) {
              return m.type === 'error';
            })
            .map(function (m) {
              return m.message;
            })
            .join('; '),
      );
      return false;
    }

    uniformBuffer = device.createBuffer({
      size: 32,
      usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST,
    });

    var pipelineLayout = device.createBindGroupLayout({
      entries: [
        {
          binding: 0,
          visibility: GPUShaderStage.VERTEX | GPUShaderStage.FRAGMENT,
          buffer: { type: 'uniform' },
        },
      ],
    });

    uniformBindGroup = device.createBindGroup({
      layout: pipelineLayout,
      entries: [
        {
          binding: 0,
          resource: { buffer: uniformBuffer },
        },
      ],
    });

    var pipelineLayoutObj = device.createPipelineLayout({
      bindGroupLayouts: [pipelineLayout],
    });

    pipeline = device.createRenderPipeline({
      layout: pipelineLayoutObj,
      vertex: {
        module: shaderModule,
        entryPoint: 'vs_main',
        buffers: [
          {
            arrayStride: 36,
            attributes: [
              { shaderLocation: 0, offset: 0, format: 'float32x2' },
              { shaderLocation: 1, offset: 8, format: 'float32x2' },
              { shaderLocation: 2, offset: 16, format: 'float32x4' },
              { shaderLocation: 3, offset: 32, format: 'float32' },
            ],
          },
        ],
      },
      fragment: {
        module: shaderModule,
        entryPoint: 'fs_main',
        targets: [
          {
            format: format,
            blend: {
              color: { srcFactor: 'src-alpha', dstFactor: 'one-minus-src-alpha', operation: 'add' },
              alpha: { srcFactor: 'one', dstFactor: 'one-minus-src-alpha', operation: 'add' },
            },
          },
        ],
      },
      primitive: {
        topology: 'triangle-list',
      },
    });

    vertexBuffer = device.createBuffer({
      size: MAX_VERTICES * 36,
      usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST,
    });

    indexBuffer = device.createBuffer({
      size: MAX_INDICES * 4,
      usage: GPUBufferUsage.INDEX | GPUBufferUsage.COPY_DST,
    });

    return true;
  }

  function adapterInfoName(adapter) {
    try {
      if (adapter.info && adapter.info.device) return adapter.info.device;
      if (adapter.info && adapter.info.description) return adapter.info.description;
    } catch (_) {}
    return null;
  }

  function resizeCanvas() {
    var dpr = window.devicePixelRatio || 1;
    canvasWidth = Math.floor(canvas.clientWidth * dpr);
    canvasHeight = Math.floor(canvas.clientHeight * dpr);
    if (canvasWidth === 0 || canvasHeight === 0) return;
    canvas.width = canvasWidth;
    canvas.height = canvasHeight;
    if (wasmMod) {
      wasmMod.nz_set_canvas_size(canvasWidth, canvasHeight);
    }
  }

  var resizeTimeout = null;
  function onResize() {
    if (resizeTimeout !== null) return;
    resizeTimeout = requestAnimationFrame(function () {
      resizeTimeout = null;
      resizeCanvas();
    });
  }

  window.addEventListener('resize', onResize);

  function getCanvasCoords(e) {
    var rect = canvas.getBoundingClientRect();
    if (rect.width === 0 || rect.height === 0) return null;
    return {
      x: (e.clientX - rect.left) * (canvasWidth / rect.width),
      y: (e.clientY - rect.top) * (canvasHeight / rect.height),
    };
  }

  function getTouchCoords(touch) {
    var rect = canvas.getBoundingClientRect();
    if (rect.width === 0 || rect.height === 0) return null;
    return {
      x: (touch.clientX - rect.left) * (canvasWidth / rect.width),
      y: (touch.clientY - rect.top) * (canvasHeight / rect.height),
    };
  }

  function renderFrame(vertexData, indexData, vertexCount, indexCount) {
    if (!device || !context) return;

    var projectionData = new Float32Array([
      canvasWidth,
      canvasHeight,
      performance.now() / 1000.0,
      0.0,
    ]);
    device.queue.writeBuffer(uniformBuffer, 0, projectionData);

    if (vertexCount > 0) {
      var vertByteSize = vertexCount * 36;
      if (vertByteSize <= vertexBuffer.size) {
        device.queue.writeBuffer(vertexBuffer, 0, vertexData, 0, vertByteSize);
      }
    }
    if (indexCount > 0) {
      var idxByteSize = indexCount * 4;
      if (idxByteSize <= indexBuffer.size) {
        device.queue.writeBuffer(indexBuffer, 0, indexData, 0, idxByteSize);
      }
    }

    var commandEncoder = device.createCommandEncoder();
    var textureView;
    try {
      textureView = context.getCurrentTexture().createView();
    } catch (e) {
      console.warn('[Butterflies] Failed to get current texture:', e.message);
      return;
    }

    var passEncoder = commandEncoder.beginRenderPass({
      colorAttachments: [
        {
          view: textureView,
          loadOp: 'clear',
          storeOp: 'store',
          clearValue: { r: 0.06, g: 0.06, b: 0.08, a: 1.0 },
        },
      ],
    });

    passEncoder.setPipeline(pipeline);
    passEncoder.setBindGroup(0, uniformBindGroup);
    passEncoder.setVertexBuffer(0, vertexBuffer);
    passEncoder.setIndexBuffer(indexBuffer, 'uint32');
    passEncoder.drawIndexed(indexCount, 1, 0, 0, 0);

    passEncoder.end();
    device.queue.submit([commandEncoder.finish()]);
  }

  function readF32View(mod, byteOffset, count) {
    var buffer = mod.exports.memory.buffer;
    if (byteOffset + count * 4 > buffer.byteLength) return null;
    return new Float32Array(buffer, byteOffset, count);
  }

  function readU32View(mod, byteOffset, count) {
    var buffer = mod.exports.memory.buffer;
    if (byteOffset + count * 4 > buffer.byteLength) return null;
    return new Uint32Array(buffer, byteOffset, count);
  }

  function drainCommands(mod) {
    if (!mod.nz_pop_command_type) return;
    var safety = 0;
    while (safety < DRAIN_LIMIT) {
      var cmdType = mod.nz_pop_command_type();
      if (cmdType === 0xffffffff) break;
      safety++;
    }
  }

  function stopRenderLoop() {
    running = false;
    if (frameId !== null) {
      cancelAnimationFrame(frameId);
      frameId = null;
    }
  }

  function cleanup() {
    stopRenderLoop();
    window.removeEventListener('resize', onResize);
    if (resizeTimeout !== null) {
      cancelAnimationFrame(resizeTimeout);
      resizeTimeout = null;
    }
    if (device && !deviceLost) {
      try {
        device.destroy();
      } catch (_) {}
    }
    device = null;
    context = null;
    pipeline = null;
    uniformBuffer = null;
    uniformBindGroup = null;
    vertexBuffer = null;
    indexBuffer = null;
    wasmMod = null;
  }

  window.addEventListener('beforeunload', cleanup);

  try {
    resizeCanvas();

    var gpuReady = await initWebGPU();
    if (!gpuReady) return;

    var response;
    try {
      response = await fetch(WASM_PATH);
    } catch (e) {
      showErrorScreen('Failed to fetch WASM: ' + e.message);
      return;
    }
    if (!response.ok) {
      showErrorScreen('WASM fetch failed: HTTP ' + response.status);
      return;
    }

    var bytes;
    try {
      bytes = await response.arrayBuffer();
    } catch (e) {
      showErrorScreen('Failed to read WASM binary: ' + e.message);
      return;
    }

    if (bytes.byteLength > WASM_SIZE_BUDGET) {
      console.warn(
        '[Butterflies] WASM binary exceeds size budget: ' +
          (bytes.byteLength / 1024).toFixed(0) +
          'KB > ' +
          (WASM_SIZE_BUDGET / 1024).toFixed(0) +
          'KB',
      );
    }
    log('WASM binary: ' + (bytes.byteLength / 1024).toFixed(1) + 'KB', true);

    var instance;
    try {
      var importObject = {
        env: {
          now: function () {
            return performance.now();
          },
          seed: function () {
            return Math.floor(Math.random() * 2147483647);
          },
        },
      };
      var result = await WebAssembly.instantiate(bytes, importObject);
      instance = result.instance;
    } catch (e) {
      showErrorScreen('WASM instantiation failed: ' + e.message);
      return;
    }

    var mod = instance.exports;
    wasmMod = mod;
    log('WASM module loaded, ' + Object.keys(mod).length + ' exports', true);

    if (typeof mod.nz_init !== 'function') {
      showErrorScreen('Missing required export: nz_init');
      return;
    }

    mod.nz_init();
    log('nz_init() called', true);

    var width = canvasWidth;
    var height = canvasHeight;
    mod.nz_set_canvas_size(width, height);

    var totalFrames = 0;
    var frameTimes = [];
    var lastTime = performance.now();
    var lastStatsTime = performance.now();
    running = true;

    function frame() {
      if (!running) return;

      var now = performance.now();
      var dt = Math.min(now - lastTime, MAX_FRAME_DT_MS);
      lastTime = now;
      frameTimes.push(dt);
      if (frameTimes.length > FRAME_HISTORY_SIZE) frameTimes.shift();

      var avgFrameTime =
        frameTimes.reduce(function (a, b) {
          return a + b;
        }, 0) / frameTimes.length;
      var fps = avgFrameTime > 0 ? 1000 / avgFrameTime : 0;
      totalFrames++;

      try {
        mod.nz_tick(dt);
      } catch (e) {
        console.error('[Butterflies] Tick error:', e);
        stopRenderLoop();
        showErrorScreen('Tick crashed: ' + e.message);
        return;
      }

      drainCommands(mod);

      var vertCount = mod.nz_get_renderer_vertex_count();
      var idxCount = mod.nz_get_renderer_index_count();

      if (vertCount > 0 && idxCount > 0) {
        var vertBytePtr = mod.nz_get_vertex_buffer_ptr();
        var idxBytePtr = mod.nz_get_index_buffer_ptr();

        var vertView = readF32View(mod, vertBytePtr, vertCount * 9);
        var idxView = readU32View(mod, idxBytePtr, idxCount);

        if (vertView && idxView) {
          renderFrame(vertView, idxView, vertCount, idxCount);
        }
      }

      if (now - lastStatsTime > STATS_INTERVAL) {
        lastStatsTime = now;
        if (fpsEl) {
          var frameCount = mod.nz_get_frame_count();
          var elemCount = mod.nz_get_element_count();
          var nodeCount = mod.nz_get_node_count();
          fpsEl.textContent =
            'FPS: ' +
            Math.round(fps) +
            ' | Frame: ' +
            frameCount +
            ' | Elements: ' +
            elemCount +
            ' | Verts: ' +
            vertCount +
            ' | Nodes: ' +
            nodeCount;
        }
      }

      frameId = requestAnimationFrame(frame);
    }

    canvas.addEventListener('mousemove', function (e) {
      var coords = getCanvasCoords(e);
      if (!coords) return;
      mod.nz_push_event_ex(3, 0, coords.x, coords.y, 0, 0, 0, 0);
    });

    canvas.addEventListener('mousedown', function (e) {
      var coords = getCanvasCoords(e);
      if (!coords) return;
      mod.nz_push_event_ex(4, 0, coords.x, coords.y, 0, 0, 0, 0);
    });

    canvas.addEventListener('mouseup', function (e) {
      var coords = getCanvasCoords(e);
      if (!coords) return;
      mod.nz_push_event_ex(5, 0, coords.x, coords.y, 0, 0, 0, 0);
    });

    canvas.addEventListener('click', function (e) {
      var coords = getCanvasCoords(e);
      if (!coords) return;
      mod.nz_push_event_ex(0, 0, coords.x, coords.y, 0, 0, 0, 0);
    });

    canvas.addEventListener('contextmenu', function (e) {
      e.preventDefault();
    });

    window.addEventListener('keydown', function (e) {
      if (!mod.nz_push_event_ex) return;
      var modifiers =
        (e.shiftKey ? 1 : 0) | (e.ctrlKey ? 2 : 0) | (e.altKey ? 4 : 0) | (e.metaKey ? 8 : 0);
      mod.nz_push_event_ex(1, 0, 0, 0, e.keyCode, 0, 0, modifiers);
      if ([37, 38, 39, 40, 32].indexOf(e.keyCode) !== -1) {
        e.preventDefault();
      }
    });

    window.addEventListener('keyup', function (e) {
      if (!mod.nz_push_event_ex) return;
      var modifiers =
        (e.shiftKey ? 1 : 0) | (e.ctrlKey ? 2 : 0) | (e.altKey ? 4 : 0) | (e.metaKey ? 8 : 0);
      mod.nz_push_event_ex(2, 0, 0, 0, e.keyCode, 0, 0, modifiers);
    });

    canvas.addEventListener(
      'wheel',
      function (e) {
        e.preventDefault();
        var coords = getCanvasCoords(e);
        if (!coords) return;
        mod.nz_push_event_ex(9, 0, coords.x, coords.y, 0, e.deltaX, e.deltaY, 0);
      },
      { passive: false },
    );

    var touchStartTime = 0;
    canvas.addEventListener(
      'touchstart',
      function (e) {
        e.preventDefault();
        touchStartTime = performance.now();
        var touch = e.touches[0];
        if (!touch) return;
        var coords = getTouchCoords(touch);
        if (!coords) return;
        mod.nz_set_mouse(coords.x, coords.y);
        mod.nz_push_event_ex(4, 0, coords.x, coords.y, 0, 0, 0, 0);
      },
      { passive: false },
    );

    canvas.addEventListener(
      'touchmove',
      function (e) {
        e.preventDefault();
        var touch = e.touches[0];
        if (!touch) return;
        var coords = getTouchCoords(touch);
        if (!coords) return;
        mod.nz_push_event_ex(3, 0, coords.x, coords.y, 0, 0, 0, 0);
      },
      { passive: false },
    );

    canvas.addEventListener(
      'touchend',
      function (e) {
        e.preventDefault();
        var elapsed = performance.now() - touchStartTime;
        var touch = e.changedTouches[0];
        if (!touch) return;
        var coords = getTouchCoords(touch);
        if (!coords) return;
        mod.nz_push_event_ex(5, 0, coords.x, coords.y, 0, 0, 0, 0);
        if (elapsed < 300) {
          mod.nz_push_event_ex(0, 0, coords.x, coords.y, 0, 0, 0, 0);
        }
      },
      { passive: false },
    );

    canvas.style.cursor = 'default';
    canvas.style.touchAction = 'none';

    if ('serviceWorker' in navigator) {
      try {
        await navigator.serviceWorker.register('sw.js');
        log('Service worker registered', true);
      } catch (e) {
        log('Service worker registration failed (non-critical)', false);
      }
    }

    frameId = requestAnimationFrame(frame);
    log('Render loop started', true);
    log('Events: click, mousedown/up, mousemove, keydown/up, wheel, touch', true);

    log('=== Butterflies GPU Framework Running ===', true);
    window.__nz_test_results = { passed: true };
  } catch (err) {
    showErrorScreen('Fatal: ' + err.message);
    window.__nz_test_results = { passed: false, error: err.message };
    console.error('[Butterflies] Fatal:', err);
    cleanup();
  }
})();

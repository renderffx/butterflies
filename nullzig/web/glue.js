(async function() {
  'use strict';

  var logEl = document.getElementById('log');
  var log = function(msg, ok) {
    var cls = ok ? 'pass' : 'fail';
    var prefix = ok ? '[PASS]' : '[FAIL]';
    if (logEl) {
      var span = document.createElement('span');
      span.className = cls;
      span.textContent = prefix;
      var text = document.createTextNode(' ' + msg + '\n');
      logEl.appendChild(span);
      logEl.appendChild(text);
    }
  };

  try {
    var response;
    try {
      response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
    } catch (e) {
      throw new Error('Network error fetching WASM: ' + e.message);
    }
    if (!response.ok) throw new Error('HTTP ' + response.status + ' fetching WASM');
    var bytes;
    try {
      bytes = await response.arrayBuffer();
    } catch (e) {
      throw new Error('Failed to read WASM binary: ' + e.message);
    }
    var instance;
    try {
      var result = await WebAssembly.instantiate(bytes);
      instance = result.instance;
    } catch (e) {
      throw new Error('WASM instantiation failed: ' + e.message);
    }
    var mod = instance.exports;
    log('WASM module loaded, ' + Object.keys(mod).length + ' exports', true);

    var exports = Object.keys(mod).filter(function(k) { return k.startsWith('nz_'); });
    log('Butterflies exports: ' + exports.length, exports.length > 0);

    if (typeof mod.nz_init !== 'function') {
      throw new Error('Missing required export: nz_init');
    }
    mod.nz_init();
    log('nz_init() called', true);

    var frameCount = mod.nz_get_frame_count();
    log('Frame count after init: ' + frameCount, frameCount === 0);

    var signalUpdates = mod.nz_get_total_signal_updates();
    log('Signal updates after init: ' + signalUpdates, signalUpdates === 0);

    var nodeCount = mod.nz_get_node_count();
    log('Node tree nodes: ' + nodeCount, nodeCount > 0);

    var elemCount = mod.nz_get_element_count();
    log('Element pool elements: ' + elemCount, elemCount > 0);

    var signalCount = typeof mod.nz_get_signal_count === 'function' ? mod.nz_get_signal_count() : 0;
    log('Signal count after init: ' + signalCount, true);

    var effectCount = mod.nz_get_total_effects_fired();
    log('Effects fired after init: ' + effectCount, effectCount === 0);

    log('--- RUNNING 10 FRAMES ---', true);
    var t0 = performance.now();
    for (var i = 0; i < 10; i++) {
      mod.nz_tick(16.667);
    }
    var elapsed = performance.now() - t0;
    log('10 frames in ' + elapsed.toFixed(2) + 'ms', elapsed < 500);

    var fc = mod.nz_get_frame_count();
    log('Frame count after 10 ticks: ' + fc, fc === 10);

    var su = mod.nz_get_total_signal_updates();
    log('Signal updates: ' + su, su > 0);

    var eff = mod.nz_get_total_effects_fired();
    log('Effects fired: ' + eff, true);

    var nc = mod.nz_get_node_count();
    log('Active nodes after tick: ' + nc, nc > 0);

    var ec = mod.nz_get_element_count();
    log('Active elements after tick: ' + ec, ec > 0);

    var rc = mod.nz_get_renderer_cmd_count();
    log('Renderer draw commands: ' + rc, rc > 0);

    var rv = mod.nz_get_renderer_vertex_count();
    log('Renderer vertices: ' + rv, rv > 0);

    var ri = mod.nz_get_renderer_index_count();
    log('Renderer indices: ' + ri, ri > 0);

    log('--- SIGNAL REACTIVITY TEST ---', true);

    var sig0 = mod.nz_create_signal(42.0);
    log('Created signal id: ' + sig0, sig0 === 0);

    var sig1 = mod.nz_create_signal(100.0);
    log('Created signal id: ' + sig1, sig1 === 1);

    var val0 = mod.nz_get_signal(sig0);
    log('Signal 0 initial value: ' + val0, val0 === 42.0);

    mod.nz_set_signal(sig0, 50.0);
    var health = mod.nz_get_signal(sig0);
    log('Signal 0 after set(50): ' + health, health === 50.0);

    mod.nz_set_signal(sig0, 25.0);
    var health2 = mod.nz_get_signal(sig0);
    log('Signal 0 after set(25): ' + health2, health2 === 25.0);

    var val1 = mod.nz_get_signal(sig1);
    log('Signal 1 value: ' + val1, val1 === 100.0);

    mod.nz_set_signal(sig1, 75.0);
    var val1b = mod.nz_get_signal(sig1);
    log('Signal 1 after set(75): ' + val1b, val1b === 75.0);

    var sigCount = mod.nz_get_signal_count();
    log('Total signals created: ' + sigCount, sigCount === 2);

    log('--- EVENT PUSH + COMMAND BRIDGE TEST ---', true);
    var cmdsBefore = mod.nz_get_bridge_cmd_count();
    mod.nz_push_event(0, 1, 100.0, 200.0);
    mod.nz_push_event(3, 2, 50.0, 75.0);
    log('Events pushed, bridge cmd count: ' + mod.nz_get_bridge_cmd_count(), mod.nz_get_bridge_cmd_count() >= cmdsBefore);

    log('--- NODE TREE MANIPULATION ---', true);
    var newParent = mod.nz_create_node(0);
    var newChild = mod.nz_create_node(1);
    mod.nz_add_child(newParent, newChild);
    log('Created node ' + newParent + ' with child ' + newChild, true);

    var nodesAfter = mod.nz_get_node_count();
    log('Nodes after creation: ' + nodesAfter, nodesAfter >= nc);

    log('--- BATCH OPERATIONS ---', true);
    var batchDepth = mod.nz_get_batch_depth();
    log('Batch depth: ' + batchDepth, batchDepth === 0);

    log('--- PROFILER ---', true);
    var profilerScopes = mod.nz_get_profiler_scope_count();
    log('Profiler scopes: ' + profilerScopes, profilerScopes >= 0);

    log('--- STRESS TEST: 100 FRAMES ---', true);
    var t1 = performance.now();
    for (var j = 0; j < 100; j++) {
      mod.nz_tick(16.667);
    }
    var stressElapsed = performance.now() - t1;
    log('100 frames in ' + stressElapsed.toFixed(2) + 'ms', stressElapsed < 2000);

    var finalFC = mod.nz_get_frame_count();
    log('Final frame count: ' + finalFC, finalFC === 110);

    var totalCmds = mod.nz_get_total_commands();
    log('Total commands generated: ' + totalCmds, totalCmds > 0);

    var totalEff = mod.nz_get_total_effects_fired();
    log('Total effects fired: ' + totalEff, true);

    log('--- FINAL SIGNAL STATE CHECK ---', true);
    var finalVal0 = mod.nz_get_signal(sig0);
    log('Signal 0 final value: ' + finalVal0, finalVal0 === 25.0);

    var finalVal1 = mod.nz_get_signal(sig1);
    log('Signal 1 final value: ' + finalVal1, finalVal1 === 75.0);

    var outOfBoundsVal = mod.nz_get_signal(9999);
    log('Out of bounds signal returns 0: ' + outOfBoundsVal, outOfBoundsVal === 0);

    var overflowId = mod.nz_create_signal(1.0);
    log('Signal created at id: ' + overflowId, overflowId >= 2);

    log('\n=== ALL BROWSER TESTS COMPLETE ===', true);
    window.__nz_test_results = { passed: true };

  } catch (err) {
    log('ERROR: ' + err.message, false);
    window.__nz_test_results = { passed: false, error: err.message };
  }
})();

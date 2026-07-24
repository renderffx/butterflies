# NullZig

**HPC Reactive UI Framework** — Zig + WebAssembly + WebGPU

Zero-alloc core · SIMD math · Lock-free threading · Reactive signals · Bare-metal WASM

[![CI](https://github.com/nullzig/nullzig/actions/workflows/ci.yml/badge.svg)](https://github.com/nullzig/nullzig/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## Overview

NullZig is a high-performance reactive UI framework that compiles to WebAssembly and renders via WebGPU. It is designed for applications that need:

- **Zero allocations** at runtime (slab + arena allocators)
- **SIMD-accelerated** math (Vec2/Vec3/Vec4/Mat4)
- **Lock-free** SPSC message passing between threads
- **Reactive signal graph** with automatic dirty tracking
- **Sub-millisecond** frame budgets

The Zig core compiles to a ~2MB WASM binary (`ReleaseSmall`) and is driven by a vanilla JavaScript frontend with WebGPU rendering.

## Architecture

```
┌─────────────────────────────────────────────────────┐
│                   Browser (JS)                      │
│  ┌───────────┐  ┌────────────┐  ┌────────────────┐ │
│  │ index.html│  │framework.js│  │   sw.js (SW)   │ │
│  └───────────┘  └─────┬──────┘  └────────────────┘ │
│                       │ WASM imports                 │
├───────────────────────┼─────────────────────────────┤
│                 WASM Binary                         │
│  ┌──────────┐  ┌──────┴─────┐  ┌─────────────────┐ │
│  │ signals  │  │ wasm_entry │  │   WebGPU bridge  │ │
│  │ effects  │  │            │  │                  │ │
│  │ batching │  └────────────┘  └─────────────────┘ │
│  └──────────┘                                       │
│  ┌──────────┐  ┌────────────┐  ┌─────────────────┐ │
│  │  math    │  │  memory    │  │   threading     │ │
│  │ (SIMD)   │  │ (slab/arena)│  │  (lock-free)   │ │
│  └──────────┘  └────────────┘  └─────────────────┘ │
└─────────────────────────────────────────────────────┘
```

## Quick Start

### Prerequisites

- [Zig 0.13.0](https://ziglang.org/download/)
- [Bun](https://bun.sh/) (runtime + package manager)
- A browser with WebGPU support (Chrome 113+, Edge 113+)

### Build & Run

```bash
# Install dependencies
bun install

# Build WASM binary (ReleaseSmall)
zig build wasm-browser

# Start dev server
bun run dev

# Open http://localhost:8080
```

### Build Commands

| Command                             | Mode         | Description                           |
| ----------------------------------- | ------------ | ------------------------------------- |
| `zig build`                         | Debug        | Build debug binary with safety checks |
| `zig build -Doptimize=ReleaseFast`  | ReleaseFast  | Aggressive optimization, no safety    |
| `zig build -Doptimize=ReleaseSafe`  | ReleaseSafe  | Optimized with safety checks          |
| `zig build -Doptimize=ReleaseSmall` | ReleaseSmall | Optimized for binary size             |
| `zig build wasm-browser`            | ReleaseSmall | Build browser WASM (primary target)   |
| `zig build wasm-dev`                | Debug        | Build browser WASM (fast iteration)   |
| `zig build wasm`                    | ReleaseFast  | Build WASM32-WASI target              |
| `zig build run`                     | Debug        | Run native benchmark (500 ticks)      |
| `zig build test`                    | Debug        | Run all unit + integration tests      |
| `zig build test-perf`               | ReleaseFast  | Run tests in ReleaseFast mode         |
| `zig build bench`                   | ReleaseFast  | Run benchmark suite                   |

### Bun Scripts

| Script                     | Description                                 |
| -------------------------- | ------------------------------------------- |
| `bun run dev`              | Start dev server on port 8080               |
| `bun run build:prod`       | Build WASM + start production server        |
| `bun run build:prod:check` | Build with WASM size budget enforcement     |
| `bun run serve:prod`       | Serve production build on port 8443 (HTTPS) |
| `bun run test:e2e`         | Run Playwright E2E tests                    |
| `bun run test:edge`        | Run browser edge-case tests                 |
| `bun run test:integration` | Run full architecture integration tests     |
| `bun run lint`             | Run ESLint on browser code                  |
| `bun run quality`          | Full quality gate (all checks)              |
| `bun run qa`               | QA checklist validator                      |
| `bun run metrics`          | Quality metrics dashboard                   |
| `bun run deploy:check`     | Pre-deploy validation (quality gate)        |
| `bun run deploy:preview`   | Deploy preview (Vercel/Netlify)             |

## Modules

| Category       | Modules                                                                         | Description                                              |
| -------------- | ------------------------------------------------------------------------------- | -------------------------------------------------------- |
| **Reactivity** | Signal (8 types), EffectSystem (4096), DirtyTracker (bitvec), NodeTree          | Reactive signal graph with automatic dependency tracking |
| **ECS**        | EntityRegistry (recycling), SparseSet, SlotMap (generational handles)           | Entity Component System for UI tree management           |
| **Threading**  | LockFreeQueue (SPSC), WebWorkerPool (2 workers), WorkerPool                     | Lock-free message passing for multi-threaded work        |
| **Memory**     | Slab allocator, ArenaAllocator (block bump), StringIntern (FNV-1a), TypedSlab   | Zero-allocation memory management                        |
| **Rendering**  | Renderer (batched quads), GpuDevice (WebGPU resources), WasmGpuBridge           | WebGPU rendering pipeline with SDF primitives            |
| **Math**       | SIMD Vec2, Vec3, Vec4, Mat4                                                     | SIMD-accelerated linear algebra                          |
| **Scheduling** | FrameScheduler (fixed timestep, 8 systems), EventLoop (timers + tasks)          | Frame scheduling with fixed timestep                     |
| **Bridge**     | JsBridge (events + commands), WasmMemory (pages), Console, PerfNow, WasmTimer   | WASM-JS interop layer                                    |
| **Profiling**  | Profiler (scoped hot-path), Benchmark (stats + sampling), Batch (LIFO + nested) | Performance measurement tools                            |

## WASM API

The WASM binary exposes the following functions via `extern` exports:

### Lifecycle

```c
nz_init()                          // Initialize framework
nz_tick(dt: f32)                   // Advance simulation by dt seconds
nz_set_canvas_size(w: f32, h: f32) // Set canvas dimensions
nz_set_mouse(x: f32, y: f32)      // Update mouse position
```

### Signals

```c
nz_create_signal(initial: f32) -> u32   // Create signal, returns ID
nz_set_signal(id: u32, value: f32)      // Update signal value
nz_get_signal(id: u32) -> f32           // Read signal value
nz_get_signal_count() -> u32            // Total signals created
nz_get_signal_version(id: u32) -> u32   // Signal change version
```

### Nodes & Tree

```c
nz_create_node(type_id: u32) -> u32     // Create UI node
nz_add_child(parent: u32, child: u32)   // Attach child to parent
nz_set_node_text(id: u32, ptr, len)     // Set node text content
nz_set_node_style_bg(id, r, g, b, a)    // Set background color
nz_set_node_style_size(id, w, h)        // Set dimensions
nz_set_node_style_radius(id, r)         // Set border radius
nz_set_node_visible(id, visible)        // Toggle visibility
```

### Events

```c
nz_push_event(type, target, x, y)       // Push input event
nz_push_event_ex(type, target, x, y,    // Extended event with key/scroll
                 key_code, dx, dy, mod)
nz_pop_command_type() -> u32            // Pop next command type
```

### Telemetry

```c
nz_get_frame_count() -> u32
nz_get_fps() -> f64
nz_get_renderer_vertex_count() -> u32
nz_get_renderer_index_count() -> u32
nz_get_renderer_cmd_count() -> u32
nz_get_element_count() -> u32
nz_get_node_count() -> u32
nz_get_style_count() -> u32
nz_get_render_cmd_count() -> u32
nz_get_bridge_cmd_count() -> u32
nz_get_total_commands() -> u32
nz_get_total_signal_updates() -> u32
nz_get_total_effects_fired() -> u32
nz_get_batch_depth() -> u32
nz_get_profiler_scope_count() -> u32
nz_get_hover_entity() -> u32
nz_get_focus_entity() -> u32
nz_get_selected_card() -> u32
nz_get_active_tab() -> u32
```

## Project Structure

```
nullzig/
├── src/
│   ├── main.zig              # Native benchmark entry point
│   ├── root.zig              # Module re-exports
│   ├── tests.zig             # Unit + integration tests
│   ├── wasm_entry.zig        # WASM entry point (all nz_* exports)
│   ├── core/                 # signal, effect, batch, event_loop, slot_map,
│   │                         # profiler, ecs, benchmark, frame_scheduler
│   ├── reactivity/           # node_tree, dirty_tracker
│   ├── primitives/           # element_pool
│   ├── renderer/             # webgpu, gpu_render, webgpu_api
│   ├── threading/            # lockfree_queue, worker_pool, web_workers
│   ├── memory/               # slab, arena, string_intern
│   ├── math/                 # simd (Vec2/Vec3/Vec4/Mat4)
│   ├── bridge/               # js_bridge
│   ├── wasm/                 # platform shims
│   └── ui/                   # style, layout, component, render_tree, event_dispatch
├── web/
│   ├── index.html            # Entry HTML (CSP hardened)
│   ├── framework.js          # Browser runtime + error boundaries
│   ├── sw.js                 # Service worker (offline support)
│   ├── shaders.wgsl          # WebGPU vertex/fragment shaders (SDF)
│   ├── glue.js               # Browser test harness
│   └── nullzig.d.ts          # TypeScript declarations
├── tests/
│   └── e2e.spec.js           # Playwright E2E tests
├── .github/workflows/ci.yml  # CI pipeline (lint, test, build, size check)
├── build.zig                 # Zig build system
├── nginx.conf                # Production nginx config
├── package.json              # npm scripts and dependencies
├── CHANGELOG.md              # Release history
└── LICENSE                   # MIT License
```

## Deployment

### Production Build

```bash
# Build with size budget enforcement (fails if > 2MB)
npm run build:prod:check

# The WASM binary is output to:
#   zig-out/wasm/nullzig-browser.wasm
```

### nginx

A production-ready `nginx.conf` is included with:

- Brotli/gzip compression
- WASM MIME type (`application/wasm`)
- Security headers (CSP, COOP, COEP)
- Service worker no-cache policy
- Static asset caching (1 year, immutable)
- SSL/TLS configuration

```bash
# Copy to nginx
cp nginx.conf /etc/nginx/sites-available/nullzig.conf
ln -s /etc/nginx/sites-available/nullzig.conf /etc/nginx/sites-enabled/
nginx -t && systemctl reload nginx
```

### Docker

```dockerfile
FROM nginx:alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY web/ /usr/share/nginx/html/
COPY zig-out/wasm/ /usr/share/nginx/html/wasm/
```

## Testing

```bash
# Unit tests (Zig)
zig build test

# Unit tests (ReleaseFast)
zig build test-perf

# E2E tests (Playwright)
npm run test:e2e

# E2E with UI
npm run test:e2e:ui

# Full CI suite
npm run deploy:check
```

## Browser Requirements

| Feature           | Requirement                       |
| ----------------- | --------------------------------- |
| WebGPU            | Chrome 113+, Edge 113+, Opera 99+ |
| WASM              | All modern browsers               |
| Service Workers   | All modern browsers               |
| SharedArrayBuffer | Requires COOP/COEP headers        |

## Performance

The framework targets sub-millisecond frame budgets with the following design principles:

- **Zero allocations** — Slab + arena allocators, no `malloc` at runtime
- **SIMD math** — Vec2/Vec3/Vec4/Mat4 operations use WASM SIMD instructions
- **Lock-free threading** — SPSC queue for cross-thread communication
- **Batched rendering** — Single WebGPU draw call per frame
- **Fixed timestep** — Deterministic simulation at 60Hz with interpolation
- **SDF primitives** — Rounded box rendering via signed distance fields

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/my-feature`)
3. Run tests (`zig build test && npm run test:e2e`)
4. Submit a pull request

### Code Style

- **Zig**: Follow standard Zig conventions (0.13.0)
- **JavaScript**: Vanilla JS (no transpilation), ESLint enforced
- **WGSL**: WebGPU Shading Language
- **Commits**: Conventional commits (`feat:`, `fix:`, `chore:`, etc.)

## License

[MIT](LICENSE)

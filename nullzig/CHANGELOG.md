# Changelog

All notable changes to Butterflies will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-07-21

### Added

- Production deployment configuration (nginx, service worker, offline support)
- Service worker with cache-first strategy for WASM assets
- WebGPU fallback detection and graceful error reporting
- Strict Content Security Policy with runtime validation
- OG/Twitter meta tags and PWA meta tags
- Production build pipeline (`npm run build:prod`)
- WASM binary size budget check in CI
- CI pipeline caching for Zig and npm artifacts
- CHANGELOG.md and LICENSE files
- Comprehensive README with architecture docs and deployment guide

### Changed

- Hardened `framework.js` with full error boundary and recovery
- Improved CSP headers in `index.html`
- Enhanced `package.json` scripts for production workflows
- CI pipeline now caches Zig compiler and npm dependencies

### Fixed

- NaN/Inf propagation in `nz_set_canvas_size` edge cases
- Signal overflow sentinel consistently returns `0xFFFFFFFF`

## [0.1.0] - 2026-07-20

### Added

- Initial release of Butterflies HPC Reactive UI Framework
- 22 core modules: Signal, EffectSystem, DirtyTracker, NodeTree, ElementPool, Renderer, GpuDevice, WasmGpuBridge, LockFreeQueue, WebWorkerPool, WorkerPool, SlabAllocator, ArenaAllocator, StringIntern, TypedSlab, JsBridge, WasmMemory, Console, PerfNow, WasmTimer, FrameScheduler, EventLoop
- 5 UI modules: StyleStore, LayoutEngine, ComponentStore, RenderTree, EventDispatch
- WASM browser build with WebGPU rendering pipeline
- SDF rounded-box shader with anti-aliasing
- Reactive signal system with subscriber notification
- ECS with entity recycling and sparse sets
- SIMD math library (Vec2, Vec3, Vec4, Mat4)
- Lock-free SPSC queue
- Scoped profiler with hot-path tracking
- Unit, integration, and E2E test suites
- CI pipeline with lint, test, build, and benchmark stages
- Benchmark entry point exercising all 22 modules

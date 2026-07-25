/**
 * Butterflies WASM Bridge TypeScript Declarations
 *
 * These declarations describe the exported WASM functions
 * available from butterflies-browser.wasm
 */

export interface ButterfliesExports {
  // Core lifecycle
  nz_init(): void;
  nz_tick(dt: number): void;
  nz_set_canvas_size(width: number, height: number): void;
  nz_set_mouse(x: number, y: number): void;

  // Memory access
  nz_get_vertex_buffer_ptr(): number;
  nz_get_index_buffer_ptr(): number;

  // Frame info
  nz_get_frame_count(): number;
  nz_get_fps(): number;

  // Renderer stats
  nz_get_renderer_vertex_count(): number;
  nz_get_renderer_index_count(): number;
  nz_get_renderer_cmd_count(): number;
  nz_get_render_cmd_count(): number;

  // UI stats
  nz_get_element_count(): number;
  nz_get_node_count(): number;
  nz_get_style_count(): number;

  // Signal system
  nz_create_signal(initial: number): number;
  nz_set_signal(id: number, value: number): void;
  nz_get_signal(id: number): number;
  nz_get_signal_count(): number;
  nz_get_signal_version(id: number): number;

  // Node tree
  nz_create_node(type_id: number): number;
  nz_add_child(parent_id: number, child_id: number): void;
  nz_set_node_text(node_id: number, text_ptr: number, text_len: number): void;
  nz_set_node_style_bg(node_id: number, r: number, g: number, b: number, a: number): void;
  nz_set_node_style_size(node_id: number, w: number, h: number): void;
  nz_set_node_style_radius(node_id: number, radius: number): void;
  nz_set_node_visible(node_id: number, visible: number): void;

  // Event bridge
  nz_push_event(event_type: number, target_id: number, x: number, y: number): void;
  nz_push_event_ex(event_type: number, target_id: number, x: number, y: number, key_code: number, delta_x: number, delta_y: number, modifiers: number): void;
  nz_pop_command_type(): number;
  nz_get_bridge_cmd_count(): number;

  // Interaction state
  nz_get_hover_entity(): number;
  nz_get_focus_entity(): number;
  nz_get_selected_card(): number;
  nz_get_active_tab(): number;

  // Stats
  nz_get_total_commands(): number;
  nz_get_total_signal_updates(): number;
  nz_get_total_effects_fired(): number;
  nz_get_batch_depth(): number;
  nz_get_profiler_scope_count(): number;

  // WASM memory
  memory: WebAssembly.Memory;
}

export interface ButterfliesTestResults {
  passed: boolean;
  error?: string;
}

declare global {
  interface Window {
    __nz_test_results?: ButterfliesTestResults;
  }
}

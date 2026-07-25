Feature: WASM Entry Point
  As a framework user
  I want the WASM module to expose all required functions
  So that the browser can initialize and run the framework

  Background:
    Given the WASM module is loaded in the browser

  Scenario: All required exports exist
    Then the module should export nz_init
    And the module should export nz_tick
    And the module should export nz_set_canvas_size
    And the module should export nz_set_mouse
    And the module should export nz_get_frame_count
    And the module should export nz_get_renderer_vertex_count
    And the module should export nz_get_renderer_index_count
    And the module should export nz_get_renderer_cmd_count
    And the module should export nz_get_element_count
    And the module should export nz_get_node_count
    And the module should export nz_get_style_count
    And the module should export nz_get_render_cmd_count
    And the module should export nz_push_event
    And the module should export nz_pop_command_type
    And the module should export nz_get_bridge_cmd_count
    And the module should export nz_get_total_commands
    And the module should export nz_get_total_signal_updates
    And the module should export nz_get_total_effects_fired
    And the module should export nz_get_fps
    And the module should export nz_create_signal
    And the module should export nz_set_signal
    And the module should export nz_get_signal
    And the module should export nz_get_signal_count
    And the module should export nz_get_signal_version
    And the module should export nz_create_node
    And the module should export nz_add_child
    And the module should export nz_set_node_text
    And the module should export nz_set_node_style_bg
    And the module should export nz_set_node_style_size
    And the module should export nz_set_node_style_radius
    And the module should export nz_set_node_visible
    And the module should export nz_get_batch_depth
    And the module should export nz_get_profiler_scope_count
    And the module should export nz_push_event_ex
    And the module should export nz_get_hover_entity
    And the module should export nz_get_focus_entity
    And the module should export nz_get_selected_card
    And the module should export nz_get_active_tab

  Scenario: Initialization sequence
    When nz_init is called
    Then the frame count should be 0
    And the element count should be greater than 0
    And the node count should be greater than 0

  Scenario: Frame tick increments count
    When nz_init is called
    And nz_tick is called with dt 16.667
    Then the frame count should be 1
    When nz_tick is called with dt 16.667
    Then the frame count should be 2

  Scenario: Canvas size can be set
    When nz_init is called
    And nz_set_canvas_size is called with 1920 and 1080
    Then no error should occur

  Scenario: Mouse position can be set
    When nz_init is called
    And nz_set_mouse is called with 100 and 200
    Then no error should occur

  Scenario: Signal operations through WASM
    When nz_init is called
    And I create a signal through WASM with value 42.0
    Then the signal count should be greater than 0
    When I set the signal through WASM to 99.0
    And I get the signal through WASM
    Then the value should be 99.0

  Scenario: Node operations through WASM
    When nz_init is called
    And I create a node through WASM
    Then the node count should be greater than 0
    When I add a child to the node through WASM
    Then no error should occur

  Scenario: Event push through WASM
    When nz_init is called
    And I push an event through WASM with type 0, target 1, x 10, y 20
    Then no error should occur

  Scenario: 100 frame stress test
    When nz_init is called
    And I tick 100 frames through WASM
    Then the frame count should be 100
    And the renderer should have produced vertices
    And the renderer should have produced indices
    And the renderer should have produced commands

  Scenario: WASM memory is available
    Then the WASM memory should be accessible
    And the memory should be at least 1 page

  Scenario: WASM binary is within size budget
    Then the WASM binary should be less than 2MB

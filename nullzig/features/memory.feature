Feature: Memory Management
  As a framework developer
  I want zero-allocation memory management
  So that the framework runs without runtime allocations

  Background:
    Given fresh memory allocators are initialized

  Scenario: Arena allocator basic allocation
    When I allocate 64 bytes from the arena
    Then the allocation should succeed
    And the pointer should be aligned to 8 bytes

  Scenario: Arena allocator bulk reset
    When I allocate 1024 bytes from the arena
    And I reset the arena
    Then the arena should be empty

  Scenario: Slab allocator insert and get
    When I insert value 42 into the slab
    Then getting the handle should return 42

  Scenario: Slab allocator remove
    When I insert value 42 into the slab
    And I remove the handle from the slab
    Then getting the handle should return null

  Scenario: Slab double-free detection
    When I insert value 42 into the slab
    And I remove the handle from the slab
    And I attempt to remove the same handle again
    Then it should detect the double-free

  Scenario: String interning
    When I intern string "hello"
    And I intern string "world"
    Then interning "hello" again should return the same handle
    And the two handles should be different

  Scenario: String interning collision
    When I intern 100 different strings
    Then all handles should be unique

  Scenario: SlotMap insert and get
    When I insert value 99 into the slot map
    Then getting the handle should return 99
    And the generation should be 0

  Scenario: SlotMap generation tracking
    When I insert value 42 into the slot map
    And I remove the slot
    When I insert value 55 into the slot map at the same slot
    Then the generation should be 1

  Scenario Outline: Slab allocator with <count> items
    When I insert <count> items into the slab
    Then all items should be retrievable
    And no item should be null

    Examples:
      | count |
      | 16    |
      | 64    |
      | 256   |
      | 512   |

  Scenario: WASM memory page allocation
    When I initialize WASM memory with 2 pages
    Then the memory size should be 131072 bytes
    When I write bytes to offset 0
    And I read bytes from offset 0
    Then the read-back should match

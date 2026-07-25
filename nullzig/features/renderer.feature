Feature: GPU Renderer
  As a framework developer
  I want a batched quad renderer that generates vertex and index buffers
  So that WebGPU can efficiently draw the UI

  Background:
    Given a fresh renderer is initialized

  Scenario: Begin and end frame
    When I begin a render frame
    Then the vertex count should be 0
    And the index count should be 0
    And the command count should be 0

  Scenario: Push a single quad
    When I begin a render frame
    And I push a quad at (10, 20) with size (100, 50)
    Then the vertex count should be 4
    And the index count should be 6

  Scenario: Push multiple quads
    When I begin a render frame
    And I push 10 quads
    Then the vertex count should be 40
    And the index count should be 60

  Scenario: Push quad with corner radius
    When I begin a render frame
    And I push a quad with corner radius 8.0
    Then the quad should be in the vertex buffer

  Scenario: Push quad with color
    When I begin a render frame
    And I push a quad with color (1.0, 0.5, 0.2, 1.0)
    Then the quad should be in the vertex buffer

  Scenario: Frame reset between begin/end
    When I begin a render frame
    And I push 5 quads
    When I end the render frame
    And I begin a render frame
    Then the vertex count should be 0
    And the index count should be 0

  Scenario: GPU renderer shadow pass
    When I begin a GPU render frame
    And I push a quad with shadow at (50, 50) size (100, 100)
    Then the vertex count should be greater than 4
    And the command count should be greater than 0

  Scenario Outline: Renderer with <count> quads
    When I begin a render frame
    And I push <count> quads
    Then the vertex count should be <vertex_count>
    And the index count should be <index_count>

    Examples:
      | count | vertex_count | index_count |
      | 1     | 4            | 6           |
      | 10    | 40           | 60          |
      | 50    | 200          | 300         |
      | 100   | 400          | 600         |

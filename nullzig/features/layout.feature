Feature: Layout Engine
  As a framework developer
  I want a flexbox layout engine
  So that UI elements are positioned correctly in all screen sizes

  Background:
    Given a fresh layout engine is initialized with root size 1920x1080

  Scenario: Single element fills root
    When I create a container with fill width and height
    And I compute layout
    Then the container should occupy the full root area

  Scenario: Row layout
    When I create a root container with row direction
    And I add a child with width 200 and height 100
    And I add a child with width 200 and height 100
    And I compute layout
    Then the children should be positioned side by side

  Scenario: Column layout
    When I create a root container with column direction
    And I add a child with width 100 and height 50
    And I add a child with width 100 and height 50
    And I compute layout
    Then the children should be stacked vertically

  Scenario: Flex grow distribution
    When I create a root container with row direction
    And I add a child with flex grow 1
    And I add a child with flex grow 2
    And I compute layout
    Then the second child should be twice as wide as the first

  Scenario: Fixed pixel sizes
    When I create a container with width 300 and height 200
    And I compute layout
    Then the container should have width 300 and height 200

  Scenario: Hit testing
    When I create a container at position (100, 100) with size (200, 100)
    And I compute layout
    Then hit testing at (150, 150) should hit the container
    And hit testing at (50, 50) should miss

  Scenario: Nested containers
    When I create a root container with row direction
    And I add a child with width 400 and height 300
    And I add a nested child with width 100 and height 50 inside the child
    And I compute layout
    Then the nested child should be positioned inside the parent

  Scenario: Zero-sized container
    When I create a container with width 0 and height 0
    And I compute layout
    Then the container should exist but be invisible

  Scenario: Very large root size
    Given a fresh layout engine is initialized with root size 7680x4320
    When I create a container with fill width and height
    And I compute layout
    Then the container should occupy the full root area

  Scenario: Small root size
    Given a fresh layout engine is initialized with root size 320x240
    When I create a container with fill width and height
    And I compute layout
    Then the container should occupy the full root area

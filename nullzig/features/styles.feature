Feature: UI Style System
  As a framework developer
  I want a style store with flexbox properties
  So that UI elements are styled consistently

  Background:
    Given a fresh style store is initialized

  Scenario: Create a default style
    When I create a style
    Then the style should have default flexbox values
    And the direction should be column
    And the background should be transparent

  Scenario: Set flexbox direction
    When I create a style
    And I set direction to row
    Then the direction should be row

  Scenario: Set pixel dimensions
    When I create a style
    And I set width to 200 pixels
    And I set height to 100 pixels
    Then the width should be 200 pixels
    And the height should be 100 pixels

  Scenario: Set fill dimensions
    When I create a style
    And I set width to fill
    And I set height to fill
    Then the width should be fill
    And the height should be fill

  Scenario: Set background color
    When I create a style
    And I set background to RGB(255, 128, 0)
    Then the background should be RGB(255, 128, 0)

  Scenario: Set border radius
    When I create a style
    And I set border radius to 8
    Then the border radius should be 8

  Scenario: Set margin and padding
    When I create a style
    And I set margin to Rect(10, 10, 10, 10)
    And I set padding to Rect(5, 5, 5, 5)
    Then the margin should be Rect(10, 10, 10, 10)
    And the padding should be Rect(5, 5, 5, 5)

  Scenario: Set opacity
    When I create a style
    And I set opacity to 0.5
    Then the opacity should be 0.5

  Scenario: Set z-index
    When I create a style
    And I set z-index to 10
    Then the z-index should be 10

  Scenario: Style overflow handling
    When I create a style
    And I set overflow to hidden
    Then the overflow should be hidden

  Scenario Outline: Style store capacity with <count> styles
    When I create <count> styles
    Then all styles should be valid

    Examples:
      | count |
      | 100   |
      | 512   |
      | 1024  |
      | 2048  |

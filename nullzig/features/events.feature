Feature: Event Dispatch System
  As a framework developer
  I want an event dispatch system with bubbling
  So that UI interactions are handled correctly

  Background:
    Given a fresh event dispatch system is initialized

  Scenario: Register and fire click event
    When I create a button element
    And I register a click handler on the button
    And I push a click event on the button
    And I process the event queue
    Then the click handler should have been called 1 time

  Scenario: Event bubbling through parent chain
    When I create a root container
    And I add a child container to the root
    And I add a button to the child
    And I register click handlers on root, child, and button
    And I push a click event on the button
    And I process the event queue
    Then the button handler should have been called 1 time
    And the child handler should have been called 1 time
    And the root handler should have been called 1 time

  Scenario: Hover enter and exit
    When I create two panels side by side
    And I register hover enter and exit handlers on panel A
    And I update hover to panel A
    Then the hover enter count should be 1
    When I update hover to panel B
    Then the hover exit count should be 1

  Scenario: Multiple events in queue
    When I create a button element
    And I register a click handler on the button
    And I push 5 click events on the button
    And I process the event queue
    Then the click handler should have been called 5 times

  Scenario: Event with coordinates
    When I create a button element
    And I register a click handler on the button
    And I push a click event at (100, 200) on the button
    And I process the event queue
    Then the click handler should have been called 1 time

  Scenario: No handler registered
    When I create a button element
    And I push a click event on the button
    And I process the event queue
    Then no error should occur

  Scenario: Focus and blur events
    When I create a button element
    And I register focus and blur handlers on the button
    And I push a focus event on the button
    And I process the event queue
    Then the focus handler should have been called 1 time
    When I push a blur event on the button
    And I process the event queue
    Then the blur handler should have been called 1 time

  Scenario: Event dispatch with empty queue
    When I process the event queue
    Then no error should occur
    And nothing should happen

  Scenario: Deep parent chain bubbling
    When I create a chain of 5 nested containers
    And I register click handlers on all containers
    And I push a click event on the innermost container
    And I process the event queue
    Then all 5 handlers should have been called once

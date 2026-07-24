Feature: Reactive Signal System
  As a framework developer
  I want a reactive signal system that tracks value changes
  So that effects can automatically re-run when dependencies change

  Background:
    Given a fresh signal system is initialized

  Scenario: Create and read a signal
    When I create a signal with initial value 42.0
    Then the signal should have id 0
    And reading the signal should return 42.0
    And the signal version should be 0

  Scenario: Update a signal value
    When I create a signal with initial value 0.0
    And I set the signal to 100.0
    Then reading the signal should return 100.0
    And the signal version should increment to 1

  Scenario: Signal overflow protection
    Given the signal pool has 0 remaining capacity
    When I attempt to create a new signal with value 1.0
    Then the returned id should be 0xFFFFFFFF (sentinel)
    And reading the sentinel signal should return 0

  Scenario: Out-of-bounds signal access
    When I read signal at index 9999
    Then the result should be 0

  Scenario: Signal version tracking
    When I create a signal with initial value 10.0
    And I read the signal version
    Then the version should be 0
    When I set the signal to 20.0
    And I read the signal version
    Then the version should be 1

  Scenario: Multiple signals are independent
    When I create a signal with initial value 1.0
    And I create a signal with initial value 2.0
    Then reading signal 0 should return 1.0
    And reading signal 1 should return 2.0
    When I set signal 0 to 99.0
    Then reading signal 0 should return 99.0
    And reading signal 1 should return 2.0

  Scenario: Signal with extreme values
    When I create a signal with initial value 0.0
    And I set the signal to 3.4028235e+38
    Then reading the signal should return 3.4028235e+38
    When I set the signal to -3.4028235e+38
    Then reading the signal should return -3.4028235e+38

  Scenario: Signal NaN handling
    When I create a signal with initial value 0.0
    And I set the signal to NaN
    Then reading the signal should be NaN
    And the signal version should increment

  Scenario: Signal zero value
    When I create a signal with initial value 0.0
    Then reading the signal should return 0.0
    When I set the signal to 0.0
    Then reading the signal should return 0.0
    And the signal version should increment

  Scenario Outline: Signal stress test with <count> signals
    When I create <count> signals with sequential values
    Then all signals should have unique ids
    And reading each signal should return its initial value

    Examples:
      | count  |
      | 16     |
      | 64     |
      | 256    |
      | 1024   |
      | 4096   |

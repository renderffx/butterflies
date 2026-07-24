Feature: Effect System
  As a framework developer
  I want an effect system that tracks signal dependencies
  So that UI updates happen automatically when state changes

  Background:
    Given a fresh effect system is initialized

  Scenario: Create an effect
    When I create an effect
    Then the effect should have a valid id
    And the effect state should be clean

  Scenario: Track signal dependency
    When I create an effect
    And I track signal version 0 on the effect
    Then the effect should track the dependency

  Scenario: Notify effect becomes dirty
    When I create an effect
    And I track signal version 0 on the effect
    And I notify the effect system of signal 0 change
    Then the effect state should be dirty

  Scenario: Flush clears dirty effects
    When I create an effect
    And I track signal version 0 on the effect
    And I notify the effect system of signal 0 change
    And I flush the effect system
    Then the effect state should be clean

  Scenario: Multiple dependencies
    When I create an effect
    And I track signal version 0 on the effect
    And I track signal version 1 on the effect
    And I notify the effect system of signal 0 change
    Then the effect state should be dirty
    And I notify the effect system of signal 1 change
    Then the effect state should still be dirty

  Scenario: Effect overflow protection
    Given the effect pool is full
    When I attempt to create a new effect
    Then the returned effect id should be sentinel

  Scenario Outline: Effect with <count> dependencies
    When I create an effect
    And I track <count> signal versions on the effect
    Then the effect should track all dependencies
    When I notify the effect system of signal 0 change
    Then the effect state should be dirty

    Examples:
      | count |
      | 1     |
      | 8     |
      | 16    |
      | 32    |

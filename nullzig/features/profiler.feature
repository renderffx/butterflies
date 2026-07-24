Feature: Profiler
  As a framework developer
  I want scoped profiling
  So that I can identify performance bottlenecks

  Background:
    Given a fresh profiler is initialized

  Scenario: Begin and end a scope
    When I begin scope "test"
    And I end the scope
    Then the scope count should be 1

  Scenario: Multiple scopes
    When I begin scope "scope_a"
    And I end the scope
    When I begin scope "scope_b"
    And I end the scope
    Then the scope count should be 2

  Scenario: Nested scopes
    When I begin scope "outer"
    When I begin scope "inner"
    And I end the scope
    And I end the scope
    Then the scope count should be 2

  Scenario Outline: Profiler with <count> scopes
    When I begin <count> scopes sequentially
    Then the scope count should be <count>

    Examples:
      | count |
      | 10    |
      | 50    |
      | 100   |
      | 256   |

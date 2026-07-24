Feature: Benchmark System
  As a framework developer
  I want a statistical benchmarking system
  So that I can measure and compare performance

  Background:
    Given a fresh benchmark is initialized

  Scenario: Start and end a sample
    When I start a benchmark sample
    And I end the benchmark sample
    Then the sample count should be 1

  Scenario: Multiple samples
    When I start and end 10 benchmark samples
    Then the sample count should be 10

  Scenario: Mean calculation
    When I start and end 100 benchmark samples
    Then the mean should be greater than 0

  Scenario: Median calculation
    When I start and end 100 benchmark samples
    Then the median should be greater than 0

  Scenario Outline: Benchmark with <count> samples
    When I start and end <count> benchmark samples
    Then the sample count should be <count>
    And the mean should be greater than 0

    Examples:
      | count |
      | 10    |
      | 50    |
      | 100   |
      | 1024  |

Feature: Frame Scheduler
  As a framework developer
  I want a fixed timestep frame scheduler
  So that game logic runs at a consistent rate

  Background:
    Given a fresh frame scheduler is initialized at 60fps

  Scenario: First update increments frame count
    When I update the scheduler with dt 0.016667
    Then the frame count should be 1

  Scenario: Multiple updates increment frame count
    When I update the scheduler with dt 0.016667
    And I update the scheduler with dt 0.016667
    And I update the scheduler with dt 0.016667
    Then the frame count should be 3

  Scenario: Large dt causes multiple fixed steps
    When I update the scheduler with dt 0.1
    Then the frame count should be greater than 1

  Scenario: Small dt doesn't advance
    When I update the scheduler with dt 0.001
    Then the frame count should be 0

  Scenario Outline: Scheduler handles <count> frames
    When I update the scheduler <count> times with dt 0.016667
    Then the frame count should be <count>

    Examples:
      | count |
      | 10    |
      | 60    |
      | 300   |
      | 1000  |

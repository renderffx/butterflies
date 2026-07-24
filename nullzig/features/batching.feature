Feature: Batch System
  As a framework developer
  I want batched updates that only flush at the outermost boundary
  So that intermediate state changes are invisible to effects

  Background:
    Given a fresh batch system is initialized

  Scenario: Single batch begin/end
    When I begin a batch
    Then batch depth should be 1
    When I end the batch
    Then batch depth should be 0

  Scenario: Nested batches only flush at depth 0
    When I begin a batch
    And I begin a batch
    Then batch depth should be 2
    When I end the batch
    Then batch depth should be 1
    When I end the batch
    Then batch depth should be 0

  Scenario: Triple nested batch
    When I begin a batch
    And I begin a batch
    And I begin a batch
    Then batch depth should be 3
    When I end the batch
    When I end the batch
    When I end the batch
    Then batch depth should be 0

  Scenario: Batch overflow protection
    Given the batch is at maximum depth
    When I begin a batch
    Then batch depth should remain at maximum
    When I end the batch
    Then batch depth should be at maximum minus one

  Scenario: Batch count tracks operations
    When I begin a batch
    Then the batch count should be 1
    When I end the batch
    Then the batch count should be 0

  Scenario: Multiple sequential batches
    When I begin a batch
    When I end the batch
    When I begin a batch
    When I end the batch
    When I begin a batch
    When I end the batch
    Then batch depth should be 0
    And the batch count should be 0

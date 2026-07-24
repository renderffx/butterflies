Feature: Threading Primitives
  As a framework developer
  I want lock-free threading primitives
  So that concurrent operations are safe and fast

  Background:
    Given fresh threading primitives are initialized

  Scenario: SPSC queue push and pop
    When I push value 42 to the lock-free queue
    And I pop from the lock-free queue
    Then the popped value should be 42

  Scenario: SPSC queue order preservation
    When I push values 1, 2, 3 to the lock-free queue
    And I pop all values from the queue
    Then the values should come out in order 1, 2, 3

  Scenario: SPSC queue empty pop
    When I pop from an empty lock-free queue
    Then the pop should return null

  Scenario: SPSC queue full push
    Given the lock-free queue is full
    When I push a value to the full queue
    Then the push should fail

  Scenario: SPSC queue capacity test
    Given a lock-free queue with capacity 1024
    When I push 1024 values to the queue
    Then the queue should be full
    When I pop all 1024 values
    Then all values should be retrieved in order

  Scenario: Worker pool state transitions
    When I start worker 0
    Then worker 0 should be in working state
    When I finish worker 0
    Then worker 0 should be in idle state

  Scenario: Event loop task enqueue
    When I enqueue a task to the event loop
    Then the pending task count should be 1
    When I enqueue another task
    Then the pending task count should be 2

  Scenario: Event loop timer
    When I add a timer to the event loop
    Then the timer count should be 1

  Scenario Outline: SPSC queue with <count> items
    When I push <count> sequential values to the queue
    And I pop all <count> values
    Then all values should be in correct sequential order

    Examples:
      | count  |
      | 16     |
      | 256    |
      | 1024   |
      | 4096   |

Feature: Entity Component System
  As a framework developer
  I want a fast ECS with sparse sets
  So that entities can be managed efficiently with O(1) component queries

  Background:
    Given a fresh ECS registry is initialized

  Scenario: Create an entity
    When I create an entity
    Then the entity should have a valid id
    And the entity should be alive

  Scenario: Set and check component
    When I create an entity
    And I set component 0 on the entity
    Then the entity should have component 0
    And the entity should not have component 1

  Scenario: Destroy an entity
    When I create an entity
    And I destroy the entity
    Then the entity should not be alive

  Scenario: Entity recycling
    When I create an entity
    And I record its id
    And I destroy the entity
    And I create another entity
    Then the new entity should have a different id

  Scenario: SparseSet insert and query
    When I insert entity 1 into sparse set with value 10.0
    And I insert entity 2 into sparse set with value 20.0
    Then querying entity 1 should return 10.0
    And querying entity 2 should return 20.0
    And querying entity 3 should return null

  Scenario: SparseSet remove
    When I insert entity 1 into sparse set with value 10.0
    And I remove entity 1 from sparse set
    Then querying entity 1 should return null

  Scenario Outline: ECS stress test with <count> entities
    When I create <count> entities
    Then all entities should be alive
    And the entity count should be <count>

    Examples:
      | count |
      | 64    |
      | 256   |
      | 1024  |

  Scenario: Multiple component bits
    When I create an entity
    And I set component 0 on the entity
    And I set component 1 on the entity
    And I set component 5 on the entity
    Then the entity should have component 0
    And the entity should have component 1
    And the entity should have component 5
    And the entity should not have component 3

  Scenario: Component mask is correct
    When I create an entity
    And I set component 0 on the entity
    And I set component 7 on the entity
    Then the component mask should have bits 0 and 7 set

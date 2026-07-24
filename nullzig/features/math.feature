Feature: SIMD Math
  As a framework developer
  I want SIMD-optimized math operations
  So that calculations are fast and accurate

  Background:
    Given fresh math types are available

  Scenario: Vec2 creation and access
    When I create Vec2(3.0, 4.0)
    Then the x component should be 3.0
    And the y component should be 4.0

  Scenario: Vec2 distance
    When I create Vec2(0.0, 0.0)
    And I calculate distance to Vec2(3.0, 4.0)
    Then the distance should be 5.0

  Scenario: Vec2 dot product
    When I calculate dot product of Vec2(1.0, 0.0) and Vec2(0.0, 1.0)
    Then the dot product should be 0.0

  Scenario: Vec3 creation
    When I create Vec3(1.0, 2.0, 3.0)
    Then the components should be (1.0, 2.0, 3.0)

  Scenario: Vec4 creation
    When I create Vec4(1.0, 2.0, 3.0, 4.0)
    Then the components should be (1.0, 2.0, 3.0, 4.0)

  Scenario: Mat4 identity
    When I create an identity Mat4
    Then the diagonal should be all 1.0
    And off-diagonal elements should be 0.0

  Scenario: Mat4 multiply by identity
    When I create a Mat4 with values
    And I multiply by identity Mat4
    Then the result should equal the original

  Scenario: Vec2 normalize
    When I create Vec2(3.0, 4.0)
    And I normalize the vector
    Then the length should be approximately 1.0

  Scenario: Vec2 lerp
    When I lerp from Vec2(0.0, 0.0) to Vec2(10.0, 10.0) at t=0.5
    Then the result should be Vec2(5.0, 5.0)

  Scenario: Vec2 clamp
    When I clamp Vec2(15.0, -5.0) to range [0, 10]
    Then the result should be Vec2(10.0, 0.0)

  Scenario: Rect creation
    When I create a Rect with all sides 10
    Then left, right, top, bottom should all be 10

  Scenario: Mat4 perspective projection
    When I create a perspective projection matrix
    Then the matrix should not be zero
    And the matrix should be non-singular

  Scenario: Mat4 orthographic projection
    When I create an orthographic projection matrix
    Then the matrix should not be zero
    And the matrix should be non-singular

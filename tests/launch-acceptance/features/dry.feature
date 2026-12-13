Feature: Explicit permission for a source provider
  @native_form
  Scenario Outline: The provider has a bounded native process
    When the operator runs the DRY trial with "<provider>" and "<permit>"
    Then the DRY diagnostic is "<diagnostic>" and the definition survives

    Examples:
      | provider      | permit     | diagnostic                                       |
      | probe@1       | exact      | none                                             |
      | probe@1       | enclosing  | install native providers outside the checkout    |
      | probe@1       | stale      | input digest mismatch                            |
      | probe@1       | wrong      | provider digest mismatch                         |
      | probe@1       | absent     | provider unavailable or permission missing       |
      | wait@1        | exact      | native provider timed out                        |
      | oversize@1    | exact      | provider unavailable, failed or exceeded a limit |
      | diagnostics@1 | exact      | provider unavailable, failed or exceeded a limit |

  @wasm_form
  Scenario: The program has no host
    When the operator runs the DRY trial with "probe@1" and "exact"
    Then the DRY diagnostic is "provider host unavailable" and the definition survives

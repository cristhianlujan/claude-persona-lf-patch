# Required judge before native admission

A new sandbox operation already registers the judge declared by the step. The admission transaction verifies the step, contract, criteria, active binding and judge against the proposed task before creating the execution. A missing or mismatched judge rolls back the transaction before the offer.

The verify_judge_binding fixture checks inactive binding, a missing judge code and altered criteria using temporary savepoints. Each probe must fail validation and restore the original rows. The existing native judge evaluates the one admitted step. This is an isolated qualification of new registrations. Historical records are outside its scope.

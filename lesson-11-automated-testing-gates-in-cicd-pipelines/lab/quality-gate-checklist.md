# Quality Gate Checklist

Use this checklist before enabling a testing-gated pipeline as a required check on a production repository.

## Required Controls

- [ ] Unit, integration, and E2E test jobs run independently (parallel where possible), each in its own job.
- [ ] The `deploy` job declares `needs: [unit-tests, integration-tests, e2e-tests]` so a single failing gate blocks deploy automatically.
- [ ] Every test job uploads results (JUnit XML or equivalent) as a build artifact on both pass and fail (`if: always()`).
- [ ] Integration tests run against real service containers or ephemeral resources for the dependencies they cover, not mocks.
- [ ] The E2E suite is scoped to critical user journeys only — not a full regression pass — so runtime stays reasonable.
- [ ] A failing test produces a non-zero exit code the workflow surfaces as a failed check (no `continue-on-error: true` on a gate job).
- [ ] Branch protection marks `unit-tests`, `integration-tests`, and `e2e-tests` as required status checks on the default branch.
- [ ] Flaky tests are quarantined or fixed, not silently skipped — a skipped gate is not a passed gate.

## Release Gate Evidence

| Evidence | Link or Value |
| -------- | ------------- |
| Passing run URL (all gates green) | |
| Blocked run URL (one gate red, deploy skipped) | |
| Unit test artifact (pass rate, count) | |
| Integration test artifact (pass rate, count) | |
| E2E test artifact (pass rate, count) | |
| Required branch protection check names | |

## Rollback Note

If a gate blocks a legitimate deploy because of a flaky or misconfigured test, do not disable the gate — fix or quarantine the specific test and re-run. If a bad deploy passed all gates and still broke production, that is a gate-coverage gap, not a reason to remove the gate: add a regression test at the tier that should have caught it (unit if it was pure logic, integration if it was a seam failure, E2E if it was a broken user journey) before reverting the change.

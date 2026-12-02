# UAT scenarios and results

Test data: the four files in [`sample-data/`](../sample-data). Expected results come from [`expected_issues.csv`](../sample-data/expected_issues.csv), written before the Flow was built.

## Data-quality checks

| # | Scenario | Example row | Expected | Result |
|---|---|---|---|---|
| 1 | ID with wrong check digit | HD-700103 | Blocking "invalid ID", row not loaded | ✅ Pass |
| 2 | ID sent without leading zero (`16784431`) | OF5500200 | Normalised to `016784431`, row loaded | ✅ Pass |
| 3 | ID with only 7 digits | SH/30408 | Blocking "invalid ID" | ✅ Pass |
| 4 | Missing agent number | HD-700106 | "Missing agent" (high), row still loaded | ✅ Pass |
| 5 | Missing end date | HD-700111 | Blocking "missing end date" | ✅ Pass |
| 6 | Impossible date `31/02/2027` | HD-700114 | Blocking "invalid date" | ✅ Pass |
| 7 | Premium `0 ₪` | HD-700126 | "Invalid premium" (medium), row loaded | ✅ Pass |
| 8 | Branch code `99` not in mapping table | OF5500212 | Blocking "unmapped code", owner: implementer | ✅ Pass |
| 9 | Same policy twice in one file | HD-700108 | Second row flagged "duplicate row", first row loaded | ✅ Pass |
| 10 | Same ID, different first name across sources (`בני` / `בנימין`) | OF5500208 | "Possible duplicate customer", row loaded | ✅ Pass |
| 11 | Negative pension balance | MS-880018 | Blocking "invalid balance" | ✅ Pass |

## Normalisation

| # | Scenario | Expected | Result |
|---|---|---|---|
| 12 | Three date formats (`DD/MM/YYYY`, `YYYY-MM-DD`, `DD.MM.YYYY`) | Parsed by the format configured on the source | ✅ Pass |
| 13 | Full name, last name first (`פרץ עמית`) | First name `עמית`, last name `פרץ` | ✅ Pass |
| 14 | First and last name in separate columns | Taken as-is | ✅ Pass |
| 15 | Premium `1,250 ₪` | `1250` | ✅ Pass |
| 16 | Status codes `A`, `C`, `בתוקף`, `לא בתוקף` | `פעילה` / `מבוטלת` | ✅ Pass |

## Unification and loading

| # | Scenario | Expected | Result |
|---|---|---|---|
| 17 | Customer appears in 3 carrier files + clearing house | One Contact with 3 policies and 1 pension product | ✅ Pass |
| 18 | Totals after all four files | 59 contacts, 90 policies, 36 pension products | ✅ Pass |
| 19 | Readiness per import | 75.0%, 80.0%, 86.7%, 89.5% | ✅ Pass |
| 20 | High management fee insight (> 0.5% of accumulation) | 4 products flagged | ✅ Pass |

## Controls

| # | Scenario | Expected | Result |
|---|---|---|---|
| 21 | Mark an import "complete" while it has an open blocking issue | Blocked by validation rule | ✅ Pass |
| 22 | Same, after the issue is marked fixed | Allowed | ❌ Failed on first run, ✅ after fix |

## Upload wizard

| # | Scenario | Expected | Result |
|---|---|---|---|
| 23 | Upload carrier C's file through the wizard | 30 rows, 4 issues, readiness 86.7%; existing policies updated, not duplicated | ✅ Pass |
| 24 | Choose a source that has no column mapping | Nothing loaded, clear error message, import marked "failed" | ❌ Failed on first run (marked "completed"), ✅ after fix |
| 25 | Apex test class: normal file, quoted comma, escaped quotes, missing file, missing mapping | 4/4 tests pass | ✅ Pass, 97% coverage |

**Defect found in #22:** the blocking-issue roll-up counted fixed issues too, so the import could never be completed. Fixed by filtering the roll-up to open and in-progress issues only.

**Defect found in #24:** the wizard set the import status from blocking issues only, so an import that loaded nothing was marked "completed". Fixed by adding a "failed" status when the Apex action returns an error, and a red banner on the result screen.

# Salesforce Data Intake Hub

**Onboarding a new insurance agency's data into a CRM: uploaded through a guided wizard, checked, cleaned, unified and scored for go-live readiness. Built on Salesforce with Flow, plus one small, tested Apex action.**

![Readiness dashboard](screenshots/01-dashboard.jpg)

> **בעברית בקצרה:** כלי ב-Salesforce לקליטת נתונים של סוכנות ביטוח חדשה. הסוכנות מעלה קבצים דרך אשף מודרך, והכלי קולט קבצי פרודוקציה מכמה חברות ביטוח וקובץ מסלקה, מנרמל ובודק כל שורה, טוען רק נתונים תקינים, מאחד הכול לתיק לקוח אחד לפי ת"ז, רושם כל בעיה לטיפול, ומחשב ציון מוכנות לעלייה לאוויר.

---

## The business problem

When an insurance agency starts using a new CRM, its existing book of business has to be loaded:

- **Production files** (elementary insurance: car, home) from every carrier the agency works with. Each carrier sends a different layout: different column names, date formats, branch codes and name order.
- **Pension clearing house** data: pension, provident and study funds, with balances and management fees.

The data is also dirty: invalid ID numbers, missing agent numbers, missing or impossible dates, duplicated rows, codes nobody mapped, and the same person spelled differently in different sources.

If that data is loaded as-is, the agent meets duplicates, wrong renewal alerts and broken reports on day one, and loses trust in the system. If it is cleaned by hand, go-live is delayed.

## The solution

A data intake layer inside Salesforce:

1. **Guided upload.** A screen flow walks the agency through it: pick the agency and the source, read how to export the file from that carrier's portal, upload the CSV, and see the result and readiness score.
2. **Staging.** Every raw row lands in a staging object first, exactly as it arrived (all text). Nothing touches real customer data yet.
3. **Normalisation.** Formula fields turn the raw text into clean values: ID padded to 9 digits and check-digit validated, dates parsed by the format configured for the source, premiums converted to numbers, names split by the configured name order.
4. **Validation and loading.** A record-triggered Flow runs 8 checks on every row, logs every problem as an issue with severity and owner, and loads only rows without blocking issues. Customers are upserted by national ID, policies by policy number, pension products by account number.
5. **Readiness.** Roll-up fields count valid rows and open issues per import; a readiness score and dashboard show what still blocks go-live.

**Configuration, not code.** Sources (column mapping, date format, name order, upload instructions) and code mappings are records. Adding a new carrier means adding records, not changing the Flow or the Apex.

## The upload wizard

![Wizard: choose agency and source](screenshots/08-wizard-start.jpg)

The agency picks who it is and what it is uploading; the list of sources comes from the `Data_Source__c` records, so a new carrier appears automatically. The next screen shows that source's export instructions and a file upload. After the upload, the result screen shows rows, valid rows, issues and the readiness score:

![Wizard: result](screenshots/06-wizard-result.jpg)

If a source has no column mapping yet, nothing is loaded and the import is marked as failed, with a clear message:

![Wizard: source without a column mapping](screenshots/07-wizard-missing-mapping.jpg)

### Why one Apex action

Flow can upload a file, but it cannot read the file's contents or split CSV text into rows. That one step is an invocable Apex action, [`CsvImportService`](force-app/main/default/classes/CsvImportService.cls), which the screen flow calls like any other action. It:

1. reads the source's column mapping (`header=Field_API_Name` per line) from `Data_Source__c`, and stops with a message if there is none;
2. reads the uploaded file and strips the byte-order mark that Excel adds to Hebrew CSV files;
3. parses the CSV, including quoted values that contain commas (`"Peretz, Amit"`) and escaped quotes;
4. inserts all raw rows in one DML statement, which fires the record-triggered flows that validate and load each row.

Everything else, including every business rule, stays in Flow, so an implementer can maintain it without a developer. [`CsvImportServiceTest`](force-app/main/default/classes/CsvImportServiceTest.cls) covers a normal file, a quoted comma, escaped quotes, a missing file and a missing mapping: 4 of 4 tests pass with **97% code coverage**.

## Results on the sample data

Four fictitious files with deliberately planted problems (see [`sample-data/`](sample-data)) were loaded. Every planted issue was caught, on the expected row, matching the answer key in [`sample-data/expected_issues.csv`](sample-data/expected_issues.csv). The full test list is in [`docs/uat-scenarios.md`](docs/uat-scenarios.md).

| Import | Source | Rows | Issues | Readiness |
|---|---|---|---|---|
| IMP-0005 | Carrier A production | 36 | 9 | 75.0% |
| IMP-0006 | Carrier B production | 35 | 7 | 80.0% |
| IMP-0007 | Carrier C production | 30 | 4 | 86.7% |
| IMP-0008 | Pension clearing house | 38 | 4 | 89.5% |

Outcome: **59 unified customers, 90 policies, 36 pension products**, 23 policies flagged for renewal within 30 days and 4 customers flagged for high management fees.

![One customer, four sources](screenshots/02-unified-customer.jpg)

*One customer whose policies arrived from three different carrier files and a clearing-house file, unified by national ID.*

## Architecture

```mermaid
flowchart LR
    W[Upload wizard<br/>screen flow] --> X[Apex: parse CSV<br/>by column mapping]
    A[Carrier CSV files<br/>+ clearing house] --> W
    X --> B[Staging<br/>Raw_Policy__c / Raw_Pension__c]
    B --> C[Normalisation<br/>formula fields]
    C --> D{Record-triggered Flow<br/>8 checks}
    D -- blocking issue --> E[Data_Issue__c<br/>issue log]
    D -- warning --> E
    D -- loadable --> F[Contact<br/>upsert by national ID]
    F --> G[Policy__c / Pension_Product__c<br/>upsert by number]
    B --> H[Import_Batch__c<br/>roll-ups + readiness score]
    E --> H
    H --> I[Readiness dashboard]
    J[Data_Source__c<br/>Code_Mapping__c<br/>configuration] -.-> C
    J -.-> D
    J -.-> X
```

### Data model

```mermaid
erDiagram
    Data_Source__c ||--o{ Import_Batch__c : "configures"
    Account ||--o{ Import_Batch__c : "agency"
    Import_Batch__c ||--o{ Raw_Policy__c : "master-detail"
    Import_Batch__c ||--o{ Raw_Pension__c : "master-detail"
    Import_Batch__c ||--o{ Data_Issue__c : "master-detail"
    Raw_Policy__c ||--o{ Data_Issue__c : "lookup"
    Raw_Pension__c ||--o{ Data_Issue__c : "lookup"
    Contact ||--o{ Policy__c : "insured"
    Contact ||--o{ Pension_Product__c : "saver"
```

`Code_Mapping__c` is a standalone configuration table, matched to rows by carrier name and raw code.

| Object | Role |
|---|---|
| `Data_Source__c` | One record per source: type, carrier, column mapping, date format, name order, upload instructions |
| `Code_Mapping__c` | Translates each carrier's branch codes to one standard value |
| `Import_Batch__c` | One upload. Roll-ups count rows, valid rows, issues and blocking issues; formula computes the readiness score |
| `Raw_Policy__c`, `Raw_Pension__c` | Staging. Raw text fields plus normalised formula fields |
| `Data_Issue__c` | Issue log: type, severity (blocking / high / medium / low), owner (client / implementer), status, details |
| `Policy__c`, `Pension_Product__c` | Clean data, with external IDs for upsert |
| `Contact.National_ID__c` | External ID used to unify every source into one customer |

![Import batch with readiness](screenshots/03-import-batch-readiness.jpg)

### The Flow (per row)

| # | Check | Severity | Loads? |
|---|---|---|---|
| 1 | National ID fails check digit | Blocking | No |
| 2 | Missing agent number | High | Yes, with warning |
| 3 | Missing end date | Blocking | No |
| 4 | End date cannot be parsed (e.g. 31/02) | Blocking | No |
| 5 | Premium missing or ≤ 0 | Medium | Yes, with warning |
| 6 | Branch code not in the mapping table | Blocking | No |
| 7 | Same policy number earlier in the same file | Low | No (first row wins) |
| 8 | Same national ID already exists with a different first name | Low | Yes, flagged as possible duplicate |

All checks run on every row, so a client receives every problem in one pass. If no blocking issue was found, the Flow finds or creates the Contact by national ID and creates or updates the policy by policy number. Every write has a **fault path**: if Salesforce rejects a write (for example, an unknown picklist value), the error message is logged as a "load error" issue and the rest of the file continues.

![Flow Builder](screenshots/05-flow-start.jpg)

![Issue log](screenshots/04-issue-log.jpg)

## Design decisions

- **Staging before real data.** Raw rows are stored as text, so no row fails on import, and every value is kept both as it arrived and as the system understood it.
- **Master-detail from rows to import.** Enables roll-up summary fields, so the readiness score updates itself without extra automation.
- **External IDs and upsert.** Re-loading next month's file updates existing records instead of duplicating them; the national ID unifies all sources into one customer.
- **Configuration as data.** Date format, name order and code mappings are read from records, so a new carrier is onboarded by configuration.
- **Blocking issues vs warnings.** A missing agent number should not stop a policy from loading; an invalid ID must.
- **Permission sets, not profile changes.** Access is granted through a dedicated permission set.

- **Code only where Flow cannot go.** One small Apex action parses the file; every business rule stays in Flow.

## Lessons from testing

- Salesforce's `CASE()` formula function evaluates every branch. Parsing `22/12/2026` with the `YYYY-MM-DD` branch threw an error that blanked the whole date field. Rewriting with `IF()`, which evaluates only the chosen branch, fixed it.
- A validation rule blocking "complete" imports with blocking issues initially counted issues that were already fixed. The roll-up was changed to count only open blocking issues, which was found by running the full scenario rather than only checking formula syntax.
- Testing the wizard with a source that had no column mapping showed the import was still marked "completed". A "failed" status and a red error banner were added, as a new version of the flow.

## Sample data

Everything in [`sample-data/`](sample-data) is fictitious: people, ID numbers, policies, agents and carrier names. See its README for the planted issues.

## Built with AI

The solution design (staging, checks, severities, configuration model, wizard) was mine. I used Claude as an assistant to deploy the metadata through the Salesforce Metadata API, write the Apex action and its tests, generate the sample data and check results against the answer key, and I tested and reviewed every step.

## Repository contents

| Path | What |
|---|---|
| `force-app/main/default/classes/` | The Apex action and its test class |
| `sample-data/` | Fictitious source files, configuration files and the expected-issues answer key |
| `docs/uat-scenarios.md` | Test scenarios and results |
| `screenshots/` | Dashboard, wizard, customer record, import, issue log, Flow Builder |

## Next steps

- Agent permission set and UAT run as an agent user.
- Go-live gate on the agency record, blocked below a readiness threshold.
- AI-written summary to the agency of what to fix (Prompt Builder).

# Sample Data

All data in this folder is **fictitious**. Names, ID numbers, policy numbers, agents and the insurance carriers ("ביטוח הדר", "אופק ביטוח", "שחר ביטוחים") are invented for demonstration purposes.

## Source files

| File | Source | What makes it different |
|---|---|---|
| `producer_hadar.csv` | Elementary production file, carrier A | Hebrew headers, `DD/MM/YYYY` dates, premium as text (`5,920 ₪`), branch as text, full name in one column (last name first) |
| `producer_ofek.csv` | Elementary production file, carrier B | English headers, ISO dates (`YYYY-MM-DD`), numeric branch codes (`11`, `12`...), ID numbers without leading zeros, status codes (`A`/`C`) |
| `producer_shahar.csv` | Elementary production file, carrier C | First and last name in separate columns, `DD.MM.YYYY` dates, alphanumeric branch codes (`CAR-M`, `HOME-B`...) |
| `clearing_house.csv` | Pension clearing house (simplified) | Pension, provident and study funds: balance, monthly deposit, management fees. The real clearing-house feed is XML; this is a simplified CSV with the key fields |

## Configuration files

| File | Loads into | Purpose |
|---|---|---|
| `config_data_sources.csv` | `Data_Source__c` | One record per source, with date format and upload instructions shown in the wizard |
| `config_code_mappings.csv` | `Code_Mapping__c` | Translates each carrier's branch codes to one standard value |

## Planned data-quality issues

The files contain deliberate problems: invalid ID check digits, missing agent numbers, missing or impossible dates, zero premium, a duplicated row, unmapped branch codes, the same person with different first-name spellings across sources, a negative pension balance, and high management fees (insight cases). About 25% of policies renew within 30 days of 1 Dec 2026, to feed renewal insights.

The full list of expected results is in `expected_issues.csv`, which is used as the answer key for UAT.

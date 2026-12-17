# ph-drg

PhilHealth DRG grouper. The grouping rules (Implementation Manual, Annex B, Annex C) are fetched, versioned
and checked in SQL Server; a .NET `POST /group` API serves them (next phase).

## Why
PhilHealth's own grouper is internal. Billing systems need the same DRG answer before they submit a claim.

## How it works
1. Fetch: crawls PhilHealth pages, finds files by name pattern (config/sources.json), HTTPS + philhealth.gov.ph only, 3 retries
2. Verify: real PDF/xlsx by file header, size, sha256; saved to data/raw, never overwritten
3. Load: Annex B (PDF tables) + Annex C (14 sheets) as raw text into annex.*, one transaction per version
4. Build: drg.spRuleVersion_Build types and cleans into drg.*, one transaction
5. Check: test.spRuleVersion_Check (row counts vs previous version, duplicates, structure, official manual values)
6. Activate: only if no Error check failed; an older Active version with the same date is retired

Same files as the Active version = NoChange. One run at a time. Every run and step is logged with rows and duration
(pipeline.Run, pipeline.RunStep). The pipeline login (phdrg_loader) can only write annex.* and execute procedures.

## Setup
    py -m venv .venv
    .venv\Scripts\pip install -r requirements.txt
    setx PHDRG_LOADER_PWD "<strong password>"      (then open a new terminal)
    .\reset.ps1                                    deploy + load data\ as version 1

Needs SQL Server 2017+ with mixed-mode login, ODBC Driver 17 or 18.

## Run
    .venv\Scripts\python tools\pipeline.py           fetch, then load if anything changed
    .venv\Scripts\python tools\pipeline.py --local   use data\ only (PhilHealth links down)
    .venv\Scripts\python tools\deploy_db.py          redeploy (rerunnable)
    EXEC pipeline.spRuleVersion_Retire @ID_RuleVersion = 2, @Reason = N'bad release'   rollback

Daily: schtasks /Create /TN "ph-drg" /SC DAILY /ST 06:17 /TR "C:\dev\ph-drg\.venv\Scripts\python.exe C:\dev\ph-drg\tools\pipeline.py"

## CI
GitHub Actions starts SQL Server 2025 and checks: first run = version 1 with 0 errors, second run = no change,
forced reload = version 2 active and version 1 retired, broken Annex C = run fails and version 2 stays active,
deploy rerunnable. The three source files in data\ are committed so CI has them.

## Known limits (PhilHealth source data, reported as warnings)
- Annex C A1 'MDC' / 'MDC Description' headers swapped: the numeric column is used as MDC
- Annex C B3: Excel dropped leading zeros on ICD-9 codes; 193 restored by matching A2/B1, 13 unresolved (none reachable by an RVS code)
- 39 ICD-10 codes in MDC 12 and 13 (patient sex decides); C86.6, N39.3, S81.9 in two other MDCs with no stated rule
- 11 Annex C C2 CC codes not in A1 (older ICD-10 codes, unreachable by valid claims)
- PhilHealth file links move; the fetch crawls by name pattern, and --local covers outages

## Next
Flowchart rules (52 Annex B images), grouper engine (C#, rules in memory), POST /group API with execute-only role,
API keys, rate limits, audit log saved before reply, load test.

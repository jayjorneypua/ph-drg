# ph-drg

PhilHealth DRG grouper. The grouping rules (Implementation Manual, Annex B, Annex C, and the Annex B flowcharts
typed into data/flow_rules.csv) are fetched, versioned and checked in SQL Server; a .NET `POST /group` API serves
them (next phase).

## Why
PhilHealth's own grouper is internal. Billing systems need the same DRG answer before they submit a claim.

## How it works
1. Fetch: crawls PhilHealth pages, finds files by name pattern (config/sources.json), HTTPS + philhealth.gov.ph only, 3 retries
2. Verify: real PDF/xlsx by file header, size, sha256; saved to data/raw, never overwritten
3. Load: Annex B (diagnosis to PDC, MDC 24 trauma sites) + Annex C (14 sheets) + flow_rules.csv + icd9_b3_fix.csv as raw text into annex.*,
   one transaction per version. Annex B's ICD-9-CM and AX tables are not read: all their rows are in Annex C B1/B2/B3
4. Build: drg.spRuleVersion_Build types and cleans into drg.*, one transaction
5. Check: test.spRuleVersion_Check (row counts vs previous version, duplicates, structure, official manual values,
   flowchart rules: every condition parses, every PDC/AX code exists in Annex B/C, every DC/DRG exists in D1)
6. Activate: only if no Error check failed; an older Active version with the same date is retired

Same files as the Active version = NoChange. One run at a time. Every run and step is logged with rows and duration
(pipeline.Run, pipeline.RunStep). The pipeline login (phdrg_loader) can only write annex.* and execute procedures.

## Flowchart rules (data/flow_rules.csv)
PhilHealth publishes the MDC logic (Annex B, 52 pages) only as pictures, so it was typed in once: 728 rows, one per
branch. Per MDC and section the first row (by Seq) whose conditions all hold gives the result (DC, DRG, Goto a
section, Suffix, MDC). Conditions are `Type<op>Value` joined with ` & `; a value list uses `|`. The allowed condition
types are drg.ConditionType (the contract with the grouper engine). The file records nothing about Annex B itself:
config/sources.json holds the sha256 of the Annex B it was typed from, and the pipeline stops if Annex B changes, until
the rules are reviewed. A changed flow_rules.csv is a new rule version.

## Annex C B3 ICD-9 fix (data/icd9_b3_fix.csv)
Excel stored some B3 ICD-9 codes as numbers, so leading zeros are gone and '741' can be 74.1 (low cervical
c-section) or 07.41 (adrenal incision). Guessing from the codes PhilHealth lists elsewhere picked the wrong one for
48 of 275 short codes (c-sections, multi-vessel PTCA 00.40-00.43, brain and eyelid operations). tools/make_icd9_fix.py
resolves each by its B3 description against the CMS ICD-9-CM v32 procedure descriptions (non-PhilHealth reference,
data/reference/CMS32_DESC_SHORT_SG.txt, sha256 pinned): 235 exact, 19 same wording, 13 reviewed by hand (reasons in
the script), 8 pre-v32 codes PhilHealth still uses kept as written. The file is part of the rule version; a new
Annex C stops the pipeline until the script is rerun and the new rows reviewed. CI fails if the file is out of date.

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
The grouper runs every test case in test.GrouperCase as the execute-only API login (tools/test_grouper.py): the
manual's worked examples, plus one case per flowchart condition type (CT01-CT25: number boundaries, code lists,
counts, newborn, delivery split, open rules -> NeedsReview), and CT26-CT27 for the B3 ICD-9 fix.
CI also reruns tools/make_icd9_fix.py and fails if data/icd9_b3_fix.csv differs from what Annex C gives.

## Known limits (PhilHealth source data, reported as warnings)
- Annex C A1 'MDC' / 'MDC Description' headers swapped: the numeric column is used as MDC
- Annex C B3: Excel dropped leading zeros on ICD-9 codes; fixed through data/icd9_b3_fix.csv (see above)
- 39 ICD-10 codes in MDC 12 and 13 (patient sex decides); C86.6, N39.3, S81.9 in two other MDCs with no stated rule
- 11 Annex C C2 CC codes not in A1 (older ICD-10 codes, unreachable by valid claims)
- PhilHealth file links move; the fetch crawls by name pattern, and --local covers outages
- Annex B/C publish no OR procedure level (unrelated OR DC 26xx, MDC 18/23/25 surgery) and no trauma procedure site
  (MDC 24 surgery, multiple trauma by procedures): the Annex B ICD-9-CM tables for MDC 18, 23, 24, 25 are empty and
  B1 has no rows for MDC 14, 15, 18-20, 23-26. The 42 rules that need them are flagged open (FlowRule_Open warning);
  the grouper will warn on them instead of guessing
- Annex B p181 (MDC 09) prints AX 99PBX (blood transfusion) for multiple debridement; B3 9PBX (86.22 done more than
  once) is used. Multiple trauma (pre-MDC) follows Thai DRG 6.2 Vol 2 p351, the logic PhilHealth adapted
- Same-day DCs 0620, 0622, 0625 cannot be reached (24 h minimum stay)

## Next
Grouper engine (C#, rules in memory), POST /group API with execute-only role,
API keys, rate limits, audit log saved before reply, load test.

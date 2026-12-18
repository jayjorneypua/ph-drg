"""PH-DRG rules pipeline: fetch -> verify -> land -> load -> build -> check -> activate.
Sources: Annex B (PDF), Annex C (xlsx), data\\flow_rules.csv (the Annex B flowcharts, typed in once) and
data\\icd9_b3_fix.csv (Annex C B3 ICD-9 codes whose leading zeros Excel dropped, resolved and reviewed).
Runs as the phdrg_loader login (no DDL rights). Deploy first with tools/deploy_db.py.

Usage:  .venv\\Scripts\\python tools\\pipeline.py              fetch from PhilHealth, then load
        .venv\\Scripts\\python tools\\pipeline.py --local      use files already in data\\ (site down)
Options: --effective-from yyyy-mm-dd (default: month in the Annex B file name, else today)
         --force   load the same files again as a new version (the Active one keeps serving meanwhile)

Safety:
  - one run at a time (SQL Server app lock); a second run exits
  - same files as an Active version = NoChange, nothing is written
  - Annex B different from the one flow_rules.csv was typed from = stop (rules must be reviewed first)
  - Annex C different from the one icd9_b3_fix.csv was made from = stop (rerun make_icd9_fix.py, review)
  - load is one transaction, build is one transaction: a version is complete or absent
  - a version is used only after every Error check passes; until then the previous one stays Active
  - every run and step is logged in pipeline.Run / pipeline.RunStep with rows and duration
Exit code 0 = Succeeded or NoChange, 1 = Failed.
"""
import argparse
import contextlib
import datetime
import os
import pathlib
import sys
from typing import Any, Dict, Iterator, List, Optional

import pyodbc

from common import CONFIG, connect, first_result, latest_local, log, published_date, sha256_file

ANNEX_C_COLUMNS: Dict[str, str] = {
    "C_A1": "Icd10, Description, AcceptablePdx, ApplicableSex, MinAge, MaxAge, MinAgeDays, Mdc, MdcName",
    "C_A2": "RvsCode, Description, Icd9Codes, ValidSex",
    "C_A3": "Code, Description, Solution",
    "C_A4": "Dagger, Asterisk",
    "C_B1": "Icd9, Mdc, Pdc, HierarchyScore",
    "C_B2": "Icd10, MedicalAx, Description",
    "C_B3": "Icd9Raw, ProcedureAx, Description",
    "C_C1": "CcCode, PdxExcluded",
    "C_C2": "CcCode, CcRow",
    "C_C3": "Dc, Description, DcColumn",
    "C_C4": "CcRow, Col01, Col02, Col03, Col04, Col05, Col06, Col07, Col08, Col09, Col10",
    "C_C5": "Pccl, Ccl1, Ccl2, Ccl3, Ccl4, Ccl5, Ccl6",
    "C_D1": "Drg, DrgName, DrgType, Dc, Mdc",
    "C_Combi": "CombiCode, Code1, Code1Description, Code2, Code2Description",
}
FLOW_RULE_COLUMNS: str = "Mdc, Seq, Section, Conditions, ResultType, Result, SourcePage, Note"
ICD9_FIX_COLUMNS: str = "Icd9Raw, ProcedureAx, Description, Icd9, Method, CmsDescription, Note"
EXTRACT_TO_TABLE: Dict[str, str] = {
    "c_a1": "C_A1", "c_a2": "C_A2", "c_a3": "C_A3", "c_a4": "C_A4", "c_b1": "C_B1", "c_b2": "C_B2", "c_b3": "C_B3",
    "c_c1": "C_C1", "c_c2": "C_C2", "c_c3": "C_C3", "c_c4": "C_C4", "c_c5": "C_C5", "c_d1": "C_D1", "c_combi": "C_Combi",
}


class Run:
    """pipeline.Run / pipeline.RunStep logging on its own autocommit connection, so a rollback
    of the work never erases the log."""

    def __init__(self, ctl: pyodbc.Connection) -> None:
        self.ctl = ctl
        self.id: int = first_result(ctl.cursor().execute("EXEC pipeline.spRun_Start")).fetchone()[0]
        self.rule_version: Optional[int] = None
        self.rows: Optional[int] = None

    @contextlib.contextmanager
    def step(self, name: str) -> Iterator["Run"]:
        log(f"step: {name}")
        step_id = first_result(self.ctl.cursor().execute(
            "EXEC pipeline.spRunStep_Start @ID_Run = ?, @StepName = ?", self.id, name)).fetchone()[0]
        self.rows = None
        try:
            yield self
        except Exception:
            self.ctl.cursor().execute("EXEC pipeline.spRunStep_Finish @ID_RunStep = ?, @Status = 'Failed'", step_id)
            raise
        self.ctl.cursor().execute("EXEC pipeline.spRunStep_Finish @ID_RunStep = ?, @Status = 'Succeeded', @RowsProcessed = ?",
                                  step_id, self.rows)

    def finish(self, status: str, error: Optional[str] = None) -> None:
        self.ctl.cursor().execute(
            "EXEC pipeline.spRun_Finish @ID_Run = ?, @Status = ?, @ID_RuleVersion = ?, @ErrorMessage = ?",
            self.id, status, self.rule_version, error[:4000] if error else None)


def pick_files(fetched: Dict[str, List[Any]]) -> Dict[str, Dict[str, Any]]:
    picked: Dict[str, Dict[str, Any]] = {}
    for key in CONFIG["files"]:
        path = latest_local(key)
        if path is None:
            if key == "manual":
                continue
            raise RuntimeError(f"no valid {key} file in data/raw or data/ (and the download did not get one)")
        url = next((u for p, u, _ in fetched.get(key, []) if p == path), None)
        picked[key] = {"path": path, "url": url, "sha": sha256_file(path), "bytes": path.stat().st_size,
                       "published": published_date(path.name)}
        log(f"using {key}: {path.name}")
    typed_from = CONFIG["files"]["flow_rules"]["annex_b_sha256"]
    if picked["annex_b"]["sha"] != typed_from:
        raise RuntimeError(
            f"Annex B changed ({picked['annex_b']['path'].name}, sha256 {picked['annex_b']['sha'][:12]}...) since "
            f"data/flow_rules.csv was typed from it (sha256 {typed_from[:12]}...): review the flowcharts, update "
            "flow_rules.csv, then set flow_rules.annex_b_sha256 in config/sources.json")
    manual_typed_from = CONFIG["files"]["flow_rules"]["manual_sha256"]
    if "manual" in picked and picked["manual"]["sha"] != manual_typed_from:
        raise RuntimeError(
            f"manual changed ({picked['manual']['path'].name}): re-check the error and warning codes in "
            "db/04_drg_tables.sql (drg.GrouperMessage, from manual Tables 4 and 5), then set "
            "flow_rules.manual_sha256 in config/sources.json")
    fixed_from = CONFIG["files"]["icd9_fix"]["annex_c_sha256"]
    if picked["annex_c"]["sha"] != fixed_from:
        raise RuntimeError(
            f"Annex C changed ({picked['annex_c']['path'].name}, sha256 {picked['annex_c']['sha'][:12]}...) since "
            f"data/icd9_b3_fix.csv was made from it (sha256 {fixed_from[:12]}...): run tools/make_icd9_fix.py, review "
            "the new rows, then set icd9_fix.annex_c_sha256 in config/sources.json")
    return picked


def load_version(con: pyodbc.Connection, version: int, files: Dict[str, Dict[str, Any]],
                 rows_b: List[Any], sites_b: List[Any], tables_c: Dict[str, List[Any]], rows_flow: List[Any],
                 rows_fix: List[Any]) -> int:
    """All annex rows of one version in one transaction. Returns rows inserted."""
    cur = con.cursor()
    cur.fast_executemany = True
    total = 0
    try:
        for table in ["B_PdxPdc", "B_TraumaSite", "SourceFile", "FlowRule", "B3Icd9Fix"] + list(ANNEX_C_COLUMNS):
            cur.execute(f"DELETE FROM annex.{table} WHERE ID_RuleVersion = ?", version)
        cur.executemany("INSERT INTO annex.B_PdxPdc (ID_RuleVersion, Mdc, Icd10, Pdc, PdfPage) VALUES (?, ?, ?, ?, ?)",
                        [(version,) + tuple(r) for r in rows_b])
        total += len(rows_b)
        cur.executemany("INSERT INTO annex.B_TraumaSite (ID_RuleVersion, Icd10, Site, PdfPage) VALUES (?, ?, ?, ?)",
                        [(version,) + tuple(r) for r in sites_b])
        total += len(sites_b)
        cur.executemany(f"INSERT INTO annex.FlowRule (ID_RuleVersion, RowNum, {FLOW_RULE_COLUMNS}) VALUES ({', '.join(['?'] * 10)})",
                        [[version] + r for r in rows_flow])
        total += len(rows_flow)
        cur.executemany(f"INSERT INTO annex.B3Icd9Fix (ID_RuleVersion, RowNum, {ICD9_FIX_COLUMNS}) VALUES ({', '.join(['?'] * 9)})",
                        [[version] + r for r in rows_fix])
        total += len(rows_fix)
        for key, rows in tables_c.items():
            table = EXTRACT_TO_TABLE[key]
            cols = ANNEX_C_COLUMNS[table]
            marks = ", ".join(["?"] * (len(cols.split(",")) + 2))
            if rows:
                cur.executemany(f"INSERT INTO annex.{table} (ID_RuleVersion, RowNum, {cols}) VALUES ({marks})",
                                [[version] + r for r in rows])
                total += len(rows)
        for key, f in files.items():
            cur.execute("INSERT INTO annex.SourceFile (ID_RuleVersion, SourceKey, FileName, SourceUrl, FileSha256, FileBytes, PublishedDate)"
                        " VALUES (?, ?, ?, ?, ?, ?, ?)",
                        version, key, f["path"].name, f["url"], f["sha"], f["bytes"], f["published"])
        cur.execute("EXEC pipeline.spRuleVersion_SetStatus @ID_RuleVersion = ?, @Status = 'Loaded'", version)
        con.commit()
    except Exception:
        con.rollback()
        raise
    return total


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--server", default=os.environ.get("PHDRG_SQL_SERVER", "localhost"))
    parser.add_argument("--database", default="PhDrg")
    parser.add_argument("--local", action="store_true")
    parser.add_argument("--effective-from")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()

    ctl = connect(args.server, args.database, "loader", autocommit=True)
    lock = first_result(ctl.cursor().execute(
        "SET NOCOUNT ON DECLARE @Result INT EXEC @Result = sp_getapplock @Resource = 'ph-drg-pipeline', "
        "@LockMode = 'Exclusive', @LockOwner = 'Session', @LockTimeout = 0 SELECT @Result AS Result")).fetchone()[0]
    if lock < 0:
        log("another pipeline run is in progress, exiting")
        return 0

    run = Run(ctl)
    work = connect(args.server, args.database, "loader", autocommit=False)
    try:
        fetched: Dict[str, List[Any]] = {}
        if args.local:
            log("step: fetch skipped (--local)")
        else:
            with run.step("Fetch") as s:
                import fetch
                fetched, _ = fetch.fetch()
                s.rows = sum(1 for items in fetched.values() for _, _, new in items if new)

        with run.step("PickFiles") as s:
            files = pick_files(fetched)
            s.rows = len(files)

        effective_from = (datetime.date.fromisoformat(args.effective_from) if args.effective_from
                          else files["annex_b"]["published"] or datetime.date.today())
        with run.step("CreateVersion"):
            row = first_result(ctl.cursor().execute(
                "EXEC pipeline.spRuleVersion_Create @AnnexBSha256 = ?, @AnnexCSha256 = ?, @FlowRulesSha256 = ?, "
                "@Icd9FixSha256 = ?, @EffectiveFrom = ?, @Force = ?",
                files["annex_b"]["sha"], files["annex_c"]["sha"], files["flow_rules"]["sha"], files["icd9_fix"]["sha"],
                effective_from,
                1 if args.force else 0)).fetchone()
            run.rule_version = row.ID_RuleVersion
        if row.Action == "NoChange":
            message = (f"files unchanged, version {run.rule_version} stays Active" if row.PreviousStatus == "Active"
                       else f"files match Retired version {run.rule_version}; use --force to load them again")
            run.finish("NoChange", message)
            log(f"no change: {message}")
            return 0
        log(f"version {run.rule_version} ({row.Action}), effective from {effective_from}")

        with run.step("ExtractAnnexB") as s:
            import extract_annex_b
            rows_b, sites_b = extract_annex_b.extract(files["annex_b"]["path"])
            s.rows = len(rows_b) + len(sites_b)
        log(f"annex B: {len(rows_b)} diagnosis rows, {len(sites_b)} trauma site rows")

        with run.step("ExtractAnnexC") as s:
            import extract_annex_c
            tables_c = extract_annex_c.extract(files["annex_c"]["path"])
            s.rows = sum(len(r) for r in tables_c.values())
        log("annex C: " + ", ".join(f"{EXTRACT_TO_TABLE[t]}={len(r)}" for t, r in tables_c.items()))

        with run.step("ExtractFlowRules") as s:
            import extract_flow_rules
            rows_flow = extract_flow_rules.extract(files["flow_rules"]["path"])
            s.rows = len(rows_flow)
        log(f"flow rules: {len(rows_flow)} rows")

        with run.step("ExtractIcd9Fix") as s:
            import extract_icd9_fix
            rows_fix = extract_icd9_fix.extract(files["icd9_fix"]["path"])
            s.rows = len(rows_fix)
        log(f"icd9 fix: {len(rows_fix)} rows")

        with run.step("Load") as s:
            s.rows = load_version(work, run.rule_version, files, rows_b, sites_b, tables_c, rows_flow, rows_fix)

        with run.step("Build"):
            ctl.cursor().execute("EXEC drg.spRuleVersion_Build @ID_RuleVersion = ?", run.rule_version)

        with run.step("Check") as s:
            checks = first_result(ctl.cursor().execute(
                "EXEC test.spRuleVersion_Check @ID_RuleVersion = ?", run.rule_version)).fetchall()
            s.rows = len(checks)
            failed = [c for c in checks if c.Severity == "Error" and c.FailedRows > 0]
            for c in checks:
                if c.FailedRows > 0:
                    log(f"  {c.Severity.upper():7} {c.CheckName}: {c.FailedRows} ({c.Detail or ''})")
            log(f"checks: {len(checks)} run, {len(failed)} errors")
            if failed:
                raise RuntimeError(f"{len(failed)} Error checks failed: " + ", ".join(c.CheckName for c in failed))

        with run.step("Activate"):
            ctl.cursor().execute("EXEC pipeline.spRuleVersion_Activate @ID_RuleVersion = ?", run.rule_version)
        for r in first_result(ctl.cursor().execute(
                "EXEC pipeline.spRuleVersion_ChangeReport @ID_RuleVersion = ?", run.rule_version)).fetchall():
            log(f"  change vs previous version: {r.RuleTable} {r.ChangeType} {r.Changes}")

        run.finish("Succeeded")
        log(f"done: version {run.rule_version} is active")
        return 0
    except Exception as e:  # noqa: BLE001 - every failure is logged; the previous Active version keeps serving
        message = f"{type(e).__name__}: {e}"
        if run.rule_version:
            ctl.cursor().execute("EXEC pipeline.spRuleVersion_SetStatus @ID_RuleVersion = ?, @Status = 'Failed', @Note = ?",
                                 run.rule_version, message[:400])
        run.finish("Failed", message)
        log(f"FAILED: {message}")
        log("the previous Active version (if any) is still in use")
        return 1
    finally:
        work.close()
        ctl.cursor().execute("EXEC sp_releaseapplock @Resource = 'ph-drg-pipeline', @LockOwner = 'Session'")
        ctl.close()


if __name__ == "__main__":
    sys.exit(main())

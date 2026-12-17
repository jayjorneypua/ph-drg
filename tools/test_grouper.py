"""Runs every official test case (test.GrouperCase) through drg.spClaim_Group as the API login
(phdrg_api, execute only) and compares MDC, PDC, DC, PCCL, DRG and the PDx after dagger-asterisk
substitution. Exit code 1 on any mismatch.

Usage:  .venv\\Scripts\\python tools\\test_grouper.py
Needs:  PHDRG_API_PWD; admin as in deploy_db.py (reads the cases).
"""
import argparse
import os
import sys

from common import connect, log

CHECKS = [("ExpectedPdxAfterSubstitution", "Pdx"), ("ExpectedMdc", "Mdc"), ("ExpectedPdc", "Pdc"),
          ("ExpectedDc", "Dc"), ("ExpectedPccl", "Pccl"), ("ExpectedDrg", "Drg")]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--server", default=os.environ.get("PHDRG_SQL_SERVER", "localhost"))
    parser.add_argument("--database", default="PhDrg")
    args = parser.parse_args()

    admin = connect(args.server, args.database, "admin")
    cases = admin.cursor().execute("EXEC test.spGrouperCase_List").fetchall()
    admin.close()

    api = connect(args.server, args.database, "api")
    cursor = api.cursor()
    failures = 0
    for case in cases:
        cursor.execute("EXEC drg.spClaim_Group @ClaimJson = ?", case.ClaimJson)
        result = cursor.fetchone()
        result_sets = []
        while cursor.nextset():
            if cursor.description is not None:
                result_sets.append(cursor.fetchall())
        rule_path, messages = result_sets[0], result_sets[2]
        wrong = []
        for expected_column, result_column in CHECKS:
            expected = getattr(case, expected_column)
            actual = getattr(result, result_column)
            if expected is not None and str(expected).strip() != str(actual).strip():
                wrong.append(f"{result_column} {actual}, expected {expected}")
        path = " > ".join(f"{row.Mdc}/{row.Seq} {row.ResultType} {row.Result or ''}".strip() for row in rule_path)
        notes = ", ".join(f"{row.Code} {row.Detail or ''}".strip() for row in messages)
        if wrong:
            failures += 1
            log(f"FAIL {case.ID}: {'; '.join(wrong)} | path: {path} | messages: {notes}")
        else:
            log(f"ok   {case.ID}: DRG {result.Drg} MDC {result.Mdc} DC {result.Dc} PCCL {result.Pccl} | path: {path}")
    api.close()
    log(f"grouper tests: {len(cases) - failures} passed, {failures} failed")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

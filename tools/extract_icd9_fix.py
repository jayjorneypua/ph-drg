"""data\\icd9_b3_fix.csv -> rows [RowNum, Icd9Raw, ProcedureAx, Description, Icd9, Method, CmsDescription, Note].
The true ICD-9-CM code of every Annex C B3 row whose leading zeros Excel may have dropped, made by
tools\\make_icd9_fix.py and reviewed. Kept as text exactly as in the file (raw landing); used by the build.
Stops (raises) if the header is not the expected one or the file is nearly empty.
Check alone: .venv\\Scripts\\python tools\\extract_icd9_fix.py data\\icd9_b3_fix.csv
"""
import csv
import sys

HEADER = ["Icd9Raw", "ProcedureAx", "Description", "Icd9", "Method", "CmsDescription", "Note"]
METHODS = {"Exact", "Similar", "Reviewed", "KeptAsWritten"}
MIN_ROWS = 200


class LayoutError(Exception):
    pass


def extract(path):
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.reader(f)
        header = next(reader, None)
        if header != HEADER:
            raise LayoutError(f"icd9 fix: header {header} is not {HEADER}")
        rows = []
        for row_num, row in enumerate(reader, start=2):
            if not any(v.strip() for v in row):
                continue
            if len(row) != len(HEADER):
                raise LayoutError(f"icd9 fix line {row_num}: {len(row)} columns, expected {len(HEADER)}")
            if row[4] not in METHODS:
                raise LayoutError(f"icd9 fix line {row_num}: method '{row[4]}' is not one of {sorted(METHODS)}")
            rows.append([row_num] + [v.strip() or None for v in row])
    if len(rows) < MIN_ROWS:
        raise LayoutError(f"icd9 fix: only {len(rows)} rows, expected at least {MIN_ROWS}")
    return rows


if __name__ == "__main__":
    r = extract(sys.argv[1])
    print(len(r), "rows")

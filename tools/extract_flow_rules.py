"""data\\flow_rules.csv -> rows [RowNum, Mdc, Seq, Section, Conditions, ResultType, Result, SourcePage, Note].
The Annex B flowcharts are published only as pictures, so they were typed in once into this file.
Kept as text exactly as in the file (raw landing); parsing and checks happen in SQL.
Stops (raises) if the header is not the expected one or the file is nearly empty.
Check alone: .venv\\Scripts\\python tools\\extract_flow_rules.py data\\flow_rules.csv
"""
import csv
import sys

HEADER = ["Mdc", "Seq", "Section", "Conditions", "ResultType", "Result", "SourcePage", "Note"]
MIN_ROWS = 500


class LayoutError(Exception):
    pass


def extract(path):
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.reader(f)
        header = next(reader, None)
        if header != HEADER:
            raise LayoutError(f"flow rules: header {header} is not {HEADER}")
        rows = []
        for row_num, row in enumerate(reader, start=2):
            if not any(v.strip() for v in row):
                continue
            if len(row) != len(HEADER):
                raise LayoutError(f"flow rules line {row_num}: {len(row)} columns, expected {len(HEADER)}")
            rows.append([row_num] + [v.strip() or None for v in row])
    if len(rows) < MIN_ROWS:
        raise LayoutError(f"flow rules: only {len(rows)} rows, expected at least {MIN_ROWS}")
    return rows


if __name__ == "__main__":
    r = extract(sys.argv[1])
    print(len(r), "rules")

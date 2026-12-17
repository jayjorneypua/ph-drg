"""Annex C workbook -> {table: rows}. Every value kept as text, exactly as in the file (raw landing).
Each sheet's header must match what is expected, otherwise it stops (LayoutError).
Known quirks handled:
  - A1 'MDC' / 'MDC Description' headers are swapped in 05_2026: the numeric column is taken as the MDC.
  - B3 ICD-9 codes stored as Excel numbers lose leading zeros: kept raw here, repaired in SQL build.
Check alone: .venv\\Scripts\\python tools\\extract_annex_c.py "data\\<file>.xlsx"
"""
import sys

# sheet: (table, expected headers (lowercase, in order), number of columns kept)
SHEETS = {
    "A1": ("c_a1", ["icd-10", "icd-10 description", "acceptable as pdx", "applicable sex", "minimum age",
                    "maximum age", "minimum age in days", "mdc", "mdc description"], 9),
    "A2": ("c_a2", ["rvscode", "illness_desc", "icd9code", "valid_sex"], 4),
    "A3": ("c_a3", ["code", "desc", "solution"], 3),
    "A4": ("c_a4", ["dagger (+)", "asterisk (*)"], 2),
    "B1": ("c_b1", ["icd-9-cm", "mdc", "pdc", "hierarchy score"], 4),
    "B2": ("c_b2", ["icd10 code", "medical ax", "icd-10 description"], 3),
    "B3": ("c_b3", ["icd-9-cm code", "procedure ax", "icd-9-cm description"], 3),
    "C1": ("c_c1", ["icd-10", "pdx excluded"], 2),
    "C2": ("c_c2", ["cc code", "cc row number"], 2),
    "C3": ("c_c3", ["dc code", "dc description", "dc column number"], 3),
    "C4": ("c_c4", ["ccrow", "1-10", "11-20", "21-30", "31-40", "41-50", "51-60", "61-70", "71-80",
                    "81-90", "91-98"], 11),
    "C5": ("c_c5", ["pccl", "ccl1", "ccl2", "ccl3", "ccl4", "ccl5", "ccl6"], 7),
    "D1": ("c_d1", ["drg", "drgname", "drg type", "dc", "mdc"], 5),
    "COMBI": ("c_combi", ["combination code", "code 1", "code 1 description", "code 2", "code 2 description"], 5),
}
MIN_ROWS = {"c_a1": 10000, "c_a2": 3000, "c_b1": 4000, "c_c1": 20000, "c_d1": 2000}


class LayoutError(Exception):
    pass


def text(v):
    if v is None:
        return None
    if isinstance(v, float) and v.is_integer():
        v = int(v)
    s = str(v).strip()
    return s or None


def extract(xlsx_path):
    import openpyxl
    wb = openpyxl.load_workbook(xlsx_path, read_only=True, data_only=True)
    missing = [s for s in SHEETS if s not in wb.sheetnames]
    if missing:
        raise LayoutError(f"Annex C: sheets missing: {missing}")
    out = {}
    for sheet, (table, headers, ncol) in SHEETS.items():
        it = wb[sheet].iter_rows(values_only=True)
        got = [(text(h) or "").lower() for h in next(it)[:ncol]]
        if got != headers:
            raise LayoutError(f"Annex C {sheet}: header {got} != expected {headers}")
        rows = []
        for row_num, r in enumerate(it, start=2):
            vals = [text(v) for v in (list(r) + [None] * ncol)[:ncol]]
            if any(vals):
                rows.append([row_num] + vals)
        out[table] = rows
    a1 = out["c_a1"]
    numeric_h = sum(1 for r in a1 if (r[8] or "").isdigit())
    numeric_i = sum(1 for r in a1 if (r[9] or "").isdigit())
    if numeric_h > numeric_i:          # headers are right this time: H = MDC, I = description
        out["c_a1"] = [r[:8] + [r[8], r[9]] for r in a1]
    else:                              # 05_2026 quirk: I holds the MDC number, H the name
        out["c_a1"] = [r[:8] + [r[9], r[8]] for r in a1]
    for table, n in MIN_ROWS.items():
        if len(out[table]) < n:
            raise LayoutError(f"Annex C {table}: only {len(out[table])} rows, expected at least {n}")
    return out


if __name__ == "__main__":
    for t, rows in extract(sys.argv[1]).items():
        print(t, len(rows), rows[0])

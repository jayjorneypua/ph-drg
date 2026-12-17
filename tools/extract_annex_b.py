"""Annex B PDF -> rows (mdc, icd10, pdc, pdf_page) from the 'MDC nn ASSIGNMENT OF ICD-10 CODES' tables.
Stops (raises) if the layout looks changed, so bad data is never loaded.
Check alone: .venv\\Scripts\\python tools\\extract_annex_b.py "data\\<file>.pdf"
"""
import collections, re, sys

HEADER = re.compile(r"MDC\s+(\d+)\s+ASSIGNMENT\s+OF\s+(ICD-10|ICD-9-CM)\s+CODES")
AX_HEADER = re.compile(r"^\s*AX\s+ASSIGNMENT")
DX_PDC = re.compile(r"(?:(?<=\s)|^)([A-Z]\d\d(?:\.\d{1,2})?)\s+(\d{1,2}[A-Z])\s")


class LayoutError(Exception):
    pass


def extract(pdf_path):
    import pypdfium2 as pdfium   # C library, ~2 s for 382 pages (pdfplumber took minutes)
    rows, seen = [], set()
    mdc = section = None
    pdf = pdfium.PdfDocument(str(pdf_path))
    try:
        for page_no in range(1, len(pdf) + 1):
            page = pdf[page_no - 1]
            text = page.get_textpage().get_text_bounded()
            for line in text.replace("\r", "").split("\n"):
                m = HEADER.search(line)
                if m:
                    mdc, section = int(m.group(1)), m.group(2)
                    continue
                if AX_HEADER.search(line):
                    section = "AX"
                    continue
                if section != "ICD-10":
                    continue
                for code, pdc in DX_PDC.findall(line + " "):
                    key = (f"{mdc:02d}", code.replace(".", ""), pdc)
                    if key not in seen:
                        seen.add(key)
                        rows.append(key + (page_no,))
    finally:
        pdf.close()
    bad = [r for r in rows if not r[2].startswith(str(int(r[0])))]
    if bad:
        raise LayoutError(f"Annex B: PDC does not match MDC in {len(bad)} rows, e.g. {bad[:3]}")
    if len(rows) < 1000:
        raise LayoutError(f"Annex B: only {len(rows)} diagnosis rows found, layout changed?")
    return rows


if __name__ == "__main__":
    r = extract(sys.argv[1])
    print(len(r), dict(sorted(collections.Counter(x[0] for x in r).items())))

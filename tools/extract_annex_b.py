"""Annex B PDF -> (rows, sites):
  rows   (mdc, icd10, pdc, pdf_page) from the 'MDC nn ASSIGNMENT OF ICD-10 CODES' tables (Code PDC Desc)
  sites  (icd10, site, pdf_page) from the MDC 24 trauma table (Code Site Desc): body site 1-8, 0 = not significant
The other Annex B tables (ICD-9-CM to PDC, AX lists) are all in Annex C B1/B2/B3, so they are not read here.
Stops (raises) if the layout looks changed, so bad data is never loaded.
Check alone: .venv\\Scripts\\python tools\\extract_annex_b.py "data\\<file>.pdf"
"""
import collections, re, sys

HEADER = re.compile(r"MDC\s+(\d+)\s+ASSIGNMENT\s+OF\s+(ICD-10|ICD-9-CM)\s+CODES")
AX_HEADER = re.compile(r"^\s*AX\s+ASSIGNMENT")
DX_PDC = re.compile(r"(?:(?<=\s)|^)([A-Z]\d\d(?:\.\d{1,2})?)\s+(\d{1,2}[A-Z])\s")
SITE_HEADER = re.compile(r"^\s*Code\s+Site\s+Desc")
DX_SITE = re.compile(r"(?:(?<=\s)|^)([A-Z]\d\d(?:\.\d{1,2})?)\s+([0-8])\s")


class LayoutError(Exception):
    pass


def extract(pdf_path):
    import pypdfium2 as pdfium   # C library, ~2 s for 382 pages (pdfplumber took minutes)
    rows, seen = [], set()
    sites, site_of = [], {}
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
                if section == "ICD-10" and mdc == 24 and SITE_HEADER.search(line):
                    section = "SITE"
                    continue
                if section == "SITE":
                    for code, site in DX_SITE.findall(line + " "):
                        code = code.replace(".", "")
                        if code in site_of and site_of[code] != site:
                            raise LayoutError(f"Annex B: trauma code {code} has sites {site_of[code]} and {site}")
                        if code not in site_of:
                            site_of[code] = site
                            sites.append((code, site, page_no))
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
    if len(sites) < 500:
        raise LayoutError(f"Annex B: only {len(sites)} MDC 24 trauma site rows found, layout changed?")
    return rows, sites


if __name__ == "__main__":
    r, s = extract(sys.argv[1])
    print(len(r), dict(sorted(collections.Counter(x[0] for x in r).items())))
    print(len(s), "trauma sites", dict(sorted(collections.Counter(x[1] for x in s).items())))

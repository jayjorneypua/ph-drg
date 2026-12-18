"""Builds data\\icd9_b3_fix.csv: the true ICD-9-CM code of every Annex C B3 row whose code Excel may
have cut (all digits, shorter than 4: '741' can be 74.1 or 07.41). Run once per Annex C release,
review the output, commit it, then set icd9_fix.annex_c_sha256 in config/sources.json.

How a row is resolved (Method column):
  Exact          one reading's CMS ICD-9-CM v32 short description equals the B3 description
  Similar        one reading's CMS description is clearly the same wording (similarity >= 0.6 and
                 0.2 above the other readings), e.g. 'Lower eyelid rhytidectomy' / 'Lower lid rhytidectomy'
  Reviewed       checked by hand: listed in REVIEWED below with the reason
  KeptAsWritten  no reading exists in CMS v32: a pre-v32 code that PhilHealth A2/B1 still use (e.g. 68.4)
A reading is the code as written with 0, 1 or 2 leading zeros put back (up to 4 digits).
Reference (not PhilHealth, disclosed): CMS ICD-9-CM v32 procedure short descriptions,
data\\reference\\CMS32_DESC_SHORT_SG.txt (sha256 pinned in config/sources.json).

Usage: .venv\\Scripts\\python tools\\make_icd9_fix.py
"""
import csv
import difflib
import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CONFIG = json.loads((ROOT / "config" / "sources.json").read_text(encoding="utf-8"))
OUT = ROOT / "data" / "icd9_b3_fix.csv"
HEADER = ["Icd9Raw", "ProcedureAx", "Description", "Icd9", "Method", "CmsDescription", "Note"]

# (Icd9Raw, B3 description) -> (code, reason); the automatic match could not decide these
REVIEWED = {
    ("55", "Ins d-e peripheral stent"): ("0055", "00.55 insertion of drug-eluting stent, other peripheral vessel"),
    ("66", "PTCA OR CORONARY ATHER"): ("0066", "00.66 PTCA; 66 = 06.6 lingual thyroid excision does not fit"),
    ("22", "Ventriculostomy"): ("022", "02.2 ventriculostomy (pre-v32 code, used in PhilHealth A2/B1); 00.22 is IVUS"),
    ("239", "Other ventricular shunt"): ("0239", "02.39 other ventricular shunt (CMS: vent shunt extracran NEC)"),
    ("881", "Lin rep lacer eyelid/brow"): ("0881", "08.81 linear repair of eyelid laceration"),
    ("882", "Rep lac inv lid mar par-th"): ("0882", "08.82 eyelid margin laceration repair, partial thickness"),
    ("883", "Oth rep lid lacer, par-th"): ("0883", "08.83 other eyelid laceration repair, partial thickness"),
    ("884", "Rep lac inv lid mar ful-th"): ("0884", "08.84 eyelid margin laceration repair, full thickness"),
    ("885", "Oth rep lid lacer, ful-th"): ("0885", "08.85 other eyelid laceration repair, full thickness"),
    ("139", "Other operations on lens"): ("139", "13.9 other operations on lens (pre-v32 code, in PhilHealth A2/B1); 01.39 is brain incision"),
    ("398", "Vascular body operations"): ("398", "39.8 operations on vascular bodies (pre-v32 code, in PhilHealth A2/B1); 03.98 is spinal shunt removal"),
    ("738", "Op on fetus fac delivery"): ("738", "73.8 operations on fetus to facilitate delivery (CMS: fetal ops-facilitate del)"),
}


def sha256_file(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def norm(text):
    return re.sub(r"\s+", " ", (text or "").strip().lower())


def load_cms():
    spec = CONFIG["files"]["icd9_fix"]
    path = ROOT / spec["cms_reference"]
    if sha256_file(path) != spec["cms_sha256"]:
        raise RuntimeError(f"{path.name} is not the pinned CMS ICD-9-CM v32 file")
    cms = {}
    for line in open(path, encoding="latin-1"):
        if line.strip():
            code, desc = line.split(None, 1)
            cms[code] = desc.strip()
    return cms


def resolve(raw, desc, cms):
    readings = list(dict.fromkeys(raw.zfill(k) for k in range(len(raw), 5)))
    in_cms = [code for code in readings if code in cms]
    if (raw, desc) in REVIEWED:
        code, reason = REVIEWED[(raw, desc)]
        return code, "Reviewed", cms.get(code), reason
    exact = [code for code in in_cms if norm(cms[code]) == norm(desc)]
    if len(exact) == 1:
        return exact[0], "Exact", cms[exact[0]], None
    scored = sorted(((difflib.SequenceMatcher(None, norm(cms[c]), norm(desc)).ratio(), c) for c in in_cms), reverse=True)
    if scored and scored[0][0] >= 0.6 and scored[0][0] - (scored[1][0] if len(scored) > 1 else 0) >= 0.2:
        code = scored[0][1]
        return code, "Similar", cms[code], f"similarity {scored[0][0]:.2f}"
    if not in_cms:
        return raw, "KeptAsWritten", None, "no reading in CMS v32: pre-v32 code"
    raise RuntimeError(f"B3 {raw} '{desc}' cannot be resolved: readings {[(c, cms[c]) for c in in_cms]}; add it to REVIEWED")


def main():
    import extract_annex_c
    spec = CONFIG["files"]["icd9_fix"]
    annex_c = sorted((ROOT / "data").glob("03_Annex_C*.xlsx"))[-1]
    cms = load_cms()
    rows = {}
    for _, raw, ax, desc in extract_annex_c.extract(annex_c)["c_b3"]:
        if raw and ax and raw.isdigit() and len(raw) < 4:
            code, method, cms_desc, note = resolve(raw, desc, cms)
            rows[(raw, ax, desc)] = [raw, ax, desc, code, method, cms_desc or "", note or ""]
    with open(OUT, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow(HEADER)
        writer.writerows(sorted(rows.values(), key=lambda r: (r[1], r[0], r[2])))
    counts = {}
    for r in rows.values():
        counts[r[4]] = counts.get(r[4], 0) + 1
    print(f"{OUT.name}: {len(rows)} rows from {annex_c.name}: {counts}")
    sha = sha256_file(annex_c)
    if sha != spec["annex_c_sha256"]:
        print(f"Annex C sha256 is {sha}: after review set icd9_fix.annex_c_sha256 in config/sources.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())

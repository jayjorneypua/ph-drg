"""Step 1-2: find the current PhilHealth DRG files by name, download, verify, land in data\\raw.

Never overwrites. A file whose sha256 is already in data\\raw is skipped.
Any problem (site down, 404, error page, wrong type) is a warning: the pipeline
then keeps using the files it already has.
Run alone: .venv\\Scripts\\python tools\\fetch.py
"""
import datetime, html, pathlib, re, shutil, tempfile, time, urllib.parse, urllib.request
from common import CONFIG, RAW, log, sha256_file, is_valid_file

UA = {"User-Agent": "Mozilla/5.0 (ph-drg pipeline)"}
HREF = re.compile(r'href\s*=\s*["\']([^"\'#]+)', re.I)
PAGE_EXT = re.compile(r"\.(pdf|xlsx?|docx?|zip|png|jpe?g|gif|mp4)$", re.I)


def allowed(url):
    u = urllib.parse.urlparse(url)
    return u.scheme == "https" and u.hostname in CONFIG["allowed_hosts"]


def get(url, timeout=60, tries=3):
    last = None
    for attempt in range(1, tries + 1):
        try:
            req = urllib.request.Request(url, headers=UA)
            return urllib.request.urlopen(req, timeout=timeout)
        except Exception as e:  # noqa: BLE001 - network errors are retried then reported
            last = e
            time.sleep(2 ** attempt)
    raise last


def crawl():
    """Breadth-first over allowed pages; returns {source_key: set(urls)}."""
    rules = {k: re.compile(v["pattern"]) for k, v in CONFIG["files"].items() if not v.get("local")}  # local = ours, not on PhilHealth's site
    found = {k: set() for k in rules}
    seen, queue, warnings = set(), [(s, 0) for s in CONFIG["seeds"]], []
    while queue and len(seen) < CONFIG["max_pages"]:
        url, depth = queue.pop(0)
        if url in seen or not allowed(url):
            continue
        seen.add(url)
        try:
            with get(url, timeout=30, tries=2) as r:
                if "html" not in r.headers.get("Content-Type", ""):
                    continue
                page = r.read(5_000_000).decode("utf-8", "replace")
        except Exception as e:  # noqa: BLE001
            warnings.append(f"page {url}: {e}")
            continue
        for href in HREF.findall(page):
            link = urllib.parse.urljoin(url, html.unescape(href.strip()))
            if not allowed(link):
                continue
            name = urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlparse(link).path).name)
            hit = False
            for key, rx in rules.items():
                if rx.search(name):
                    found[key].add(link)
                    hit = True
            if not hit and depth < CONFIG["max_depth"] and not PAGE_EXT.search(name):
                queue.append((link, depth + 1))
    return found, warnings, len(seen)


def download(url, kind):
    """Download to a temp file, verify type, move into data\\raw if new. Returns (path, is_new)."""
    RAW.mkdir(parents=True, exist_ok=True)
    name = urllib.parse.unquote(pathlib.PurePosixPath(urllib.parse.urlparse(url).path).name)
    name = re.sub(r"[^\w.\- ]", "_", name)
    with tempfile.NamedTemporaryFile(delete=False, dir=RAW, suffix=".part") as tmp:
        tmp_path = pathlib.Path(tmp.name)
        with get(url) as r:
            ctype = r.headers.get("Content-Type", "")
            if "html" in ctype:
                raise ValueError(f"got a web page, not a {kind} ({ctype})")
            shutil.copyfileobj(r, tmp)
    try:
        if not is_valid_file(tmp_path, kind):
            raise ValueError(f"not a valid {kind} (bad header or too small)")
        sha = sha256_file(tmp_path)
        for existing in RAW.iterdir():
            if existing.suffix != ".part" and existing.name.split("_", 2)[1:2] == [sha[:12]]:
                return existing, False
        final = RAW / f"{datetime.date.today():%Y%m%d}_{sha[:12]}_{name}"
        tmp_path.replace(final)
        return final, True
    finally:
        if tmp_path.exists():
            tmp_path.unlink()


def fetch():
    """Returns ({source_key: [(path, url, is_new)]}, warnings)."""
    log("fetch: crawling PhilHealth pages")
    found, warnings, pages = crawl()
    log(f"fetch: {pages} pages read, links found: " + ", ".join(f"{k}={len(v)}" for k, v in found.items()))
    result = {k: [] for k in found}
    for key, urls in found.items():
        kind = CONFIG["files"][key]["kind"]
        for url in sorted(urls):
            try:
                path, is_new = download(url, kind)
                result[key].append((path, url, is_new))
                log(f"fetch: {'NEW ' if is_new else 'same'} {path.name}")
            except Exception as e:  # noqa: BLE001
                warnings.append(f"{key} {url}: {e}")
    for key, items in result.items():
        if not items:
            warnings.append(f"{key}: nothing downloaded, will use local files")
    for w in warnings:
        log(f"fetch WARNING: {w}")
    return result, warnings


if __name__ == "__main__":
    fetch()

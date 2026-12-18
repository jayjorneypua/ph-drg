"""Shared helpers: paths, logging, hashing, file discovery, SQL Server connections.

Two identities, as in production:
  admin   deploys the database (tools/deploy_db.py). Windows login, or PHDRG_ADMIN_USER / PHDRG_ADMIN_PWD (CI).
  loader  runs the pipeline (tools/pipeline.py). SQL login phdrg_loader, password in PHDRG_LOADER_PWD.
"""
import datetime
import hashlib
import json
import os
import pathlib
import re
from typing import Any, Dict, List, Optional

import pyodbc

ROOT: pathlib.Path = pathlib.Path(__file__).resolve().parent.parent
DATA: pathlib.Path = ROOT / "data"
RAW: pathlib.Path = DATA / "raw"
DB_DIR: pathlib.Path = ROOT / "db"
CONFIG: Dict[str, Any] = json.loads((ROOT / "config" / "sources.json").read_text(encoding="utf-8"))
LOADER_LOGIN: str = "phdrg_loader"
API_LOGIN: str = "phdrg_api"
MAGIC: Dict[str, bytes] = {"pdf": b"%PDF", "xlsx": b"PK\x03\x04", "csv": b"Mdc,", "icd9csv": b"Icd9"}


def log(message: str) -> None:
    print(f"{datetime.datetime.now():%H:%M:%S} {message}", flush=True)


def sha256_file(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def published_date(name: str) -> Optional[datetime.date]:
    """'..._05_2026...' or '...(10_2026)...' -> first day of that month, else None."""
    m = re.search(r"(?<!\d)(0[1-9]|1[0-2])_(20\d\d)(?!\d)", name)
    return datetime.date(int(m.group(2)), int(m.group(1)), 1) if m else None


def is_valid_file(path: pathlib.Path, kind: str, min_bytes: int = 10_000) -> bool:
    if not path.is_file() or path.stat().st_size < min_bytes:
        return False
    with open(path, "rb") as f:
        return f.read(4) == MAGIC[kind]


def latest_local(source_key: str) -> Optional[pathlib.Path]:
    """Newest valid file for a source in data/raw then data/ (by month in the name, then modified time)."""
    spec = CONFIG["files"][source_key]
    pattern = re.compile(spec["pattern"])
    found: List[pathlib.Path] = [
        p for d in (RAW, DATA) if d.exists() for p in d.iterdir()
        if pattern.search(p.name) and is_valid_file(p, spec["kind"])
    ]
    if not found:
        return None
    return max(found, key=lambda p: (published_date(p.name) or datetime.date.min, p.stat().st_mtime))


def pick_driver() -> str:
    preferred: List[str] = ["ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server"]
    installed: List[str] = pyodbc.drivers()
    for name in preferred:
        if name in installed:
            return name
    raise RuntimeError("No SQL Server ODBC driver found. Installed: " + ", ".join(installed))


def connect(server: str, database: str, identity: str, autocommit: bool = False) -> pyodbc.Connection:
    base = f"Driver={{{pick_driver()}}};Server={server};Database={database};Encrypt=yes;TrustServerCertificate=yes;"
    if identity == "loader":
        password = os.environ.get("PHDRG_LOADER_PWD")
        if not password:
            raise RuntimeError("PHDRG_LOADER_PWD is not set")
        auth = f"UID={LOADER_LOGIN};PWD={{{password}}};"
    elif identity == "api":
        password = os.environ.get("PHDRG_API_PWD")
        if not password:
            raise RuntimeError("PHDRG_API_PWD is not set")
        auth = f"UID={API_LOGIN};PWD={{{password}}};"
    elif identity == "admin":
        user, password = os.environ.get("PHDRG_ADMIN_USER"), os.environ.get("PHDRG_ADMIN_PWD")
        auth = f"UID={user};PWD={{{password}}};" if user and password else "Trusted_Connection=yes;"
    else:
        raise ValueError(f"unknown identity {identity}")
    return pyodbc.connect(base + auth, autocommit=autocommit)


def first_result(cursor: pyodbc.Cursor) -> pyodbc.Cursor:
    """Skips row-count results until the first real result set (procedures that write then SELECT)."""
    while cursor.description is None and cursor.nextset():
        pass
    return cursor

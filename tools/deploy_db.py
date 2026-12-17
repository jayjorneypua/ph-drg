"""Deploys the PhDrg database as admin: creates it if missing, runs db/*.sql in order (all rerunnable),
then creates or updates the phdrg_loader login and puts it in the pipeline_loader role.

Usage:  .venv\\Scripts\\python tools\\deploy_db.py            deploy (safe to rerun)
        .venv\\Scripts\\python tools\\deploy_db.py --drop     drop the database first (full reset)
Needs:  PHDRG_LOADER_PWD (password for the loader login). Admin = Windows login unless
        PHDRG_ADMIN_USER / PHDRG_ADMIN_PWD are set (CI).
"""
import argparse
import os
import re
import sys

from common import DB_DIR, LOADER_LOGIN, connect, log


def run_script(cursor, path) -> None:
    text = path.read_text(encoding="utf-8-sig")
    for batch in re.split(r"^\s*GO\s*$", text, flags=re.I | re.M):
        if batch.strip():
            cursor.execute(batch)
            while cursor.nextset():
                pass


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--server", default=os.environ.get("PHDRG_SQL_SERVER", "localhost"))
    parser.add_argument("--database", default="PhDrg")
    parser.add_argument("--drop", action="store_true")
    args = parser.parse_args()

    loader_password = os.environ.get("PHDRG_LOADER_PWD")
    if not loader_password:
        raise RuntimeError("PHDRG_LOADER_PWD is not set")
    db = args.database
    if not re.fullmatch(r"\w+", db):
        raise ValueError("database name must be letters, digits or _")

    master = connect(args.server, "master", "admin", autocommit=True)
    cur = master.cursor()
    if args.drop:
        cur.execute(f"IF DB_ID(N'{db}') IS NOT NULL BEGIN ALTER DATABASE [{db}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE DROP DATABASE [{db}] END")
        log(f"dropped {db}")
    cur.execute(f"IF DB_ID(N'{db}') IS NULL CREATE DATABASE [{db}]")
    pwd_sql = loader_password.replace("'", "''")
    cur.execute(
        f"IF SUSER_ID(N'{LOADER_LOGIN}') IS NULL "
        f"CREATE LOGIN [{LOADER_LOGIN}] WITH PASSWORD = N'{pwd_sql}', CHECK_POLICY = ON, DEFAULT_DATABASE = [{db}] "
        f"ELSE ALTER LOGIN [{LOADER_LOGIN}] WITH PASSWORD = N'{pwd_sql}'")
    master.close()

    con = connect(args.server, db, "admin", autocommit=True)
    cur = con.cursor()
    for path in sorted(DB_DIR.glob("*.sql")):
        log(f"deploy {path.name}")
        run_script(cur, path)
    cur.execute(
        f"IF USER_ID(N'{LOADER_LOGIN}') IS NULL CREATE USER [{LOADER_LOGIN}] FOR LOGIN [{LOADER_LOGIN}] "
        f"IF NOT EXISTS (SELECT 1 FROM sys.database_role_members AS m "
        f"JOIN sys.database_principals AS r ON r.principal_id = m.role_principal_id "
        f"JOIN sys.database_principals AS u ON u.principal_id = m.member_principal_id "
        f"WHERE r.name = N'pipeline_loader' AND u.name = N'{LOADER_LOGIN}') "
        f"ALTER ROLE pipeline_loader ADD MEMBER [{LOADER_LOGIN}]")
    con.close()
    log(f"deployed {db}, login {LOADER_LOGIN} in role pipeline_loader")
    return 0


if __name__ == "__main__":
    sys.exit(main())

"""Deploys the PhDrg database as admin: creates it if missing, runs db/*.sql in order (all rerunnable),
then creates or updates the phdrg_loader login (role pipeline_loader) and the phdrg_api login (role
grouper_api: execute drg.spClaim_Group only).

Usage:  .venv\\Scripts\\python tools\\deploy_db.py            deploy (safe to rerun)
        .venv\\Scripts\\python tools\\deploy_db.py --drop     drop the database first (full reset)
Needs:  PHDRG_LOADER_PWD and PHDRG_API_PWD (passwords for the two logins). Admin = Windows login unless
        PHDRG_ADMIN_USER / PHDRG_ADMIN_PWD are set (CI).
"""
import argparse
import os
import re
import sys

from common import API_LOGIN, DB_DIR, LOADER_LOGIN, connect, log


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

    passwords = {LOADER_LOGIN: os.environ.get("PHDRG_LOADER_PWD"), API_LOGIN: os.environ.get("PHDRG_API_PWD")}
    for login, variable in ((LOADER_LOGIN, "PHDRG_LOADER_PWD"), (API_LOGIN, "PHDRG_API_PWD")):
        if not passwords[login]:
            raise RuntimeError(f"{variable} is not set")
    db = args.database
    if not re.fullmatch(r"\w+", db):
        raise ValueError("database name must be letters, digits or _")

    master = connect(args.server, "master", "admin", autocommit=True)
    cur = master.cursor()
    if args.drop:
        cur.execute(f"IF DB_ID(N'{db}') IS NOT NULL BEGIN ALTER DATABASE [{db}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE DROP DATABASE [{db}] END")
        log(f"dropped {db}")
    cur.execute(f"IF DB_ID(N'{db}') IS NULL CREATE DATABASE [{db}]")
    for login, password in passwords.items():
        pwd_sql = password.replace("'", "''")
        cur.execute(
            f"IF SUSER_ID(N'{login}') IS NULL "
            f"CREATE LOGIN [{login}] WITH PASSWORD = N'{pwd_sql}', CHECK_POLICY = ON, DEFAULT_DATABASE = [{db}] "
            f"ELSE ALTER LOGIN [{login}] WITH PASSWORD = N'{pwd_sql}'")
    master.close()

    con = connect(args.server, db, "admin", autocommit=True)
    cur = con.cursor()
    for path in sorted(DB_DIR.glob("*.sql")):
        log(f"deploy {path.name}")
        run_script(cur, path)
    for login, role in ((LOADER_LOGIN, "pipeline_loader"), (API_LOGIN, "grouper_api")):
        cur.execute(
            f"IF USER_ID(N'{login}') IS NULL CREATE USER [{login}] FOR LOGIN [{login}] "
            f"IF NOT EXISTS (SELECT 1 FROM sys.database_role_members AS m "
            f"JOIN sys.database_principals AS r ON r.principal_id = m.role_principal_id "
            f"JOIN sys.database_principals AS u ON u.principal_id = m.member_principal_id "
            f"WHERE r.name = N'{role}' AND u.name = N'{login}') "
            f"ALTER ROLE {role} ADD MEMBER [{login}]")
    con.close()
    log(f"deployed {db}, logins {LOADER_LOGIN} (pipeline_loader) and {API_LOGIN} (grouper_api)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

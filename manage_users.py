#!/usr/bin/env python3
"""Local account administration for Flussonic Dashboard 1.2."""
from __future__ import annotations

import argparse
import getpass
import os
import sys
from pathlib import Path


def load_env_file() -> None:
    env_path = Path(__file__).resolve().parent / ".env"
    if not env_path.exists():
        return
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip()
        if value and value[0] == value[-1] and value[0] in {"'", '"'}:
            value = value[1:-1]
        os.environ.setdefault(key, value)


load_env_file()

import app


def find_user(username: str):
    with app.get_db() as conn:
        return conn.execute(
            "SELECT * FROM dashboard_users WHERE username=? COLLATE NOCASE", (username,)
        ).fetchone()


def list_users() -> None:
    with app.get_db() as conn:
        rows = conn.execute(
            "SELECT id,username,customer_ref,role,status,created_at,approved_at,last_login_at "
            "FROM dashboard_users ORDER BY id"
        ).fetchall()
    print(f"{'ID':<5} {'USERNAME':<24} {'ROLE':<8} {'STATUS':<10} {'CUSTOMER':<28} LAST LOGIN")
    for row in rows:
        customer = app.get_customer_by_ref(row["customer_ref"])
        customer_name = customer["customer_name"] if customer else "-"
        print(
            f"{row['id']:<5} {row['username']:<24} {row['role']:<8} {row['status']:<10} "
            f"{customer_name[:27]:<28} {row['last_login_at'] or '-'}"
        )


def set_status(username: str, status: str) -> None:
    row = find_user(username)
    if not row:
        raise SystemExit(f"User not found: {username}")
    if row["role"] == "admin" and status != "active":
        raise SystemExit("Refusing to disable or reject an administrator with this command.")
    approved_at = app.iso_now() if status == "active" else ""
    with app.get_db() as conn:
        conn.execute(
            "UPDATE dashboard_users SET status=?, approved_at=? WHERE id=?",
            (status, approved_at, row["id"]),
        )
        if status != "active":
            conn.execute("DELETE FROM dashboard_sessions WHERE user_id=?", (row["id"],))
    print(f"{username}: status changed to {status}")


def reset_password(username: str) -> None:
    row = find_user(username)
    if not row:
        raise SystemExit(f"User not found: {username}")
    password = getpass.getpass("New password: ")
    confirm = getpass.getpass("Confirm password: ")
    if password != confirm:
        raise SystemExit("Passwords do not match.")
    if len(password) < app.SETTINGS.password_min_length:
        raise SystemExit(
            f"Password must be at least {app.SETTINGS.password_min_length} characters."
        )
    salt, digest = app.create_password_record(password)
    with app.get_db() as conn:
        conn.execute(
            "UPDATE dashboard_users SET password_salt=?, password_hash=? WHERE id=?",
            (salt, digest, row["id"]),
        )
        conn.execute("DELETE FROM dashboard_sessions WHERE user_id=?", (row["id"],))
    print(f"Password reset for {username}. Existing sessions were signed out.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("list", help="List dashboard accounts")
    for command in ("approve", "enable", "disable", "reject", "reset-password"):
        p = sub.add_parser(command)
        p.add_argument("username")
    args = parser.parse_args()
    if args.command == "list":
        list_users()
    elif args.command in {"approve", "enable"}:
        set_status(args.username, "active")
    elif args.command == "disable":
        set_status(args.username, "disabled")
    elif args.command == "reject":
        set_status(args.username, "rejected")
    elif args.command == "reset-password":
        reset_password(args.username)
    else:
        parser.error("Unknown command")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("Cancelled")

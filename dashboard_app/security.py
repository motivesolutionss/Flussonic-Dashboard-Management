from __future__ import annotations

import hashlib
import hmac
import re
import secrets
import threading
import time
from typing import Any

from .config import SETTINGS
from .db import get_db
from .utils import iso_now

USERNAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{2,39}$")
SESSION_COOKIE = "fsdash_session"
RATE_LOCK = threading.Lock()
RATE_BUCKETS: dict[tuple[str, str], list[float]] = {}


def password_hash(password: str, salt: bytes) -> bytes:
    password_bytes = password.encode("utf-8")
    if hasattr(hashlib, "scrypt"):
        return hashlib.scrypt(password_bytes, salt=salt, n=2**14, r=8, p=1, dklen=32)
    # Some Apple-provided Python builds omit scrypt; fall back to a portable KDF for local use.
    return hashlib.pbkdf2_hmac("sha256", password_bytes, salt, 200_000, dklen=32)


def create_password_record(password: str) -> tuple[bytes, bytes]:
    salt = secrets.token_bytes(16)
    return salt, password_hash(password, salt)


def verify_password(password: str, salt: bytes, expected: bytes) -> bool:
    try:
        actual = password_hash(password, bytes(salt))
        return hmac.compare_digest(actual, bytes(expected))
    except (TypeError, ValueError):
        return False


def customer_reference(token: str) -> str:
    return hashlib.sha256(("flussonic-customer:" + token).encode("utf-8")).hexdigest()


def rate_allowed(ip: str, action: str, limit: int = 10, window_seconds: int = 300) -> bool:
    now = time.time()
    key = (ip, action)
    with RATE_LOCK:
        recent = [stamp for stamp in RATE_BUCKETS.get(key, []) if now - stamp < window_seconds]
        if len(recent) >= limit:
            RATE_BUCKETS[key] = recent
            return False
        recent.append(now)
        RATE_BUCKETS[key] = recent
        return True


def cleanup_web_sessions() -> None:
    now = int(time.time())
    with get_db() as conn:
        conn.execute("DELETE FROM dashboard_sessions WHERE expires_at <= ?", (now,))


def bootstrap_admin() -> None:
    username = SETTINGS.bootstrap_admin_user.strip()
    password = SETTINGS.bootstrap_admin_password
    with get_db() as conn:
        row = conn.execute("SELECT COUNT(*) AS count FROM dashboard_users WHERE role='admin'").fetchone()
        if row and int(row["count"]) > 0:
            return
        if not username or password == "change-me" or len(password) < SETTINGS.password_min_length:
            raise RuntimeError(
                "No dashboard admin exists. Set ADMIN_USERNAME and ADMIN_PASSWORD "
                f"(minimum {SETTINGS.password_min_length} characters), then restart once."
            )
        salt, digest = create_password_record(password)
        conn.execute(
            """
            INSERT INTO dashboard_users(
                username,password_salt,password_hash,customer_ref,role,status,created_at,approved_at
            ) VALUES(?,?,?,?,?,?,?,?)
            """,
            (username, salt, digest, "", "admin", "active", iso_now(), iso_now()),
        )
        print(f"Created initial dashboard administrator: {username}")


def create_web_session(user_id: int, ip: str, user_agent: str) -> tuple[str, str]:
    raw_token = secrets.token_urlsafe(32)
    token_digest = hashlib.sha256(raw_token.encode("ascii")).hexdigest()
    csrf = secrets.token_urlsafe(24)
    now = int(time.time())
    expires = now + SETTINGS.session_hours * 3600
    with get_db() as conn:
        conn.execute("DELETE FROM dashboard_sessions WHERE expires_at <= ?", (now,))
        conn.execute(
            """
            INSERT INTO dashboard_sessions(
                token_hash,user_id,csrf_token,created_at,expires_at,last_seen_at,ip_address,user_agent
            ) VALUES(?,?,?,?,?,?,?,?)
            """,
            (token_digest, user_id, csrf, now, expires, now, ip[:100], user_agent[:500]),
        )
        conn.execute("UPDATE dashboard_users SET last_login_at=? WHERE id=?", (iso_now(), user_id))
    return raw_token, csrf


def delete_web_session(raw_token: str) -> None:
    if not raw_token:
        return
    digest = hashlib.sha256(raw_token.encode("ascii", errors="ignore")).hexdigest()
    with get_db() as conn:
        conn.execute("DELETE FROM dashboard_sessions WHERE token_hash=?", (digest,))


def lookup_web_session(raw_token: str) -> dict[str, Any] | None:
    if not raw_token:
        return None
    digest = hashlib.sha256(raw_token.encode("ascii", errors="ignore")).hexdigest()
    now = int(time.time())
    with get_db() as conn:
        row = conn.execute(
            """
            SELECT s.token_hash,s.csrf_token,s.expires_at,u.id AS user_id,u.username,u.customer_ref,
                   u.role,u.status,u.created_at,u.approved_at,u.last_login_at
            FROM dashboard_sessions s
            JOIN dashboard_users u ON u.id=s.user_id
            WHERE s.token_hash=? AND s.expires_at>?
            """,
            (digest, now),
        ).fetchone()
        if not row or row["status"] != "active":
            if row:
                conn.execute("DELETE FROM dashboard_sessions WHERE token_hash=?", (digest,))
            return None
        conn.execute("UPDATE dashboard_sessions SET last_seen_at=? WHERE token_hash=?", (now, digest))
        return dict(row)

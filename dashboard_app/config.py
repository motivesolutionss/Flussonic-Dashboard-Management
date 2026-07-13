from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

APP_VERSION = "1.3.2"
PROJECT_ROOT = Path(__file__).resolve().parent.parent


def env(name: str, default: str = "") -> str:
    return os.getenv(name, default).strip()


def env_bool(name: str, default: bool) -> bool:
    value = env(name, "true" if default else "false").lower()
    return value in {"1", "true", "yes", "on"}


@dataclass(frozen=True)
class Settings:
    host: str = env("HOST", "0.0.0.0")
    port: int = int(env("PORT", "8090"))
    flussonic_url: str = env("FLUSSONIC_URL", "http://127.0.0.1:8080").rstrip("/")
    api_prefix: str = env("FLUSSONIC_API_PREFIX", "/streamer/api/v3")
    flussonic_user: str = env("FLUSSONIC_USER", "viewuser")
    flussonic_password: str = env("FLUSSONIC_PASSWORD", "viewpass")
    flussonic_stream_restart_path: str = env("FLUSSONIC_STREAM_RESTART_PATH", "/streams/{name}/restart")
    flussonic_stream_restart_method: str = env("FLUSSONIC_STREAM_RESTART_METHOD", "POST").upper()
    flussonic_stream_stop_path: str = env("FLUSSONIC_STREAM_STOP_PATH", "/streams/{name}/stop")
    flussonic_stream_stop_method: str = env("FLUSSONIC_STREAM_STOP_METHOD", "POST").upper()
    flussonic_stream_start_path: str = env("FLUSSONIC_STREAM_START_PATH", "/streams/{name}/start")
    flussonic_stream_start_method: str = env("FLUSSONIC_STREAM_START_METHOD", "POST").upper()
    public_stream_base_url: str = env("PUBLIC_STREAM_BASE_URL", "").rstrip("/")
    token_query_key: str = env("TOKEN_QUERY_KEY", "token")
    bootstrap_admin_user: str = env("ADMIN_USERNAME", env("DASHBOARD_USER", "admin"))
    bootstrap_admin_password: str = env("ADMIN_PASSWORD", env("DASHBOARD_PASSWORD", "change-me"))
    self_registration_enabled: bool = env_bool("SELF_REGISTRATION_ENABLED", True)
    registration_requires_approval: bool = env_bool("REGISTRATION_REQUIRES_APPROVAL", True)
    registration_invite_code: str = env("REGISTRATION_INVITE_CODE", "")
    session_hours: int = max(1, int(env("SESSION_HOURS", "12")))
    cookie_secure: bool = env_bool("COOKIE_SECURE", False)
    password_min_length: int = max(10, int(env("PASSWORD_MIN_LENGTH", "12")))
    customers_file: Path = Path(env("CUSTOMERS_FILE", str(PROJECT_ROOT / "customers.json")))
    data_dir: Path = Path(env("DATA_DIR", str(PROJECT_ROOT / "data")))
    flussonic_config_file: Path = Path(env("FLUSSONIC_CONFIG_FILE", "/etc/flussonic/flussonic.conf"))
    channel_categories_file: Path = Path(
        env("CHANNEL_CATEGORIES_FILE", str(PROJECT_ROOT / "channel_categories.json"))
    )
    allowed_channel_source: str = env("ALLOWED_CHANNEL_SOURCE", "auth_backends").lower()
    legacy_allowed_fallback: bool = env_bool("LEGACY_ALLOWED_CHANNEL_FALLBACK", True)
    refresh_seconds: int = max(5, int(env("REFRESH_SECONDS", "20")))
    request_timeout: int = max(2, int(env("REQUEST_TIMEOUT", "10")))
    new_channel_days: int = max(1, int(env("NEW_CHANNEL_DAYS", "7")))
    max_api_records: int = max(100, int(env("MAX_API_RECORDS", "10000")))

    @property
    def api_base(self) -> str:
        return self.flussonic_url + "/" + self.api_prefix.strip("/")

    @property
    def stream_restart_enabled(self) -> bool:
        return bool(
            self.flussonic_stream_restart_path.strip()
            or (self.flussonic_stream_stop_path.strip() and self.flussonic_stream_start_path.strip())
        )

    @property
    def playback_base(self) -> str:
        return self.public_stream_base_url or self.flussonic_url


SETTINGS = Settings()
SETTINGS.data_dir.mkdir(parents=True, exist_ok=True)

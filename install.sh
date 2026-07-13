#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${INSTALL_DIR:-/opt/flussonic-live-dashboard}"
SERVICE_NAME="${SERVICE_NAME:-flussonic-dashboard}"
NON_INTERACTIVE="${NON_INTERACTIVE:-0}"

fail() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "[$(date +%H:%M:%S)] $*"; }

[[ ${EUID} -eq 0 ]] || fail "Run with sudo/root."
[[ -f "$SOURCE_DIR/app.py" ]] || fail "app.py is missing from the package."

install_packages() {
  local missing=()
  command -v python3 >/dev/null 2>&1 || missing+=(python3)
  command -v rsync >/dev/null 2>&1 || missing+=(rsync)
  command -v curl >/dev/null 2>&1 || missing+=(curl)
  if ((${#missing[@]})); then
    command -v apt-get >/dev/null 2>&1 || fail "Missing: ${missing[*]}; apt-get is unavailable."
    log "Installing required packages: ${missing[*]}"
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y "${missing[@]}" ca-certificates
  fi
}

prompt_value() {
  local variable="$1" label="$2" default="$3" secret="${4:-0}" value=""
  value="${!variable:-}"
  if [[ -z "$value" && "$NON_INTERACTIVE" != "1" && -t 0 ]]; then
    if [[ "$secret" == "1" ]]; then
      read -r -s -p "$label${default:+ [$default]}: " value
      echo
    else
      read -r -p "$label${default:+ [$default]}: " value
    fi
  fi
  value="${value:-$default}"
  printf -v "$variable" '%s' "$value"
}

write_env_line() {
  local key="$1" value="$2"
  printf '%s=%q\n' "$key" "$value"
}

install_packages

EXISTING=0
if [[ -d "$INSTALL_DIR" && -f "$INSTALL_DIR/app.py" ]]; then
  EXISTING=1
  BACKUP_DIR="${INSTALL_DIR}.backup.$(date +%Y%m%d-%H%M%S)"
  log "Backing up existing installation to $BACKUP_DIR"
  cp -a "$INSTALL_DIR" "$BACKUP_DIR"
fi

log "Installing dashboard files into $INSTALL_DIR"
mkdir -p "$INSTALL_DIR"
if [[ "$EXISTING" == "1" ]]; then
  rsync -a --delete \
    --exclude='.env' \
    --exclude='customers.json' \
    --exclude='channel_categories.json' \
    --exclude='data/' \
    --exclude='backups/' \
    "$SOURCE_DIR/" "$INSTALL_DIR/"
  [[ -f "$INSTALL_DIR/channel_categories.json" ]] || \
    install -m 0600 "$SOURCE_DIR/channel_categories.json" "$INSTALL_DIR/channel_categories.json"
else
  rsync -a --delete --exclude='.env' "$SOURCE_DIR/" "$INSTALL_DIR/"
fi

chmod 0755 "$INSTALL_DIR/app.py" "$INSTALL_DIR/start.sh" "$INSTALL_DIR/manage_users.py"
chmod 0755 "$INSTALL_DIR/install.sh" "$INSTALL_DIR/update.sh" "$INSTALL_DIR/upgrade_existing.sh" "$INSTALL_DIR/uninstall.sh" "$INSTALL_DIR/backup.sh"
chmod 0600 "$INSTALL_DIR/customers.json" "$INSTALL_DIR/channel_categories.json" 2>/dev/null || true
mkdir -p "$INSTALL_DIR/data" "$INSTALL_DIR/backups"
chmod 0700 "$INSTALL_DIR/data" "$INSTALL_DIR/backups"
chmod 0600 "$INSTALL_DIR/data/dashboard.sqlite3" 2>/dev/null || true

ENV_FILE="$INSTALL_DIR/.env"
if [[ ! -f "$ENV_FILE" ]]; then
  SERVER_IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
  prompt_value APP_PORT "Dashboard port" "8090"
  prompt_value FLUSSONIC_URL "Flussonic API URL" "http://127.0.0.1:8080"
  prompt_value FLUSSONIC_USER "Flussonic view_auth username" "dashboard_view"
  prompt_value FLUSSONIC_PASSWORD "Flussonic view_auth password" "" 1
  prompt_value PUBLIC_STREAM_BASE_URL "Public Flussonic playback URL" "http://${SERVER_IP:-SERVER-IP}:8080"
  prompt_value FLUSSONIC_CONFIG_FILE "Flussonic configuration file" "/etc/flussonic/flussonic.conf"
  prompt_value COOKIE_SECURE "Secure login cookie (true only behind HTTPS)" "false"

  [[ -n "$FLUSSONIC_PASSWORD" ]] || fail \
    "FLUSSONIC_PASSWORD is required. Re-run interactively or set it before running NON_INTERACTIVE=1."

  HAS_ADMIN="$(python3 - "$INSTALL_DIR/data/dashboard.sqlite3" <<'PY'
import sqlite3, sys
path=sys.argv[1]
try:
    con=sqlite3.connect(path)
    row=con.execute("SELECT COUNT(*) FROM dashboard_users WHERE role='admin'").fetchone()
    print(1 if row and row[0] else 0)
except Exception:
    print(0)
PY
)"
  ADMIN_USERNAME="admin"
  ADMIN_PASSWORD=""
  if [[ "$HAS_ADMIN" != "1" ]]; then
    prompt_value ADMIN_USERNAME "Initial administrator username" "admin"
    prompt_value ADMIN_PASSWORD "Initial administrator password" "" 1
    if [[ -z "$ADMIN_PASSWORD" ]]; then
      ADMIN_PASSWORD="$(python3 - <<'PY'
import secrets
print(secrets.token_urlsafe(24))
PY
)"
      echo "Generated initial administrator password: $ADMIN_PASSWORD"
      echo "Save it now; it is only shown once."
    fi
    ((${#ADMIN_PASSWORD} >= 12)) || fail "Administrator password must be at least 12 characters."
  fi

  log "Creating protected environment file"
  {
    write_env_line HOST "0.0.0.0"
    write_env_line PORT "$APP_PORT"
    write_env_line FLUSSONIC_URL "$FLUSSONIC_URL"
    write_env_line FLUSSONIC_API_PREFIX "/streamer/api/v3"
    write_env_line FLUSSONIC_USER "$FLUSSONIC_USER"
    write_env_line FLUSSONIC_PASSWORD "$FLUSSONIC_PASSWORD"
    write_env_line PUBLIC_STREAM_BASE_URL "$PUBLIC_STREAM_BASE_URL"
    write_env_line TOKEN_QUERY_KEY "token"
    write_env_line FLUSSONIC_CONFIG_FILE "$FLUSSONIC_CONFIG_FILE"
    write_env_line CUSTOMERS_FILE "$INSTALL_DIR/customers.json"
    write_env_line CHANNEL_CATEGORIES_FILE "$INSTALL_DIR/channel_categories.json"
    write_env_line DATA_DIR "$INSTALL_DIR/data"
    write_env_line ALLOWED_CHANNEL_SOURCE "auth_backends"
    write_env_line LEGACY_ALLOWED_CHANNEL_FALLBACK "false"
    write_env_line REFRESH_SECONDS "20"
    write_env_line REQUEST_TIMEOUT "10"
    write_env_line NEW_CHANNEL_DAYS "7"
    write_env_line MAX_API_RECORDS "10000"
    write_env_line SESSION_HOURS "12"
    write_env_line PASSWORD_MIN_LENGTH "12"
    write_env_line SELF_REGISTRATION_ENABLED "true"
    write_env_line REGISTRATION_REQUIRES_APPROVAL "true"
    write_env_line REGISTRATION_INVITE_CODE ""
    write_env_line COOKIE_SECURE "$COOKIE_SECURE"
    write_env_line ADMIN_USERNAME "$ADMIN_USERNAME"
    write_env_line ADMIN_PASSWORD "$ADMIN_PASSWORD"
  } > "$ENV_FILE"
  chmod 0600 "$ENV_FILE"
else
  log "Preserving existing $ENV_FILE"
  APP_PORT="$(sed -n 's/^PORT=//p' "$ENV_FILE" | tail -1 | tr -d "'\"")"
  APP_PORT="${APP_PORT:-8090}"
fi

log "Checking application syntax and bundled tests"
python3 -m py_compile "$INSTALL_DIR/app.py" "$INSTALL_DIR/manage_users.py"
(
  cd "$INSTALL_DIR"
  python3 -m unittest discover -s tests -p 'test_*.py'
)

if [[ -f "$INSTALL_DIR/data/dashboard.sqlite3" ]]; then
  python3 - "$INSTALL_DIR/data/dashboard.sqlite3" <<'PY'
import sqlite3, sys
path=sys.argv[1]
con=sqlite3.connect(path)
result=con.execute("PRAGMA integrity_check").fetchone()[0]
if result != "ok":
    raise SystemExit(f"SQLite integrity check failed: {result}")
con.execute("DELETE FROM dashboard_sessions")
con.commit()
con.close()
print("SQLite integrity check: ok; old browser sessions cleared")
PY
fi

log "Creating systemd service: $SERVICE_NAME"
cat > "/etc/systemd/system/${SERVICE_NAME}.service" <<EOF
[Unit]
Description=Flussonic Customer Dashboard
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=${INSTALL_DIR}
ExecStart=${INSTALL_DIR}/start.sh
Restart=always
RestartSec=3
TimeoutStopSec=20

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable "$SERVICE_NAME" >/dev/null
systemctl restart "$SERVICE_NAME"
sleep 3

if ! systemctl is-active --quiet "$SERVICE_NAME"; then
  systemctl --no-pager --full status "$SERVICE_NAME" || true
  journalctl -u "$SERVICE_NAME" -n 80 --no-pager || true
  fail "Dashboard service did not start."
fi

if curl -fsS --max-time 10 "http://127.0.0.1:${APP_PORT:-8090}/health" >/dev/null; then
  log "Health check passed."
else
  journalctl -u "$SERVICE_NAME" -n 80 --no-pager || true
  fail "Service is running but the health check failed on port ${APP_PORT:-8090}."
fi

cat <<EOF

Installation complete.

Dashboard:  http://SERVER-IP:${APP_PORT:-8090}
Application: $INSTALL_DIR
Service:     $SERVICE_NAME
Settings:    $ENV_FILE

Commands:
  systemctl status $SERVICE_NAME
  systemctl restart $SERVICE_NAME
  journalctl -u $SERVICE_NAME -f

For Internet access, use HTTPS/reverse proxy and then set COOKIE_SECURE=true.
EOF

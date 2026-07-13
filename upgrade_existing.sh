#!/usr/bin/env bash
set -Eeuo pipefail

SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="${TARGET_DIR:-/opt/flussonic-live-dashboard}"
SERVICE_NAME="${SERVICE_NAME:-flussonic-dashboard}"
APP_PORT="${APP_PORT:-8090}"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="${TARGET_DIR}/backups/full-upgrade-${STAMP}"

fail() { echo "ERROR: $*" >&2; exit 1; }

[[ ${EUID} -eq 0 ]] || fail "Run with sudo/root."
[[ -f "$TARGET_DIR/app.py" ]] || fail "Existing dashboard not found: $TARGET_DIR"
[[ -f "$SOURCE_DIR/app.py" ]] || fail "Package app.py is missing."
[[ -f "$SOURCE_DIR/channel_categories.json" ]] || fail "Package channel_categories.json is missing."

mkdir -p "$BACKUP_DIR"
for item in app.py manage_users.py start.sh customers.json channel_categories.json data .env; do
  [[ -e "$TARGET_DIR/$item" ]] && cp -a "$TARGET_DIR/$item" "$BACKUP_DIR/"
done

# Application source and documentation.
install -m 0755 "$SOURCE_DIR/app.py" "$TARGET_DIR/app.py"
install -m 0755 "$SOURCE_DIR/manage_users.py" "$TARGET_DIR/manage_users.py"
install -m 0755 "$SOURCE_DIR/start.sh" "$TARGET_DIR/start.sh"
install -m 0755 "$SOURCE_DIR/backup.sh" "$TARGET_DIR/backup.sh"
install -m 0755 "$SOURCE_DIR/update.sh" "$TARGET_DIR/update.sh"
install -m 0755 "$SOURCE_DIR/uninstall.sh" "$TARGET_DIR/uninstall.sh"
install -m 0755 "$SOURCE_DIR/apply_584_mapping_to_existing_server.sh" \
  "$TARGET_DIR/apply_584_mapping_to_existing_server.sh"
install -m 0644 "$SOURCE_DIR/channel_categories.json" "$TARGET_DIR/channel_categories.json"
install -m 0644 "$SOURCE_DIR/expected_dashboard_stats.json" "$TARGET_DIR/expected_dashboard_stats.json"

for doc in CHANGELOG.md README_INSTALL.md README_FULL_PACKAGE.md SECURITY.md \
           UPDATE_TO_V1.2.md UPDATE_TO_V1.3.md ROADMAP_V1.4.md; do
  [[ -f "$SOURCE_DIR/$doc" ]] && install -m 0644 "$SOURCE_DIR/$doc" "$TARGET_DIR/$doc"
done

rm -rf "$TARGET_DIR/tests"
cp -a "$SOURCE_DIR/tests" "$TARGET_DIR/tests"

# Preserve the API password and all customer/user data, but align mapping settings.
python3 - "$TARGET_DIR/.env" "$TARGET_DIR" <<'PY'
from pathlib import Path
import sys

env_path = Path(sys.argv[1])
target = Path(sys.argv[2])
if not env_path.exists():
    raise SystemExit(f"Missing environment file: {env_path}")

updates = {
    "CHANNEL_CATEGORIES_FILE": str(target / "channel_categories.json"),
    "ALLOWED_CHANNEL_SOURCE": "auth_backends",
    "LEGACY_ALLOWED_CHANNEL_FALLBACK": "false",
    "MAX_API_RECORDS": "10000",
}

lines = env_path.read_text(encoding="utf-8").splitlines()
result = []
seen = set()
for line in lines:
    if "=" in line and not line.lstrip().startswith("#"):
        key = line.split("=", 1)[0].strip()
        if key in updates:
            result.append(f"{key}={updates[key]}")
            seen.add(key)
            continue
    result.append(line)
for key, value in updates.items():
    if key not in seen:
        result.append(f"{key}={value}")
env_path.write_text("\n".join(result) + "\n", encoding="utf-8")
PY
chmod 0600 "$TARGET_DIR/.env"
chmod 0600 "$TARGET_DIR/customers.json" 2>/dev/null || true
chmod 0600 "$TARGET_DIR/data/dashboard.sqlite3" 2>/dev/null || true

python3 -m py_compile "$TARGET_DIR/app.py" "$TARGET_DIR/manage_users.py"
python3 -m json.tool "$TARGET_DIR/channel_categories.json" >/dev/null
(
  cd "$TARGET_DIR"
  python3 -m unittest discover -s tests -p 'test_*.py'
)

systemctl restart "$SERVICE_NAME"
sleep 4
systemctl is-active --quiet "$SERVICE_NAME" || {
  systemctl status "$SERVICE_NAME" --no-pager -l || true
  journalctl -u "$SERVICE_NAME" -n 100 --no-pager || true
  fail "Dashboard service failed to restart."
}

curl -fsS --max-time 10 "http://127.0.0.1:${APP_PORT}/health" >/dev/null \
  || fail "Dashboard health check failed."

echo "Upgrade completed."
echo "Backup: $BACKUP_DIR"
echo "Flussonic configuration was not edited or restarted."

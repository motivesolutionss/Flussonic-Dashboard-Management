#!/usr/bin/env bash
set -Eeuo pipefail

APP_DIR="${APP_DIR:-/opt/flussonic-live-dashboard}"
ENV_FILE="${ENV_FILE:-${APP_DIR}/.env}"
FLUSSONIC_CONFIG="${FLUSSONIC_CONFIG:-/etc/flussonic/flussonic.conf}"
SERVICE_NAME="${SERVICE_NAME:-flussonic-dashboard}"
PUBLIC_IP="${PUBLIC_IP:-185.229.191.27}"
DASHBOARD_PORT="${DASHBOARD_PORT:-8090}"
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MAPPING_SOURCE="${SOURCE_DIR}/channel_categories.json"
EXPECTED_SOURCE="${SOURCE_DIR}/expected_dashboard_stats.json"
MAPPING_TARGET="${APP_DIR}/channel_categories.json"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="${APP_DIR}/backups/category-install-${STAMP}"

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

[[ $EUID -eq 0 ]] || fail "Run this installer as root."
[[ -d "$APP_DIR" ]] || fail "Dashboard installation not found: $APP_DIR"
[[ -f "$APP_DIR/app.py" ]] || fail "Dashboard app.py not found in $APP_DIR"
[[ -f "$ENV_FILE" ]] || fail "Dashboard environment file not found: $ENV_FILE"
[[ -r "$FLUSSONIC_CONFIG" ]] || fail "Flussonic config is not readable: $FLUSSONIC_CONFIG"
[[ -f "$MAPPING_SOURCE" ]] || fail "Bundled channel_categories.json is missing."
[[ -f "$EXPECTED_SOURCE" ]] || fail "Bundled expected_dashboard_stats.json is missing."

echo "[1/7] Validating mapping against the live Flussonic configuration..."
python3 - "$FLUSSONIC_CONFIG" "$MAPPING_SOURCE" "$EXPECTED_SOURCE" <<'PY'
from pathlib import Path
import json
import re
import sys
from collections import defaultdict

config_path = Path(sys.argv[1])
mapping_path = Path(sys.argv[2])
expected_path = Path(sys.argv[3])

text = config_path.read_text(encoding="utf-8", errors="replace")
mapping = json.loads(mapping_path.read_text(encoding="utf-8"))
expected = json.loads(expected_path.read_text(encoding="utf-8"))

pattern = re.compile(r"(?m)^(auth_backend|template|stream|ondemand)\s+([^\s{]+)\s*\{")
blocks = []
position = 0
while True:
    match = pattern.search(text, position)
    if not match:
        break
    brace = text.find("{", match.start(), match.end() + 1)
    depth = 0
    quoted = False
    escaped = False
    index = brace
    while index < len(text):
        char = text[index]
        if quoted:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                quoted = False
        else:
            if char == '"':
                quoted = True
            elif char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    blocks.append((match.group(1), match.group(2), text[brace + 1:index]))
                    position = index + 1
                    break
        index += 1
    else:
        raise SystemExit(f"Unclosed Flussonic block: {match.group(1)} {match.group(2)}")

stream_names = {name for kind, name, _ in blocks if kind in {"stream", "ondemand"}}
backend_bodies = {name: body for kind, name, body in blocks if kind == "auth_backend"}
backend_tokens = {
    name: set(re.findall(r"(?m)^\s*allow\s+token\s+(\S+)\s*;", body))
    for name, body in backend_bodies.items()
}

mapped = defaultdict(list)
for category in mapping.get("categories", []):
    for stream_name in category.get("include", []):
        mapped[stream_name].append(category["name"])

mapped_names = set(mapped)
duplicates = {name: cats for name, cats in mapped.items() if len(cats) != 1}
missing = sorted(stream_names - mapped_names)
extra = sorted(mapped_names - stream_names)

if duplicates or missing or extra:
    print(f"Live streams: {len(stream_names)}")
    print(f"Mapped streams: {len(mapped_names)}")
    if missing:
        print("Missing mapping:", ", ".join(missing[:25]))
    if extra:
        print("Mapping entries absent from Flussonic:", ", ".join(extra[:25]))
    if duplicates:
        print("Duplicate category assignments:", list(duplicates.items())[:10])
    raise SystemExit(
        "The live Flussonic channel inventory does not exactly match this "
        "584-channel mapping. No files were changed."
    )

expected_total = int(expected["flussonic_total_channels"])
if len(stream_names) != expected_total:
    raise SystemExit(
        f"Expected {expected_total} Flussonic channels but found {len(stream_names)}. "
        "No files were changed."
    )

token = expected["token"]
actual_token_backends = sorted(
    name for name, tokens in backend_tokens.items() if token in tokens
)
expected_token_backends = sorted(expected["token_auth_backends"])
if actual_token_backends != expected_token_backends:
    raise SystemExit(
        "Token backend permissions differ from the uploaded reference config.\n"
        f"Expected: {expected_token_backends}\n"
        f"Found:    {actual_token_backends}\n"
        "No files were changed."
    )

print(f"Validated {len(stream_names)} Flussonic channels.")
print(f"Validated {len(mapping['categories'])} dashboard category definitions.")
print(f"Token {token[:5]}...{token[-4:]} is present in {len(actual_token_backends)} auth backends.")
PY

echo "[2/7] Backing up the current dashboard configuration..."
mkdir -p "$BACKUP_DIR"
cp -a "$ENV_FILE" "$BACKUP_DIR/.env"
if [[ -f "$MAPPING_TARGET" ]]; then
  cp -a "$MAPPING_TARGET" "$BACKUP_DIR/channel_categories.json"
fi
if [[ -f "${APP_DIR}/data/dashboard.sqlite3" ]]; then
  cp -a "${APP_DIR}/data/dashboard.sqlite3" "$BACKUP_DIR/dashboard.sqlite3"
fi

echo "[3/7] Installing the exact 584-channel category mapping..."
install -o root -g root -m 0644 "$MAPPING_SOURCE" "$MAPPING_TARGET"

echo "[4/7] Updating dashboard settings without changing the API password..."
python3 - "$ENV_FILE" "$APP_DIR" "$FLUSSONIC_CONFIG" "$PUBLIC_IP" "$DASHBOARD_PORT" <<'PY'
from pathlib import Path
import sys

env_path = Path(sys.argv[1])
app_dir = Path(sys.argv[2])
flussonic_config = sys.argv[3]
public_ip = sys.argv[4]
dashboard_port = sys.argv[5]

updates = {
    "HOST": "0.0.0.0",
    "PORT": dashboard_port,
    "FLUSSONIC_URL": "http://127.0.0.1:8080",
    "FLUSSONIC_API_PREFIX": "/streamer/api/v3",
    "FLUSSONIC_USER": "dashboard_view",
    "PUBLIC_STREAM_BASE_URL": f"http://{public_ip}:8080",
    "FLUSSONIC_CONFIG_FILE": flussonic_config,
    "CHANNEL_CATEGORIES_FILE": str(app_dir / "channel_categories.json"),
    "ALLOWED_CHANNEL_SOURCE": "auth_backends",
    "LEGACY_ALLOWED_CHANNEL_FALLBACK": "false",
    "MAX_API_RECORDS": "10000",
}

lines = env_path.read_text(encoding="utf-8").splitlines()
existing = {}
for line in lines:
    if "=" in line and not line.lstrip().startswith("#"):
        key, value = line.split("=", 1)
        existing[key.strip()] = value

if not existing.get("FLUSSONIC_PASSWORD"):
    raise SystemExit(
        "FLUSSONIC_PASSWORD is missing from the existing .env. "
        "No password was inserted by this installer."
    )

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
chmod 600 "$ENV_FILE"

echo "[5/7] Checking dashboard syntax and JSON..."
python3 -m py_compile "${APP_DIR}/app.py"
python3 -m json.tool "$MAPPING_TARGET" >/dev/null

echo "[6/7] Restarting only the dashboard service..."
systemctl restart "$SERVICE_NAME"
sleep 4
systemctl is-active --quiet "$SERVICE_NAME" || {
  systemctl status "$SERVICE_NAME" --no-pager -l || true
  journalctl -u "$SERVICE_NAME" -n 80 --no-pager || true
  fail "Dashboard service did not start."
}

echo "[7/7] Running health and live API checks..."
curl -fsS --max-time 10 "http://127.0.0.1:${DASHBOARD_PORT}/health" >/dev/null \
  || fail "Dashboard health check failed."

python3 - "$ENV_FILE" <<'PY'
from pathlib import Path
import base64
import json
import urllib.request
import sys

values = {}
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    if "=" in line and not line.lstrip().startswith("#"):
        key, value = line.split("=", 1)
        values[key.strip()] = value

url = (
    values.get("FLUSSONIC_URL", "http://127.0.0.1:8080").rstrip("/")
    + "/"
    + values.get("FLUSSONIC_API_PREFIX", "/streamer/api/v3").strip("/")
    + "/streams?limit=10000&select=name"
)
credentials = (
    values.get("FLUSSONIC_USER", "")
    + ":"
    + values.get("FLUSSONIC_PASSWORD", "")
).encode()
request = urllib.request.Request(url)
request.add_header(
    "Authorization",
    "Basic " + base64.b64encode(credentials).decode("ascii"),
)
with urllib.request.urlopen(request, timeout=15) as response:
    payload = json.load(response)
streams = payload.get("streams", payload if isinstance(payload, list) else [])
if len(streams) != 584:
    raise SystemExit(f"Flussonic API returned {len(streams)} streams, expected 584.")
print("Flussonic API returned 584 streams.")
PY

cat <<EOF

Installation completed safely.

Flussonic playback configuration:
  UNCHANGED

Preserved binding rule:
  on_play http://127.0.0.1:8091/auth session_keys=ip,name,proto,token;

Dashboard:
  http://${PUBLIC_IP}:${DASHBOARD_PORT}

Expected for token aGeuN...sH21:
  Channel Categories: 12
  Allowed Channels:   570
  Flussonic Channels: 584

Dynamic values:
  Active Connections and Active Channels come from the live Flussonic API.
  Newly Added may initially show all 584 channels on a fresh monitoring database.

Backup:
  ${BACKUP_DIR}
EOF

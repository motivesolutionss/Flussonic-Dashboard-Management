#!/usr/bin/env bash
set -Eeuo pipefail
INSTALL_DIR="${INSTALL_DIR:-/opt/flussonic-live-dashboard}"
SERVICE_NAME="${SERVICE_NAME:-flussonic-dashboard}"
[[ ${EUID} -eq 0 ]] || { echo "Run with sudo/root." >&2; exit 1; }
BACKUP="${INSTALL_DIR}.uninstall-backup.$(date +%Y%m%d-%H%M%S)"
if [[ -d "$INSTALL_DIR" ]]; then
  cp -a "$INSTALL_DIR" "$BACKUP"
  echo "Backup created: $BACKUP"
fi
systemctl disable --now "$SERVICE_NAME" 2>/dev/null || true
rm -f "/etc/systemd/system/${SERVICE_NAME}.service"
systemctl daemon-reload
rm -rf "$INSTALL_DIR"
echo "Dashboard removed."

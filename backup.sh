#!/usr/bin/env bash
set -Eeuo pipefail
INSTALL_DIR="${INSTALL_DIR:-/opt/flussonic-live-dashboard}"
OUTPUT_DIR="${OUTPUT_DIR:-/root}"
[[ ${EUID} -eq 0 ]] || { echo "Run with sudo/root." >&2; exit 1; }
[[ -d "$INSTALL_DIR" ]] || { echo "Missing $INSTALL_DIR" >&2; exit 1; }
mkdir -p "$OUTPUT_DIR"
OUT="$OUTPUT_DIR/flussonic-live-dashboard-backup-$(date +%Y%m%d-%H%M%S).tar.gz"
tar -C "$(dirname "$INSTALL_DIR")" -czf "$OUT" "$(basename "$INSTALL_DIR")"
sha256sum "$OUT" > "$OUT.sha256"
echo "Backup created: $OUT"
echo "Checksum:      $OUT.sha256"

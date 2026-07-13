#!/usr/bin/env bash
set -Eeuo pipefail
SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export NON_INTERACTIVE=1
exec "$SOURCE_DIR/install.sh"

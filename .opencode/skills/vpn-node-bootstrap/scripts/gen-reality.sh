#!/usr/bin/env bash
# Generate REALITY keypair + UUID + short_id for a new inbound.
# Requires: sing-box on PATH or /usr/local/bin/sing-box
set -euo pipefail
SB="${SING_BOX_BIN:-$(command -v sing-box || true)}"
SB="${SB:-/usr/local/bin/sing-box}"
if [[ ! -x "$SB" ]]; then
  echo "sing-box not found" >&2
  exit 1
fi
echo "=== reality-keypair ==="
"$SB" generate reality-keypair
echo "=== uuid ==="
"$SB" generate uuid
echo "=== short_id (8 hex) ==="
"$SB" generate rand 8 --hex

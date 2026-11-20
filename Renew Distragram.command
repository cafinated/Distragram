#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
inventory=$(mktemp)
trap 'rm -f "$inventory"' EXIT
echo "Checking for a connected iPhone…"
xcrun devicectl list devices --json-output "$inventory" >/dev/null
device=$(/usr/bin/python3 - "$inventory" <<'PY'
import json, sys
with open(sys.argv[1]) as f:
    devices = json.load(f)["result"]["devices"]
phones = [d for d in devices if d["hardwareProperties"].get("reality") == "physical"
          and d["hardwareProperties"].get("deviceType") == "iPhone"
          and d["connectionProperties"].get("tunnelState") == "connected"]
if len(phones) != 1:
    sys.exit("Connect and unlock exactly one paired iPhone, then double-click again.")
print(phones[0]["identifier"])
PY
)
Scripts/install.sh "$device"
echo "Distragram was signed, installed and launched. You can close this window."

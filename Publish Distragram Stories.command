#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

python="$(command -v python3.12 || command -v python3)"
if ! "$python" -c 'import sys; sys.exit(sys.version_info < (3, 11))'; then
  echo "Install Python 3.11 or newer to run the Story companion."
  exit 1
fi
if ! command -v ffmpeg >/dev/null; then
  echo "Install FFmpeg to publish video Stories."
  exit 1
fi
suggested="$(ipconfig getifaddr en0 || true)"
read -r -p "Mac Wi-Fi IPv4 address [${suggested:-enter the address from Wi-Fi settings}]: " address
address="${address:-$suggested}"
if [[ -z "$address" ]]; then
  echo "A Mac Wi-Fi IPv4 address is required."
  exit 1
fi

environment="$PWD/.build/story-companion"
"$python" -m venv "$environment"
"$environment/bin/pip" --disable-pip-version-check install -r Scripts/story-requirements.txt
exec "$environment/bin/python" Scripts/story_companion.py "$address"

#!/usr/bin/env bash
# Opens the Perpetua simulator: starts the local server if it isn't running, then the browser.
#   run.sh [extra serve.py args]     e.g. run.sh --port 8700
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
port=8642
for ((i = 1; i <= $#; i++)); do [[ "${!i}" == "--port" ]] && { j=$((i + 1)); port="${!j}"; }; done
if ! curl -fs -o /dev/null "http://127.0.0.1:$port/addon/Perpetua.toc"; then
  nohup python3 "$here/serve.py" "$@" >/tmp/perpetua-sim.log 2>&1 &
  for _ in $(seq 50); do curl -fs -o /dev/null "http://127.0.0.1:$port/addon/Perpetua.toc" && break; sleep 0.1; done
fi
xdg-open "http://127.0.0.1:$port/" >/dev/null 2>&1 &
echo "Perpetua sim: http://127.0.0.1:$port/"

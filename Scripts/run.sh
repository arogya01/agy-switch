#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

APP="$PWD/dist/AGY Switch.app"
pkill -f "$APP/Contents/MacOS/AGYSwitch" >/dev/null 2>&1 || true
sleep 0.3

./Scripts/package_app.sh
open "$APP"
echo "Launched $APP"

#!/usr/bin/env bash
# Run specs and render their client:shot() calls to tests/.out/shots/*.png. tools/shot.sh [--self] [filter]
exec python3 "$(dirname "$0")/bundle.py" --shots "$@"

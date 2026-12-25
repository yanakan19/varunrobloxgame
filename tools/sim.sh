#!/usr/bin/env bash
# Run sim specs. tools/sim.sh [--self] [--root DIR] [filter]
exec python3 "$(dirname "$0")/bundle.py" "$@"

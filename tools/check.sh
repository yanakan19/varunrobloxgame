#!/usr/bin/env bash
# Everything that can be checked without Roblox Studio.
#   tools/check.sh          all checks
#   tools/check.sh --quick  format and types only
set -uo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/.tools:$PATH"
DEFS="${ROBLOX_DEFS:-$PWD/.tools/globalTypes.d.luau}"
fail=0
step() { local name=$1; shift; if out=$("$@" 2>&1); then echo "ok    $name"; else echo "FAIL  $name"; echo "$out" | tail -60; fail=1; fi; }

step "format" stylua --check src tests/unit $([ -d tests/sim ] && echo tests/sim) --glob '**/*.luau' --glob '!src/server/Packages/**'
rojo sourcemap default.project.json -o sourcemap.json >/dev/null 2>&1
step "types" luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json \
	--definitions:@roblox="$DEFS" --ignore='src/server/Packages/**' src
if [ "${1:-}" != "--quick" ]; then
	step "build" rojo build default.project.json -o Minigames.rbxl
	pids=(); specs=(tests/unit/*.spec.luau); tmp=$(mktemp -d)
	for s in "${specs[@]}"; do luau "$s" >"$tmp/$(basename "$s")" 2>&1 & pids+=($!); done
	for i in "${!specs[@]}"; do
		if wait "${pids[$i]}"; then echo "ok    ${specs[$i]}"; else echo "FAIL  ${specs[$i]}"; cat "$tmp/$(basename "${specs[$i]}")"; fail=1; fi
	done
	rm -rf "$tmp"
	if [ -x tools/sim.sh ]; then step "simulation" tools/sim.sh; fi
fi
exit $fail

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
step "release notes" tools/release.py --check
step "types" luau-lsp analyze --platform=roblox --sourcemap=sourcemap.json \
	--definitions:@roblox="$DEFS" --ignore='src/server/Packages/**' src
if [ "${1:-}" != "--quick" ]; then
	step "build" rojo build default.project.json -o Minigames.rbxl
	# Every spec is independent, so run them side by side, a few at a time.
	tmp=$(mktemp -d); export tmp
	run() {
		name=$(basename "$1")
		if [[ $1 == online* ]]; then cmd=(tools/sim.sh "$1"); elif [[ $1 == tests/sim/* ]]; then cmd=(tools/sim.sh "/$name"); else cmd=(luau "$1"); fi
		if "${cmd[@]}" >"$tmp/$name" 2>&1; then echo "ok    $1"; else echo "FAIL  $1"; tail -60 "$tmp/$name"; exit 1; fi
	}
	export -f run
	# The online spec plays every game, so its groups run on their own.
	groups=$(grep -cE '^		\{ "' tests/sim/Online.spec.luau)
	{
		seq -f 'online group %g' "$groups"
		ls tests/sim/*.spec.luau tests/unit/*.spec.luau | grep -v Online
	} | xargs -P "$(nproc)" -I{} bash -c 'run "$1"' _ {} || fail=1
	step "simulator self-test" tools/sim.sh --self
	rm -rf "$tmp"
fi
exit $fail

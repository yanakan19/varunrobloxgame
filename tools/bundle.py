#!/usr/bin/env python3
"""Bundle game sources + specs into one Luau file and run it on the harness.

usage: bundle.py [--self] [--shots] [--root DIR] [--keep] [filter]
  --self   run tests/harness/selftest against the fixture root
  --root   directory holding shared/ server/ client/ (default: src)
  --shots  render client:shot() output to tests/.out/shots/*.png
"""
import argparse, os, pathlib, subprocess, sys

REPO = pathlib.Path(__file__).resolve().parent.parent
TESTS = REPO / "tests"
OUT = TESTS / ".out"
PROFILESTORE = REPO / "src/server/Packages/ProfileStore.luau"


def lit(text):
    level = 1
    while f"]{'=' * level}]" in text + "]":
        level += 1
    eq = "=" * level
    # Luau drops the first newline of a long string, so line numbers are preserved
    return f"[{eq}[\n{text}]{eq}]"


def q(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--self", dest="selftest", action="store_true")
    ap.add_argument("--shots", action="store_true")
    ap.add_argument("--root")
    ap.add_argument("--keep", action="store_true")
    ap.add_argument("filter", nargs="?", default="")
    a = ap.parse_args()

    spec_dir = TESTS / "harness" / "selftest" if a.selftest else TESTS / "sim"
    root = pathlib.Path(a.root).resolve() if a.root else (spec_dir / "fixtures" if a.selftest else REPO / "src")
    specs = sorted(spec_dir.glob("**/*.spec.luau")) if spec_dir.exists() else []
    specs = [s for s in specs if "fixtures" not in s.relative_to(spec_dir).parts]
    if not specs:
        print(f"no specs in {spec_dir}")
        return 1

    def shown(p):
        try:
            return p.relative_to(REPO).as_posix()
        except ValueError:
            return p.as_posix()

    lines = ["--!nocheck", "local sources = {}"]
    if root.exists():
        for top in ("shared", "server", "client"):
            for f in sorted((root / top).rglob("*")):
                if f.is_file() and f.suffix in (".luau", ".lua", ".json", ".txt"):
                    rel = f.relative_to(root).as_posix()
                    lines.append(
                        f"sources[{q(rel)}] = {{ path = {q(shown(f))}, source = {lit(f.read_text(encoding='utf-8'))} }}"
                    )
    lines.append("local specs = {}")
    for s in specs:
        lines.append(f"table.insert(specs, {{ path = {q(shown(s))}, source = {lit(s.read_text(encoding='utf-8'))} }})")
    lines.append("local extras = {}")
    if a.selftest and PROFILESTORE.exists():
        lines.append(f"extras.ProfileStore = {lit(PROFILESTORE.read_text(encoding='utf-8'))}")
    lines.append(
        f'require("../harness/runtime/runner")({{ sources = sources, specs = specs, extras = extras, filter = {q(a.filter)}, shots = {str(a.shots).lower()} }})'
    )

    OUT.mkdir(parents=True, exist_ok=True)
    bundle = OUT / f"bundle_{os.getpid()}.luau"
    bundle.write_text("\n".join(lines) + "\n", encoding="utf-8")

    shots = []
    result = None
    try:
        proc = subprocess.Popen(
            ["luau", "-O1", "--codegen", str(bundle)], cwd=REPO, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace",
        )
        for line in proc.stdout:
            if line.startswith("@@SHOT@@"):
                _, _, name, payload = line.rstrip("\n").split("@@", 3)
                shots.append((name, payload))
            elif line.startswith("@@RESULT@@"):
                result = [int(x) for x in line.strip().split("@@")[2:]]
            else:
                sys.stdout.write(line)
                sys.stdout.flush()
        code = proc.wait()
    finally:
        if not a.keep:
            bundle.unlink(missing_ok=True)

    if a.shots and shots:
        shot_dir = OUT / "shots"
        shot_dir.mkdir(parents=True, exist_ok=True)
        files = []
        for name, payload in shots:
            p = shot_dir / f"{name}.json"
            p.write_text(payload, encoding="utf-8")
            files.append(str(p))
        r = subprocess.run(["node", str(TESTS / "harness" / "render.js"), *files])
        if r.returncode:
            return r.returncode
    elif a.shots:
        print("no screenshots were taken (call client:shot(name) in a test)")

    if result is None:
        print(f"harness did not finish (luau exit {code})")
        return 2
    passed, failed = result
    if passed + failed == 0:
        print(f"no tests matched '{a.filter}'")
        return 1
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

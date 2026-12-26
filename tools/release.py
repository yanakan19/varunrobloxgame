#!/usr/bin/env python3
"""One version, everywhere: CHANGELOG.md, the Roblox description and the update.

  tools/release.py                 write CHANGELOG.md and print the description
  tools/release.py --check         fail if CHANGELOG.md is out of date or the text is too long
  tools/release.py --publish UNIVERSE_ID PLACE_ID
                                   build, publish to Roblox and update the description.
                                   This changes the live game: ask the owner first.

The API key is never read here. The cloud session's proxy adds it, or set ROBLOX_API_KEY.
"""
import json, os, pathlib, subprocess, sys, tempfile, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
API = "https://apis.roblox.com"
LIMIT = 1000  # characters Roblox allows in a description

versions = json.loads((ROOT / "src/shared/Versions.json").read_text(encoding="utf-8"))
latest = versions[0]


def changelog():
    parts = ["# Version history\n\nWritten by `tools/release.py` from `src/shared/Versions.json`.\n"]
    for v in versions:
        parts.append(f"\n## {v['version']}: {v['title']}\n\n{v['date']}\n\n" + "".join(f"- {n}\n" for n in v["notes"]))
    return "".join(parts)


def description():
    text = (ROOT / "docs/store-description.txt").read_text(encoding="utf-8").strip()
    notes = "\n".join("- " + n for n in latest["notes"])
    return text.replace("{version}", latest["version"]).replace("{title}", latest["title"]).replace("{notes}", notes)


def length(text):  # count the way a browser does, where most emoji are two
    return len(text.encode("utf-16-le")) // 2


def call(method, path, *args):
    out = subprocess.run(
        ["curl", "-sS", "--fail-with-body", "-m", "60", "-X", method, API + path,
         "-H", "x-api-key: " + os.environ.get("ROBLOX_API_KEY", "set-by-proxy"), *args],
        capture_output=True, text=True)
    if out.returncode:
        sys.exit(f"Roblox refused {method} {path}: {out.stdout or out.stderr}")
    return json.loads(out.stdout or "{}")


def publish(universe, place):
    with tempfile.TemporaryDirectory() as tmp:
        file = pathlib.Path(tmp) / "QuickPlayGames.rbxl"
        subprocess.run(["rojo", "build", str(ROOT / "default.project.json"), "-o", str(file)], check=True)
        request = json.dumps({"assetId": int(place), "assetType": "Place", "published": True})
        started = call("PATCH", f"/assets/v1/assets/{int(place)}", "--form-string", "request=" + request,
                       "-F", f"fileContent=@{file};type=application/octet-stream")
    for _ in range(20):
        state = call("GET", "/assets/v1/" + started["path"])
        if state.get("done"):
            break
        time.sleep(2)
    else:
        sys.exit("Roblox is still working on it. Check the Creator Dashboard before trying again.")
    if "error" in state or not state.get("response", {}).get("isPublished"):
        sys.exit(f"Not published: {state}")
    print("Published as Roblox version", state["response"].get("revisionId"))
    call("PATCH", f"/cloud/v2/universes/{int(universe)}/places/{int(place)}?updateMask=description",
         "-H", "content-type: application/json", "-d", json.dumps({"description": description()}))
    print("Description now says version", latest["version"])


text = description()
if length(text) > LIMIT:
    sys.exit(f"The description is {length(text)} characters. Roblox allows {LIMIT}.")
numbers = [tuple(map(int, v["version"].split("."))) for v in versions]
if numbers != sorted(set(numbers), reverse=True):
    sys.exit("Versions.json must list the newest version first, each once.")
log = ROOT / "CHANGELOG.md"
if "--check" in sys.argv:
    if not log.exists() or log.read_text(encoding="utf-8") != changelog():
        sys.exit("CHANGELOG.md is out of date. Run tools/release.py")
else:
    log.write_text(changelog(), encoding="utf-8")
    if "--publish" in sys.argv:
        at = sys.argv.index("--publish")
        publish(sys.argv[at + 1], sys.argv[at + 2])
    else:
        print(text)
        print(f"\n[{length(text)} of {LIMIT} characters]", file=sys.stderr)

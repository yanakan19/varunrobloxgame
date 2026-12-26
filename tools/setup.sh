#!/usr/bin/env bash
# Downloads the command-line tools into .tools/ (Linux x86_64).
set -euo pipefail
cd "$(dirname "$0")/.." && mkdir -p .tools && cd .tools
gh=https://github.com
zip() { curl -fsSL "$2" -o "$1.zip" && unzip -qo "$1.zip" && rm "$1.zip"; }
zip luau $gh/luau-lang/luau/releases/latest/download/luau-ubuntu.zip
zip rojo $gh/rojo-rbx/rojo/releases/download/v7.5.1/rojo-7.5.1-linux-x86_64.zip
zip lsp $gh/JohnnyMorganz/luau-lsp/releases/latest/download/luau-lsp-linux-x86_64.zip
zip stylua $gh/JohnnyMorganz/StyLua/releases/latest/download/stylua-linux-x86_64.zip
curl -fsSL https://luau-lsp.pages.dev/type-definitions/globalTypes.None.d.luau -o globalTypes.d.luau
chmod +x luau* rojo stylua
echo "Tools ready in .tools/"

#!/bin/bash
# 雲端工作階段啟動時安裝 Godot。本機不執行。成功時不輸出，避免佔用 context。
[ "$CLAUDE_CODE_REMOTE" = "true" ] || exit 0
V=4.8-stable
if ! command -v godot >/dev/null; then
  T=$(mktemp -d)
  curl -fsSL -o "$T/g.zip" "https://github.com/godotengine/godot/releases/download/$V/Godot_v${V}_linux.x86_64.zip" \
    && unzip -qo "$T/g.zip" -d "$T" \
    && install -m 755 "$T/Godot_v${V}_linux.x86_64" /usr/local/bin/godot \
    || { echo "Godot 安裝失敗，請檢查網路權限"; exit 0; }
  rm -rf "$T"
fi
cd "$(dirname "$0")/../.." && godot --headless --no-header --import >/dev/null 2>&1
exit 0

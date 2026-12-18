#!/bin/zsh
# Rebuild the place with Rojo and reopen it in Roblox Studio.
# Usage: tools/reload_studio.sh   (Studio's unsaved edits are discarded: the source of truth is src/)
set -e
cd "$(dirname "$0")/.."
find . -name '._*' -delete 2>/dev/null || true   # macOS AppleDouble files on the exFAT SSD break Rojo
rojo build default.project.json -o build/pongal.rbxl
find build -name '._*' -delete 2>/dev/null || true
pkill -9 -f "RobloxStudio.app/Contents/MacOS/RobloxStudio -task" 2>/dev/null || true
sleep 3
nohup /Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio -task EditFile -localPlaceFile "$PWD/build/pongal.rbxl" >/dev/null 2>&1 &
echo "Studio relaunching with build/pongal.rbxl"

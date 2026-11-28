#!/bin/bash
# Updater test on a real Mac: install an "old" 0.0.1 build, start it with --update and expect it to
# download main from GitHub, rebuild, quit itself and relaunch as the single new version.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; T="${RUNNER_TEMP:-/tmp}/upd"; APP="$T/IS Mod Menu.app"
rm -rf "$T"; mkdir -p "$T/src"; cp -R "$ROOT/." "$T/src/"; echo "0.0.1" > "$T/src/VERSION"
bash "$T/src/install.sh" --update --no-launch --dest "$APP" | tail -2
# GitHub API (not the raw-file CDN, which can serve a stale VERSION for minutes after a push)
WANT="$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/6nmsb4mvzs-ui/is/contents/VERSION?ref=main" | head -1 | tr -d '[:space:]')"
ver() { /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist" 2>/dev/null; }
echo "installed $(ver), GitHub main has $WANT"
pkill -x ISMod 2>/dev/null; sleep 1
open "$APP" --args --update
OK=0
for _ in $(seq 1 180); do
  V="$(ver)"; if [ -n "$V" ] && [ "$V" != "0.0.1" ] && pgrep -x ISMod >/dev/null; then [ "$V" = "$WANT" ] && OK=1; break; fi
  sleep 2
done
sleep 3
N=$(pgrep -x ISMod | wc -l | tr -d ' ')
echo "──── update log"; grep -E "^(▸|✔|✖)" "$HOME/Library/Logs/ISMod-update.log" 2>/dev/null
P=0; F=0
chk() { if [ "$2" = 1 ]; then echo "✅ $1"; P=$((P + 1)); else echo "❌ $1"; F=$((F + 1)); fi; }
chk "Old app found update, rebuilt and replaced itself ($(ver))" "$OK"
chk "Exactly one copy running after update ($N)" "$([ "$N" = 1 ] && echo 1 || echo 0)"
chk "New copy is the relaunched app at the same path" "$(pgrep -fl ISMod | grep -q "$APP/Contents/MacOS/ISMod" && echo 1 || echo 0)"
pkill -x ISMod 2>/dev/null
echo "$P passed, $F failed"; [ "$F" -eq 0 ]

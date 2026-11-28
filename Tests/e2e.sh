#!/bin/bash
# End-to-end test on a real Mac: a stand-in "Idle Slayer" window + the installed app.
# Usage: bash Tests/e2e.sh "/path/to/IS Mod Menu.app"     (CI runs this on GitHub's macOS machines)
set -uo pipefail
APP="$1"; HERE="$(cd "$(dirname "$0")" && pwd)"; T="${RUNNER_TEMP:-/tmp}/e2e"; LOG="$HOME/Library/Logs/ISMod.log"
mkdir -p "$T"; rm -f "$LOG" "$T"/*.log "$T"/*.png
swiftc -O "$HERE/FakeGame.swift" -o "$T/Idle Slayer" && swiftc -O "$HERE/probe.swift" -o "$T/probe" || exit 1
# Key presses come from a background app bundle so macOS attributes them to it (not to the CI shell)
mkdir -p "$T/Probe.app/Contents/MacOS"; cp "$T/probe" "$T/Probe.app/Contents/MacOS/probe"
printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>com.ismod.probe</string><key>CFBundleExecutable</key><string>probe</string><key>LSBackgroundOnly</key><true/></dict></plist>' > "$T/Probe.app/Contents/Info.plist"
codesign --force -s - "$T/Probe.app" 2>/dev/null
press() { open -W -g "$T/Probe.app" --args key "$1"; }

if [ -n "${CI:-}" ]; then   # CI machines only: pre-grant the two permissions a user grants by hand
  for db in "/Library/Application Support/com.apple.TCC/TCC.db" "$HOME/Library/Application Support/com.apple.TCC/TCC.db"; do
    for s in kTCCServiceAccessibility kTCCServiceScreenCapture kTCCServicePostEvent; do
      for c in "com.ismod.menu:0" "com.ismod.probe:0"; do
        sudo sqlite3 "$db" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, flags) VALUES ('$s','${c%:*}',${c##*:},2,4,1,0);" 2>/dev/null || echo "(TCC insert skipped: $s in $db)"
      done
    done
  done
  defaults write com.ismod.menu on -array farmCoins ads questNormal events lounge
  defaults write com.ismod.menu debugDir "$T"
  # macOS 15+: pre-approve the periodic "bypass the private window picker" prompt (what users click Allow on)
  AP="$HOME/Library/Group Containers/group.com.apple.replayd/ScreenCaptureApprovals.plist"
  for k in "$APP/Contents/MacOS/ISMod" com.ismod.menu; do defaults write "$AP" "$k" -date "3024-01-01 00:00:00 +0000" 2>/dev/null || echo "(approval preset skipped)"; done
fi

PASS=0; FAIL=0
has() { grep -q "$2" "$1" 2>/dev/null; }
menus() { "$T/probe" menu; }
menu_on() { [ "$(menus)" -ge 1 ]; }
menu_off() { [ "$(menus)" -eq 0 ]; }
game_front() { lsappinfo info -only name "$(lsappinfo front)" 2>/dev/null | grep -q "Idle Slayer"; }
waitfor() { local s=$1 i; shift; for ((i = 0; i < s * 2; i++)); do "$@" && return 0; sleep 0.5; done; return 1; }
check() { local n=$1; shift; if "$@"; then echo "✅ $n"; PASS=$((PASS + 1)); else echo "❌ $n"; FAIL=$((FAIL + 1)); fi; }
click_ok() {   # the click that collected the silver box must land on A(644,49) = (643,18)
  local l; l=$(grep -B1 SILVERBOX "$T/game.log" | grep CLICK | tail -1); set -- $l
  [ $# -eq 3 ] && [ $(( ($2 - 643) * ($2 - 643) )) -le 16 ] && [ $(( ($3 - 18) * ($3 - 18) )) -le 16 ]
}

"$T/Idle Slayer" "$T/game.log" & GAME=$!
waitfor 15 has "$T/game.log" READY; head -1 "$T/game.log"
open -n -W "$APP" --args --diagnose "$T/diag"
REP="$(ls -d "$T"/diag/*/ 2>/dev/null | head -1)report.txt"
check "Diagnostic snapshot: pixel triggers checked" has "$REP" "✓ silverBox"
check "Diagnostic snapshot: on-screen text read" has "$REP" "collect x2"
cp "$REP" "$T/diag-report.txt" 2>/dev/null; cp "$(dirname "$REP")/frame.png" "$T/diag-frame.png" 2>/dev/null
open -n -g -W "$APP" --args --tour "$T/tour"
TD="$(ls -d "$T"/tour/*/ 2>/dev/null | head -1)"
tour_ok() { [ "$(ls "$TD"*.png 2>/dev/null | wc -l)" -ge 15 ] && has "${TD}tour.txt" "shop-quests"; }
check "Calibration tour snapshots every screen" tour_ok
cp "${TD}tour.txt" "$T/tour.txt" 2>/dev/null; cp "$TD"*shop-quests.png "$T/tour-shop-quests.png" 2>/dev/null
open "$APP"
check "App launches and shows the menu" waitfor 25 menu_on
sleep 3; screencapture -x "$T/1-launch.png" 2>/dev/null
waitfor 20 game_front || echo "(front app: $(lsappinfo info -only name "$(lsappinfo front)"))"
waitfor 15 has "$LOG" "M key ready"
press 0; sleep 1; echo "   (probe key A reached game: $(grep -c "KEY 0" "$T/game.log"))"
press 46
check "M hides the menu" waitfor 10 menu_off
echo "   (game got M: $(grep -c "KEY 46" "$T/game.log"))"
check "Engine finds the game window" waitfor 30 has "$LOG" "Game window found"
check "Runner dashes (→ reaches the game)" waitfor 40 has "$T/game.log" "KEY 124"
check "Runner jumps for airborne coins (↑)" waitfor 20 has "$T/game.log" "KEY 126"
check "Silver box detected and clicked" waitfor 45 has "$T/game.log" SILVERBOX
check "Click lands on the exact game pixel (±4px)" click_ok
check "Popup button read by OCR and clicked" waitfor 45 has "$T/game.log" ADCLICK
check "Quest list read by OCR → picks the coins quest" waitfor 120 has "$LOG" "Quest target: collect 5m coins"
check "Event Reactor reads the HORDE banner" waitfor 30 has "$LOG" "Event: horde"
check "Lounge Auto-Spin spins until chips run out" waitfor 90 has "$T/game.log" "CHIPS 0"
sleep 12   # several more engine cycles on a now-static screen
waitfor 10 game_front
check "No stale frames: silver box handled exactly once" eval '[ "$(grep -c "Silver box collected" "$LOG")" -eq 1 ]'
check "No stale frames: popup handled exactly once" eval '[ "$(grep -c "Ads:" "$LOG")" -eq 1 ]'
screencapture -x "$T/2-running.png" 2>/dev/null
press 46
check "M shows the menu again" waitfor 10 menu_on
sleep 1; screencapture -x "$T/3-menu.png" 2>/dev/null

echo "──── ISMod.log"; cat "$LOG"
echo "──── game.log (event counts)"; awk '{print $1}' "$T/game.log" | sort | uniq -c | sort -rn
echo "──── clicks"; grep CLICK "$T/game.log" | sort | uniq -c | head -20
cp "$LOG" "$T/ISMod.log" 2>/dev/null
kill "$GAME" 2>/dev/null; pkill -x ISMod 2>/dev/null
echo "$PASS passed, $FAIL failed"; [ "$FAIL" -eq 0 ]

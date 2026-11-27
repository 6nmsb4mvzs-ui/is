#!/bin/bash
# IS Mod Menu installer / updater.
# Builds the app from source, signs it with a stable local identity (so macOS
# permissions survive updates), removes older versions and launches the new one.
#   bash install.sh                      fresh install
#   bash install.sh --update --dest X    used by the in-app updater
set -eo pipefail
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

REPO="6nmsb4mvzs-ui/is"
APP_NAME="IS Mod Menu"; BUNDLE_ID="com.ismod.menu"; EXE="ISMod"
SUP="$HOME/Library/Application Support/ISMod"; CACHE="$HOME/Library/Caches/ISMod"
KC="$HOME/Library/Keychains/ismod-signing.keychain-db"; IDENT="ISMod Local Signing"
LSR=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
ARGS=("$@"); DEST=""; UPDATE=0; LAUNCH=1
while [ $# -gt 0 ]; do
  case "$1" in --update) UPDATE=1 ;; --dest) DEST="$2"; shift ;; --no-launch) LAUNCH=0 ;; esac
  shift
done

step() { echo "▸ $*"; }
die() { echo "✖ $*" >&2; [ "$UPDATE" = 1 ] || { read -r -p "Press Return to close…" _ </dev/tty || true; }; exit 1; }

# 0. Source: this folder, or download it (curl | bash)
SRC="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
if [ ! -f "$SRC/Package.swift" ]; then
  step "Downloading source…"
  TMP="$(mktemp -d)"
  curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/main" | tar -xz -C "$TMP" --strip-components 1 || die "Download failed"
  exec bash "$TMP/install.sh" ${ARGS[@]+"${ARGS[@]}"}
fi
xattr -dr com.apple.quarantine "$SRC" 2>/dev/null || true
mkdir -p "$SUP" "$CACHE"
VERSION="$(head -1 "$SRC/VERSION" | tr -d '[:space:]')"
echo "⚔️  $APP_NAME $VERSION"

# 1. Apple Command Line Tools (Swift compiler)
if ! xcrun --find swift >/dev/null 2>&1; then
  step "Installing Apple Command Line Tools (one-time)…"
  xcode-select --install >/dev/null 2>&1 || true
  echo "   Click “Install” in the system dialog. Waiting for it to finish…"
  until xcrun --find swift >/dev/null 2>&1; do sleep 10; done
fi

# 2. Build (incremental build cache makes updates fast)
step "Building — first build takes 1–3 minutes…"
BP=(--package-path "$SRC" --scratch-path "$CACHE/build")
swift build --help 2>/dev/null | grep -q -- "--scratch-path" || BP=(--package-path "$SRC" --build-path "$CACHE/build")
if ! swift build -c release "${BP[@]}" >"$CACHE/build.log" 2>&1; then
  tail -30 "$CACHE/build.log"; die "Build failed — full log: $CACHE/build.log"
fi
BIN="$(swift build -c release "${BP[@]}" --show-bin-path)/$EXE"

# 3. App bundle
step "Packaging…"
STAGE="$CACHE/stage"; APP="$STAGE/$APP_NAME.app"
rm -rf "$STAGE"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXE"
rm -rf "$CACHE/AppIcon.iconset"
if "$BIN" --make-iconset "$CACHE/AppIcon.iconset" 2>/dev/null; then
  iconutil -c icns "$CACHE/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns" 2>/dev/null || true
fi
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleExecutable</key><string>$EXE</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST

# 4. Code signing with a local self-signed identity (generated on this Mac, never leaves it)
step "Signing…"
make_identity() {
  local pwf="$SUP/.kcpw" t pw
  if [ -f "$KC" ] && [ -f "$pwf" ] && security find-certificate -c "$IDENT" "$KC" >/dev/null 2>&1; then return 0; fi
  security delete-keychain "$KC" >/dev/null 2>&1 || rm -f "$KC"
  pw="$(uuidgen)"; (umask 077; printf %s "$pw" > "$pwf")
  t="$(mktemp -d)"
  printf '[req]\ndistinguished_name=dn\nx509_extensions=ext\nprompt=no\n[dn]\nCN=%s\n[ext]\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' "$IDENT" > "$t/c.cnf"
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$t/c.cnf" -keyout "$t/k.pem" -out "$t/c.pem" >/dev/null 2>&1 \
  && /usr/bin/openssl pkcs12 -export -inkey "$t/k.pem" -in "$t/c.pem" -name "$IDENT" -passout "pass:$pw" -out "$t/c.p12" >/dev/null 2>&1 \
  && security create-keychain -p "$pw" "$KC" \
  && security set-keychain-settings "$KC" \
  && security import "$t/c.p12" -k "$KC" -P "$pw" -T /usr/bin/codesign >/dev/null \
  && security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$pw" "$KC" >/dev/null 2>&1
  local rc=$?; rm -rf "$t"; return $rc
}
SIGNED=0
if make_identity; then
  security unlock-keychain -p "$(cat "$SUP/.kcpw")" "$KC" >/dev/null 2>&1 || true
  if ! security list-keychains -d user | grep -q "ismod-signing"; then
    LIST=(); while IFS= read -r l; do l="$(echo "$l" | sed -e 's/^[[:space:]]*"//' -e 's/"[[:space:]]*$//')"; [ -n "$l" ] && LIST+=("$l"); done < <(security list-keychains -d user)
    security list-keychains -d user -s "$KC" ${LIST[@]+"${LIST[@]}"} || true
  fi
  codesign --force --deep --keychain "$KC" -s "$IDENT" "$APP" >/dev/null 2>&1 && SIGNED=1
fi
if [ "$SIGNED" = 1 ]; then echo "   Stable signature: permissions survive future updates"
else codesign --force --deep -s - "$APP" >/dev/null 2>&1 || true; echo "   Ad-hoc signature: re-grant permissions after updates"; fi

# 5. Close every running version (new + old prototype)
step "Closing running versions…"
for id in "$BUNDLE_ID" com.idle.slayer.cheat; do
  osascript -e "if application id \"$id\" is running then tell application id \"$id\" to quit" >/dev/null 2>&1 || true
done
for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -x "$EXE" >/dev/null || pgrep -x IdleSlayerCheat >/dev/null || break; sleep 0.5; done
pkill -x "$EXE" 2>/dev/null || true; pkill -x IdleSlayerCheat 2>/dev/null || true
pkill -f "idle_slayer_cheat/is_engine" 2>/dev/null || true

# 6. Install (single copy) and remove older versions + their Dock tiles
if [ -z "$DEST" ]; then
  if [ -w /Applications ]; then DEST="/Applications/$APP_NAME.app"; else mkdir -p "$HOME/Applications"; DEST="$HOME/Applications/$APP_NAME.app"; fi
fi
step "Installing to $DEST…"
rm -rf "$DEST"; ditto "$APP" "$DEST" || die "Couldn't write to $DEST"
"$LSR" -u "$APP" >/dev/null 2>&1 || true; rm -rf "$STAGE"
"$LSR" -f "$DEST" >/dev/null 2>&1 || true
for old in "/Applications/$APP_NAME.app" "$HOME/Applications/$APP_NAME.app" \
           "$HOME/Applications/Idle Slayer Cheat.app" "/Applications/Idle Slayer Cheat.app" \
           "$HOME/Applications/Idle_Slayer_Cheat.app" "/Applications/Idle_Slayer_Cheat.app"; do
  if [ "$old" != "$DEST" ] && [ -d "$old" ]; then "$LSR" -u "$old" >/dev/null 2>&1 || true; rm -rf "$old"; echo "   Removed old copy: $old"; fi
done
rm -rf "$HOME/.idle_slayer_cheat"

P="$CACHE/dock.plist"; CHANGED=0; i=0
if defaults export com.apple.dock "$P" 2>/dev/null; then
  ENC="${DEST// /%20}"
  while LABEL="$(/usr/libexec/PlistBuddy -c "Print :persistent-apps:$i:tile-data:file-label" "$P" 2>/dev/null)"; do
    URL="$(/usr/libexec/PlistBuddy -c "Print :persistent-apps:$i:tile-data:file-data:_CFURLString" "$P" 2>/dev/null || true)"
    if [ "$LABEL" = "Idle Slayer Cheat" ] || [ "$LABEL" = "Idle_Slayer_Cheat" ] || { [ "$LABEL" = "$APP_NAME" ] && [[ "$URL" != *"$ENC"* ]]; }; then
      /usr/libexec/PlistBuddy -c "Delete :persistent-apps:$i" "$P"; CHANGED=1
    else i=$((i + 1)); fi
  done
  if [ "$CHANGED" = 1 ]; then defaults import com.apple.dock "$P"; killall Dock 2>/dev/null || true; echo "   Cleaned old Dock icons"; fi
  rm -f "$P"
fi

# 7. Launch
if [ "$LAUNCH" = 1 ]; then step "Launching…"; open "$DEST"; fi
echo ""
echo "✔ $APP_NAME $VERSION installed."
if [ "$UPDATE" != 1 ]; then
  echo "  First launch: allow Accessibility + Screen Recording when asked (System Settings › Privacy & Security),"
  echo "  then press M while Idle Slayer is in front. You can close this window."
fi

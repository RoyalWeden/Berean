#!/bin/zsh
# Build, install and launch the NATIVE iPhone app (com.berean.native.ios.dev — "Berean Native Dev") on a
# connected physical iPhone. It installs next to the App Store "Berean" (com.berean.app) and the Capacitor
# "Berean Dev" (com.berean.app.dev): different bundle id, no iCloud or App Group entitlements, its own data.
#
#   npm run native:ios:device            # only available physical iPhone
#   npm run native:ios:device -- <UDID>  # a specific one
#   npm run native:ios:device -- --check # test discovery without installing
#   npm run native:ios:device -- --list  # show known iPhones only
#
# Signing: automatic development signing with your team. The team id is read from the gitignored
# apple/Config/Signing.xcconfig; if missing, it is created from ios/App/Signing.xcconfig's DEVELOPMENT_TEAM
# (ONLY the team id is copied — never its bundle id, iCloud container or App Group).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
# Discover first, before generating the project or touching signing configuration.
# Read-only checks never fall through to a build, including with an explicit UDID.
for arg in "$@"; do
  case "$arg" in
    --check|--list|-h|--help) exec python3 scripts/native/iphone_device.py "$@" ;;
  esac
done
UDID="$(python3 scripts/native/iphone_device.py "$@")"
[[ -n "$UDID" ]] || { echo "No physical iPhone selected." >&2; exit 1; }
SIGN="apple/Config/Signing.xcconfig"
if [[ ! -f "$SIGN" ]]; then
  TEAM=""
  [[ -f ios/App/Signing.xcconfig ]] && TEAM="$(sed -n 's/^DEVELOPMENT_TEAM *= *\([A-Z0-9]*\).*/\1/p' ios/App/Signing.xcconfig | head -1)"
  if [[ -z "$TEAM" ]]; then
    echo "No development team found. Create $SIGN with one line:  DEVELOPMENT_TEAM = <your 10-character Team ID>"; exit 1
  fi
  printf '// Local only (gitignored). Native development signing — team id only.\nDEVELOPMENT_TEAM = %s\n' "$TEAM" > "$SIGN"
  echo "Created $SIGN (team id only)."
fi

BUNDLE="com.berean.native.ios.dev"
grep -q "PRODUCT_BUNDLE_IDENTIFIER = $BUNDLE" apple/Config/BereanIOS.xcconfig || { echo "Refusing: the iOS target is not $BUNDLE"; exit 1; }

python3 scripts/native/gen_xcodeproj.py >/dev/null
build_native_app() {
xcodebuild -project apple/Berean.xcodeproj -scheme BereanIOS -configuration Debug \
  -destination "platform=iOS,id=$UDID" -destination-timeout 45 -derivedDataPath build/apple/DerivedData \
  -allowProvisioningUpdates build 2>&1 | awk '/error:|[Uu]navailable|destination|warning: .*[Pp]rovision|BUILD (SUCCEEDED|FAILED)/ && !/^[ ]+(cd|builtin-|\/)/ && length($0) < 640' || {
  BUILD_RESULT=$?
  echo "Build failed — see above. If it mentions provisioning, sign in to your Apple account in Xcode ▸ Settings ▸ Accounts." >&2
  exit "$BUILD_RESULT"
}
}
build_native_app
APP="build/apple/DerivedData/Build/Products/Debug-iphoneos/BereanIOS.app"
[[ -d "$APP" ]] || { echo "Build finished without the expected iPhone app: $APP" >&2; exit 1; }
ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
[[ "$ID" == "$BUNDLE" ]] || { echo "Refusing to install: built bundle id is $ID"; exit 1; }
# Xcode can regenerate App Intents metadata without repeating its incremental
# CodeSign step. Recreate only this generated product, preserving the failed app
# for diagnosis; never change signing settings or install an invalid seal.
if ! codesign --verify --deep --strict "$APP"; then
  STALE_APP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/berean-ios-stale.XXXXXX")"
  mv "$APP" "$STALE_APP_DIR/BereanIOS.app"
  echo "Rebuilding an invalid generated signature. Previous build preserved at $STALE_APP_DIR/BereanIOS.app"
  build_native_app
fi
codesign --verify --deep --strict "$APP" || { echo "Refusing to install: the rebuilt app signature is invalid." >&2; exit 1; }
ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
[[ "$ID" == "$BUNDLE" ]] || { echo "Refusing to install: rebuilt bundle id is $ID"; exit 1; }
if codesign -d --entitlements - "$APP" 2>/dev/null | grep -qE "icloud|application-groups"; then echo "Refusing: the build has iCloud/App Group entitlements"; exit 1; fi
# A build can outlast a wireless connection. Never silently switch targets.
echo "Build verified. Checking the same iPhone before installing…"
python3 scripts/native/iphone_device.py --check "$UDID"
xcrun devicectl device install app --device "$UDID" "$APP"
xcrun devicectl device process launch --device "$UDID" "$BUNDLE" || echo "Installed. If launch was refused, unlock the iPhone (and trust the developer: Settings ▸ General ▸ VPN & Device Management)."

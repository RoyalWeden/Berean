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
BUNDLE="com.berean.native.ios.dev"
# Require the exact development target before generating anything. A regex
# substring would also accept another target with this prefix or a commented ID.
awk -v expected="$BUNDLE" '
  /^[[:space:]]*PRODUCT_BUNDLE_IDENTIFIER([[:space:]]|=|\[)/ {
    sub(/\/\/.*/, "")
    sub(/^[[:space:]]*PRODUCT_BUNDLE_IDENTIFIER[[:space:]]*=[[:space:]]*/, "")
    sub(/[[:space:]]*$/, "")
    if ($0 != expected) wrong = 1
    count++
  }
  END { exit (count != 1 || wrong) }
' apple/Config/BereanIOS.xcconfig || { echo "Refusing: the iOS target is not $BUNDLE" >&2; exit 1; }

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

python3 scripts/native/gen_xcodeproj.py >/dev/null
destination_retry=1
build_native_app() {
  local result output
  while true; do
    echo "Building Berean Native Dev for the selected iPhone…"
    if output="$(xcodebuild -project apple/Berean.xcodeproj -scheme BereanIOS -configuration Debug \
        -destination "platform=iOS,id=$UDID" -destination-timeout 45 -derivedDataPath build/apple/DerivedData \
        -allowProvisioningUpdates build 2>&1 | awk '/error:|[Uu]navailable|destination|warning: .*[Pp]rovision|BUILD (SUCCEEDED|FAILED)/ && !/^[ ]+(cd|builtin-|\/)/ && length($0) < 640')"; then
      result=0
    else
      result=$?
    fi
    [[ -z "$output" ]] || printf '%s\n' "$output"
    if (( result == 0 )); then return 0; fi
    # A missing iOS platform also emits the transient-looking destination error.
    if (( result == 70 )) && grep -Eiq 'error:[[:space:]]*iOS[[:space:]]+[0-9.]+ is not installed' <<< "$output"; then
      echo "Xcode needs the requested iOS platform. Install it in Xcode Settings and retry." >&2
      exit "$result"
    fi
    # Xcode may lose a wireless destination between discovery and the build.
    # One recheck and retry for that error only, shared with the seal rebuild.
    if (( result == 70 )) && grep -Eq '^xcodebuild: error: (Unable to find a destination|Timed out waiting for all destinations) matching the provided destination specifier' <<< "$output"; then
      if (( ! destination_retry )); then
        echo "Xcode still cannot reach the selected iPhone. Unlock it, connect by cable and run npm run native:ios:device -- --check." >&2
        exit "$result"
      fi
      destination_retry=0
      echo "Xcode lost the destination. Checking the same iPhone before one retry…" >&2
      python3 scripts/native/iphone_device.py --check "$UDID"
      continue
    fi
    echo "Build failed — see above. If it mentions provisioning, sign in to your Apple account in Xcode ▸ Settings ▸ Accounts." >&2
    exit "$result"
  done
}
APP="build/apple/DerivedData/Build/Products/Debug-iphoneos/BereanIOS.app"
check_product() {
  [[ -d "$APP" && ! -L "$APP" ]] || { echo "Build finished without the expected iPhone app: $APP" >&2; exit 1; }
  local built_id
  built_id="$(python3 -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb"))["CFBundleIdentifier"])' "$APP/Info.plist")"
  [[ "$built_id" == "$BUNDLE" ]] || { echo "Refusing to install: built bundle id is $built_id" >&2; exit 1; }
}
build_native_app
check_product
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
check_product
# An unreadable signature must never count as an empty set of capabilities.
python3 - "$APP" "$BUNDLE" <<'PY'
import plistlib
import subprocess
import sys
from xml.parsers.expat import ExpatError

try:
    raw = subprocess.check_output(["codesign", "-d", "--entitlements", "-", "--xml", sys.argv[1]],
                                  stderr=subprocess.PIPE)
    entitlements = plistlib.loads(raw)
except (OSError, subprocess.CalledProcessError, plistlib.InvalidFileException, ValueError, ExpatError):
    raise SystemExit("Refusing to install: could not read the signed iPhone entitlements.")
identifier = entitlements.get("application-identifier") if isinstance(entitlements, dict) else None
prefix, _, bundle = identifier.partition(".") if isinstance(identifier, str) else ("", "", "")
if not prefix or bundle != sys.argv[2]:
    raise SystemExit("Refusing to install: signed iPhone identity does not match the development app.")
if any(part in key.lower() for key in entitlements for part in ("icloud", "ubiquity", "application-groups")):
    raise SystemExit("Refusing to install: the build has iCloud or App Group entitlements.")
PY
# A build can outlast a wireless connection. Never silently switch targets.
echo "Build verified. Checking the same iPhone before installing…"
python3 scripts/native/iphone_device.py --check "$UDID"
xcrun devicectl device install app --device "$UDID" "$APP"
xcrun devicectl device process launch --device "$UDID" "$BUNDLE" || echo "Installed. If launch was refused, unlock the iPhone (and trust the developer: Settings ▸ General ▸ VPN & Device Management)."

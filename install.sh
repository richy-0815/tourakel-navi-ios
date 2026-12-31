#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if [ $# -ne 2 ]; then
  echo "Aufruf: ./install.sh \"Name des Geräts\" TEAM-ID"
  xcrun devicectl list devices
  exit 1
fi

xcodebuild -quiet -project TourakelNavi/TourakelNavi.xcodeproj -scheme TourakelNavi -configuration Debug \
  -destination "platform=iOS,name=$1" -derivedDataPath TourakelNavi/build-device \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  -skipMacroValidation -skipPackagePluginValidation \
  DEVELOPMENT_TEAM="$2" CODE_SIGN_STYLE=Automatic build

xcrun devicectl device install app --device "$1" \
  TourakelNavi/build-device/Build/Products/Debug-iphoneos/TourakelNavi.app
echo "Installiert auf $1."

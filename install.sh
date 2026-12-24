#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if [ $# -ne 2 ]; then
  echo "Aufruf: ./install.sh \"Name des Geräts\" TEAM-ID"
  xcrun devicectl list devices
  exit 1
fi

xcodebuild -quiet -project RigNavi/RigNavi.xcodeproj -scheme RigNavi -configuration Debug \
  -destination "platform=iOS,name=$1" -derivedDataPath RigNavi/build-device \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  -skipMacroValidation -skipPackagePluginValidation \
  DEVELOPMENT_TEAM="$2" CODE_SIGN_STYLE=Automatic build

xcrun devicectl device install app --device "$1" \
  RigNavi/build-device/Build/Products/Debug-iphoneos/RigNavi.app
echo "Installiert auf $1."

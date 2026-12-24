#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

(cd RigNaviKit && swift test)

xcodebuild -quiet -project RigNavi/RigNavi.xcodeproj -scheme RigNavi \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath RigNavi/build -skipMacroValidation -skipPackagePluginValidation \
  CODE_SIGNING_ALLOWED=NO build

echo "Tests und Simulator-Build erfolgreich."

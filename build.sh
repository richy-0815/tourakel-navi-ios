#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

(cd TourakelNaviKit && swift test)

xcodebuild -quiet -project TourakelNavi/TourakelNavi.xcodeproj -scheme TourakelNavi \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath TourakelNavi/build -skipMacroValidation -skipPackagePluginValidation \
  CODE_SIGNING_ALLOWED=NO build

echo "Tests und Simulator-Build erfolgreich."

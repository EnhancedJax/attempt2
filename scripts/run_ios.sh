#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

DEVICE_ID="CEFAEB1A-9873-574E-842C-2F648B9A711A"
BUNDLE_ID="com.jax.attempt2"
DERIVED_DATA_PATH="build/ios/DerivedData"

rm -rf build
mkdir -p build/ios
touch build/.gdignore

BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo "0")"
BUILD_TIME="$(date "+%Y-%m-%d %H:%M:%S")"
cat > tables/build_info.json <<EOF
{
	"build_number": "$BUILD_NUMBER",
	"build_time": "$BUILD_TIME"
}
EOF
echo "Building iOS #$BUILD_NUMBER ($BUILD_TIME)"

/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-debug "iOS" build/ios/attempt2.xcodeproj
xcodebuild \
	-project build/ios/attempt2.xcodeproj \
	-scheme attempt2 \
	-configuration Debug \
	-destination "generic/platform=iOS" \
	-derivedDataPath "$DERIVED_DATA_PATH" \
	-allowProvisioningUpdates \
	CODE_SIGN_STYLE=Automatic \
	DEVELOPMENT_TEAM=7FP9UYK364 \
	build
xcrun devicectl device install app --device "$DEVICE_ID" "$DERIVED_DATA_PATH/Build/Products/Debug-iphoneos/attempt2.app"
xcrun devicectl device process launch --device "$DEVICE_ID" "$BUNDLE_ID"

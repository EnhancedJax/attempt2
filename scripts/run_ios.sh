rm -rf build
mkdir build
mkdir build/ios
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-debug "iOS" build/ios/attempt2.xcodeproj
open build/ios/attempt2.xcodeproj
# xcodebuild -project build/ios/attempt2.xcodeproj -scheme attempt2 -configuration Debug -destination "generic/platform=iOS" -derivedDataPath build/ios -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM=7FP9UYK364 build
# xcrun devicectl device install app --device CEFAEB1A-9873-574E-842C-2F648B9A711A build/ios/DerivedData/Build/Products/Debug-iphoneos/attempt2.app
# xcrun devicectl device process launch --device CEFAEB1A-9873-574E-842C-2F648B9A711A com.jax.attempt2
#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter --version
flutter pub get
flutter test
icons=macos/Runner/Assets.xcassets/AppIcon.appiconset
for size in 16 32 64 128 256 512 1024; do
  sips -s format png -z "$size" "$size" host/cat.ico --out "$icons/app_icon_$size.png" >/dev/null
done
flutter build macos --release
stage=$(mktemp -d)
app="$stage/DrinkWaterCat.app"
ditto build/macos/Build/Products/Release/drink_water_cat.app "$app"
for asset in poses idle return plain bowl; do
  test -s "$app/Contents/Frameworks/App.framework/Resources/flutter_assets/art/$asset.png"
done
codesign --force --deep --sign - --entitlements macos/Runner/Release.entitlements "$app"
codesign --verify --deep --strict "$app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -volname DrinkWaterCat -srcfolder "$stage" build/DrinkWaterCat.dmg
hdiutil verify build/DrinkWaterCat.dmg


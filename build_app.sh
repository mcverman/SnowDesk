#!/bin/bash
# Собирает SnowDesk.app в папке build/. Нужны Xcode или Command Line Tools (xcode-select --install).
# ./build_app.sh --dist  — ещё и упаковывает dist/SnowDesk.zip и dist/SnowDesk.dmg (с ярлыком «Программы»).
set -euo pipefail
cd "$(dirname "$0")"

VERSION="1.1"
BUILD="2"

# Универсальная сборка (Apple Silicon + Intel) напрямую через swiftc
mkdir -p .build/release
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macosx12.0" -module-name SnowDesk Sources/SnowDesk/*.swift -o ".build/release/SnowDesk-$arch"
done
lipo -create .build/release/SnowDesk-arm64 .build/release/SnowDesk-x86_64 -output .build/release/SnowDesk

APP="build/SnowDesk.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "Icon/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp ".build/release/SnowDesk" "$APP/Contents/MacOS/SnowDesk"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>SnowDesk</string>
    <key>CFBundleDisplayName</key><string>SnowDesk</string>
    <key>CFBundleIdentifier</key><string>local.snowdesk.SnowDesk</string>
    <key>CFBundleExecutable</key><string>SnowDesk</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "codesign пропущен"
echo "Готово: $APP (версия $VERSION)"

if [[ "${1:-}" == "--dist" ]]; then
    mkdir -p dist
    rm -f dist/SnowDesk.zip dist/SnowDesk.dmg
    ditto -c -k --sequesterRsrc --keepParent "$APP" dist/SnowDesk.zip

    STAGE="$(mktemp -d)"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Программы"
    hdiutil create -volname "SnowDesk $VERSION" -srcfolder "$STAGE" -ov -format UDZO dist/SnowDesk.dmg >/dev/null
    rm -rf "$STAGE"
    echo "Упаковано: dist/SnowDesk.zip, dist/SnowDesk.dmg"
fi

echo "Запуск: open $APP"

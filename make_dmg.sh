#!/bin/bash
# Собирает красивый установщик dist/SnowDesk.dmg из build/SnowDesk.app.
# Нужен create-dmg (brew install create-dmg). Обычно вызывается из ./build_app.sh --dist.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/SnowDesk.app"
[[ -d "$APP" ]] || { echo "Сначала соберите приложение: ./build_app.sh"; exit 1; }
command -v create-dmg >/dev/null || { echo "Нужен create-dmg: brew install create-dmg"; exit 1; }
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")

# 1. Фон 660×400 и @2x рисуется кодом и склеивается в один TIFF для Retina.
WORK=".build/dmg"
rm -rf "$WORK" && mkdir -p "$WORK/src"
swiftc -O dmg/make_background.swift -o "$WORK/make_background"
"$WORK/make_background" "$WORK"
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$WORK/background.tiff" >/dev/null 2>&1

# Окно 660×428: create-dmg задаёт размер вместе с заголовком окна (~28 pt),
# так что под фон 660×400 остаётся ровно его размер.

# 2. Содержимое образа — только приложение; ярлык «Программы» добавит create-dmg.
cp -R "$APP" "$WORK/src/"

mkdir -p dist
rm -f dist/SnowDesk.dmg
create-dmg \
    --volname "SnowDesk $VERSION" \
    --volicon "Icon/AppIcon.icns" \
    --background "$WORK/background.tiff" \
    --window-pos 200 140 \
    --window-size 660 428 \
    --icon-size 128 \
    --text-size 13 \
    --icon "SnowDesk.app" 165 190 \
    --app-drop-link 495 190 \
    --app-drop-link-name "Программы" \
    --no-internet-enable \
    --hdiutil-quiet \
    "dist/SnowDesk.dmg" "$WORK/src" >/dev/null

echo "Готово: dist/SnowDesk.dmg"

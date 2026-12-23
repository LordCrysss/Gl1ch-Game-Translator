#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
  echo "Ця програма призначена лише для macOS."; exit 1
fi
if [[ "$(uname -m)" != arm64 ]]; then
  echo "Потрібен Mac з Apple Silicon."; exit 1
fi
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Потрібні Xcode Command Line Tools. Підтвердьте встановлення, потім запустіть Install.command повторно."
  xcode-select --install || true
  exit 1
fi
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
if [[ "${SDK_VERSION%%.*}" -lt 15 ]]; then
  echo "Потрібна версія macOS SDK 15 або новіша. Оновіть Xcode Command Line Tools."; exit 1
fi
if [[ ! -s AppIcon.icns ]]; then
  echo "Файл AppIcon.icns відсутній. Розпакуйте повний архів або завантажте всі файли проєкту."; exit 1
fi
bash SetupOffline.command
APP="$HOME/Applications/Gl1ch Game Translator 6.2.1.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
BUILT="$TMP/Gl1ch Game Translator 6.2.1.app"
mkdir -p "$BUILT/Contents/MacOS" "$BUILT/Contents/Resources"
cp LICENSE.txt COPYRIGHT.txt offline_worker.py AppIcon.icns "$BUILT/Contents/Resources/"
echo "Збираю перекладач…"
xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -O -target arm64-apple-macos15.0 Translator.swift -o "$BUILT/Contents/MacOS/ScreenshotTranslator"
cat > "$BUILT/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ScreenshotTranslator</string>
<key>CFBundleIdentifier</key><string>local.gl1ch.gametranslator.v621</string>
<key>CFBundleName</key><string>Gl1ch Game Translator</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>NSHumanReadableCopyright</key><string>© 2026 Gl1ch</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>uk</string>
<key>CFBundleLocalizations</key><array><string>uk</string></array>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>6.2.1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$BUILT"
mkdir -p "$HOME/Applications"
if [[ -e "$APP" ]]; then
  echo "Перекладач вже існує в $APP. Видаліть його вручну, якщо хочете встановити нову версію."; exit 1
fi
mv "$BUILT" "$APP"
open "$APP"
echo "Готово: $APP"

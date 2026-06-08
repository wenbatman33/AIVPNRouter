#!/bin/bash
# 把 main.swift 編譯並組裝成 AIVPNRouter.app（選單列 App）
# 用 Command Line Tools 的 swiftc + MacOSX15 SDK（繞過完整 Xcode 授權限制）
set -euo pipefail

cd "$(dirname "$0")"
ROOT="$(pwd)"
BUILD="$ROOT/../build"
APP="$BUILD/AIVPNRouter.app"
SWIFTC="/Library/Developer/CommandLineTools/usr/bin/swiftc"
LIPO="/Library/Developer/CommandLineTools/usr/bin/lipo"
SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX15.sdk"
TARGET="arm64-apple-macosx14.0"

echo "🧹 清理舊產物…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "🔨 編譯 Swift（通用版 arm64 + x86_64）…"
BIN="$APP/Contents/MacOS/AIVPNRouter"
"$SWIFTC" -sdk "$SDK" -target arm64-apple-macosx14.0  -O "$ROOT/Sources/main.swift" -o "$BUILD/bin_arm64"
"$SWIFTC" -sdk "$SDK" -target x86_64-apple-macosx14.0 -O "$ROOT/Sources/main.swift" -o "$BUILD/bin_x86_64"
"$LIPO" -create "$BUILD/bin_arm64" "$BUILD/bin_x86_64" -output "$BIN"
rm -f "$BUILD/bin_arm64" "$BUILD/bin_x86_64"
echo "   架構：$("$LIPO" -archs "$BIN")"

echo "📦 組裝 bundle…"
cp "$ROOT/Resources/ai-vpn-router.sh" "$APP/Contents/Resources/ai-vpn-router.sh"
chmod 755 "$APP/Contents/Resources/ai-vpn-router.sh"

# 若有 icon_1024.png 則產生 AppIcon.icns
if [ -f "$ROOT/Resources/icon_1024.png" ]; then
    echo "🎨 產生 AppIcon.icns…"
    ICONSET="$BUILD/AppIcon.iconset"
    rm -rf "$ICONSET"; mkdir -p "$ICONSET"
    for s in 16 32 64 128 256 512 1024; do
        sips -z $s $s "$ROOT/Resources/icon_1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    done
    # Retina (@2x) 命名
    cp "$ICONSET/icon_32x32.png"   "$ICONSET/icon_16x16@2x.png"
    cp "$ICONSET/icon_64x64.png"   "$ICONSET/icon_32x32@2x.png"
    cp "$ICONSET/icon_256x256.png" "$ICONSET/icon_128x128@2x.png"
    cp "$ICONSET/icon_512x512.png" "$ICONSET/icon_256x256@2x.png"
    cp "$ICONSET/icon_1024x1024.png" "$ICONSET/icon_512x512@2x.png"
    rm -f "$ICONSET/icon_64x64.png" "$ICONSET/icon_1024x1024.png"
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
    rm -rf "$ICONSET"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>AIVPNRouter</string>
    <key>CFBundleDisplayName</key>     <string>AI VPN Router</string>
    <key>CFBundleIdentifier</key>      <string>com.willcoming.aivpnrouter</string>
    <key>CFBundleVersion</key>         <string>1.0</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleExecutable</key>      <string>AIVPNRouter</string>
    <key>NSPrincipalClass</key>        <string>NSApplication</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>  <string>13.0</string>
    <key>LSUIElement</key>             <false/>
    <key>NSHumanReadableCopyright</key><string>AI VPN split-tunnel menu bar tool</string>
</dict>
</plist>
PLIST

echo "✍️  Ad-hoc 簽章…"
codesign --force --deep --sign - "$APP" 2>/dev/null || echo "（簽章略過，不影響本機執行）"

echo ""
echo "✅ 完成：$APP"
echo "   開啟：open \"$APP\""

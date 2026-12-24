#!/bin/bash
# 一键编译、组装、签名并安装 DockMin.app
set -euo pipefail
cd "$(dirname "$0")"

CERT_NAME="DockMin Code Signing"

echo "==> 编译 SwiftPM (release)..."
swift build -c release

APP="build/DockMin.app"
echo "==> 组装 $APP ..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

BIN_DIR=$(swift build -c release --show-bin-path)
cp "$BIN_DIR/DockMin" "$APP/Contents/MacOS/DockMin"
cp "Info.plist" "$APP/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> 代码签名 ($CERT_NAME)..."
SIGNED=0
for _ in 1 2 3; do
    if codesign --force --sign "$CERT_NAME" "$APP" 2>/dev/null; then
        SIGNED=1
        break
    fi
    sleep 1
done
if [ "$SIGNED" != "1" ]; then
    echo "签名失败：请先运行 sign_setup.sh 创建签名身份" >&2
    exit 1
fi

INSTALL_DIR="/Applications"
if [ ! -w "$INSTALL_DIR" ]; then
    INSTALL_DIR="$HOME/Applications"
fi
mkdir -p "$INSTALL_DIR"

echo "==> 安装到 $INSTALL_DIR ..."
rm -rf "$INSTALL_DIR/DockMin.app"
cp -R "$APP" "$INSTALL_DIR/DockMin.app"
touch "$INSTALL_DIR/DockMin.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
[ -x "$LSREGISTER" ] && "$LSREGISTER" -f "$INSTALL_DIR/DockMin.app" >/dev/null 2>&1 || true

echo "==> 完成"
echo "应用位置: $INSTALL_DIR/DockMin.app"
echo "运行方式: open \"$INSTALL_DIR/DockMin.app\""

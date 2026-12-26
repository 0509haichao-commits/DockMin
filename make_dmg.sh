#!/bin/bash
# 一键生成带版本号的 DMG 安装包：Release 编译 → 组装 .app → 自签名 → 打包 DMG
# 注意：不修改、不替代 make_app.sh 的安装行为
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="DockMin"
CERT_NAME="DockMin Code Signing"

# 版本号取自 Info.plist，保证 DMG 文件名与包内版本一致
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" Info.plist)

echo "==> 编译 SwiftPM (release)..."
swift build -c release

APP="build/$APP_NAME.app"
STAGE="build/dmg-stage"
DMG="build/${APP_NAME}-${VERSION}.dmg"

echo "==> 组装 $APP ..."
rm -rf "$APP" "$STAGE"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

BIN_DIR=$(swift build -c release --show-bin-path)
cp "$BIN_DIR/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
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
codesign --verify --verbose=2 "$APP" >/dev/null 2>&1 || echo "警告：签名校验未通过（可继续，但首次打开可能被拦截）" >&2

echo "==> 准备 DMG 内容..."
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
# Applications 快捷方式，方便直接拖拽安装
ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/首次打开说明.txt" <<'TXT'
DockMin 首次打开说明
====================

一、首次打开被系统拦截怎么办
DockMin 使用自签名证书，未经过 Apple 公证，第一次打开需要手动确认：
1. 把 DockMin 拖进「应用程序」文件夹（或双击窗口里的 Applications 快捷方式）
2. 在「应用程序」里按住 Control 键点击 DockMin 图标，选择「打开」
3. 弹窗中再点一次「打开」，之后即可正常双击启动

如果仍提示无法打开：打开「系统设置 → 隐私与安全性」，在页面下方找到被拦截提示，
点「仍要打开」。

二、授予辅助功能权限（必需，否则点击 Dock 无反应）
1. 启动 DockMin，菜单栏会出现 DockMin 图标
2. 首次运行会弹出授权引导；也可以点菜单栏图标 →「辅助功能权限…」
3. 在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 DockMin
4. 勾选后无需退出重开，DockMin 会自动检测授权并在约 1 秒内生效

三、使用方法
把任意应用切到前台，点击它自己的 Dock 图标即可最小化窗口；
该应用窗口已最小化时，再点一次图标即可还原。

四、设置
点击菜单栏图标 →「设置…」，可管理：总开关、最小化延迟、排除名单、
开机自启、辅助功能权限、菜单栏图标、外观、语言，并导出诊断日志。

详细说明与源码：https://github.com/0509haichao-commits/DockMin
TXT

echo "==> 生成 $DMG ..."
rm -f "$DMG"
hdiutil create \
    -volname "$APP_NAME $VERSION" \
    -srcfolder "$STAGE" \
    -fs HFS+ \
    -format UDZO \
    -ov \
    "$DMG" >/dev/null

rm -rf "$STAGE"

SIZE=$(du -h "$DMG" | cut -f1 | tr -d ' ')
echo "==> 完成"
echo "DMG: $DMG ($SIZE, 版本 $VERSION build $BUILD)"
echo "安装: 打开 DMG，把 DockMin 拖到 Applications，右键「打开」首次启动"

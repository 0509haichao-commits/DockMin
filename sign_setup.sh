#!/bin/bash
# 创建 DockMin 的代码签名身份（只需运行一次）
# 说明：临时(ad-hoc)签名的应用无法被加入「辅助功能」白名单，
#       所以用固定自签名证书签名，保证签名稳定、可被系统识别。
#       证书导入「登录钥匙串」，codesign 才能正常使用。
set -euo pipefail

CERT_NAME="DockMin Code Signing"
PASS="dockmin123"

if security find-identity -p codesigning 2>/dev/null | grep -q "$CERT_NAME"; then
    echo "签名身份已存在，跳过创建。"
    exit 0
fi

openssl req -newkey rsa:2048 -nodes -keyout /tmp/dockmin.key -x509 -days 3650 \
  -out /tmp/dockmin.crt -subj "/CN=$CERT_NAME" \
  -addext "extendedKeyUsage=codeSigning" \
  -addext "keyUsage=digitalSignature" >/dev/null 2>&1

# 用旧版 PBE + SHA1 MAC，兼容 macOS 的 security import
openssl pkcs12 -export -inkey /tmp/dockmin.key -in /tmp/dockmin.crt \
  -out /tmp/dockmin.p12 -passout "pass:$PASS" \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg SHA1 >/dev/null 2>&1

security import /tmp/dockmin.p12 -k "$HOME/Library/Keychains/login.keychain-db" -T /usr/bin/codesign -A -P "$PASS" >/dev/null 2>&1
rm -f /tmp/dockmin.key /tmp/dockmin.crt /tmp/dockmin.p12

echo "签名身份已创建: $CERT_NAME"

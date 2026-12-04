#!/usr/bin/env bash
# theos-style 裸编译：clang(darwin target) + ld64.lld + iPhoneOS SDK sysroot + ldid ad-hoc 签名
# 版本号来自 ios_objc/VERSION（如 1.0），产物名 OneTicket-v1.0.ipa，不覆盖历史版本
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="${SDK:-/opt/sdks/iPhoneOS16.5.sdk}"
VER="$(cat "$HERE/VERSION" | tr -d '[:space:]')"
VER="${VER:-1.0}"
OUT="$HERE/build"
APP="$OUT/OneTicket.app"
TARGET="arm64-apple-ios15.0"
SDKVER="$(basename "$SDK" | sed -e 's/iPhoneOS//' -e 's/\.sdk//')"

echo "== 版本: v$VER"
echo "== SDK: $SDK  (sdkver=$SDKVER)"
[ -d "$SDK" ] || { echo "SDK 不存在：$SDK"; exit 1; }

LD64=""
for c in /usr/bin/ld64.lld /usr/local/bin/ld64.lld /usr/lib/llvm-*/bin/ld64.lld; do
  if [ -x "$c" ]; then LD64="$c"; break; fi
done
if [ -z "$LD64" ]; then LD64="$(command -v ld64.lld || true)"; fi
echo "== ld64: ${LD64:-<clang 默认>}"

if [ -n "$LD64" ]; then
  LDARG="--ld-path=$LD64"
else
  LDARG="-fuse-ld=lld"
fi

LDFLAGS_EXTRA="-Wl,-arch,arm64 -Wl,-platform_version,ios,15.0,$SDKVER -Wl,-syslibroot,$SDK -Wl,-dead_strip"

mkdir -p "$APP"
rm -f "$APP/OneTicket"

SRCS=$(ls "$HERE"/Sources/*.m)

set -x
clang -target "$TARGET" \
      -isysroot "$SDK" \
      -fobjc-arc -fblocks -O2 -Wall \
      -Wno-unused-variable \
      -o "$APP/OneTicket" \
      $SRCS \
      -framework UIKit -framework Foundation -framework CoreGraphics -framework WebKit -framework QuartzCore -framework AudioToolbox \
      $LDARG \
      $LDFLAGS_EXTRA
set +x

# 注入版本号
sed "s/__APPVER__/$VER/g" "$HERE/Info.plist" > "$APP/Info.plist"
echo "== Info.plist 版本: $(grep -A1 CFBundleShortVersionString "$APP/Info.plist" | tail -1 | tr -d ' \t')"

# 拷贝 App 图标（裸编译无 actool，直接平铺 PNG + Info.plist CFBundleIcons）
if [ -d "$HERE/Resources" ]; then
  cp -f "$HERE"/Resources/*.png "$APP/" 2>/dev/null || true
  echo "== 图标: $(ls "$APP" | grep -c '^AppIcon') 个"
fi

if command -v ldid >/dev/null 2>&1; then
  ldid -S "$APP/OneTicket" && echo "== ldid 签名完成"
else
  echo "!! 没有 ldid，产物未签名"
fi

cd "$OUT"
rm -rf Payload
mkdir -p Payload
cp -R "$APP" Payload/
IPA="OneTicket-v$VER.ipa"
rm -f "$IPA"
zip -qr "$IPA" Payload
echo "== 产物: $OUT/$IPA"
ls -lh "$OUT/$IPA"
file "$APP/OneTicket" || true

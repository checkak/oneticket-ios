#!/usr/bin/env bash
# theos-style 裸编译：clang(darwin target) + ld64.lld + iPhoneOS SDK sysroot + ldid ad-hoc 签名
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="${SDK:-/opt/sdks/iPhoneOS16.5.sdk}"
OUT="$HERE/build"
APP="$OUT/OneTicket.app"
TARGET="arm64-apple-ios15.0"
SDKVER="$(basename "$SDK" | sed -e 's/iPhoneOS//' -e 's/\.sdk//')"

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

# Linux 上的 clang 不会给 Mach-O 链接器补 -arch / -platform_version，这里手动喂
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
      -framework UIKit -framework Foundation -framework CoreGraphics -framework WebKit \
      $LDARG \
      $LDFLAGS_EXTRA
set +x

cp "$HERE/Info.plist" "$APP/Info.plist"

if command -v ldid >/dev/null 2>&1; then
  ldid -S "$APP/OneTicket" && echo "== ldid 签名完成"
else
  echo "!! 没有 ldid，产物未签名"
fi

cd "$OUT"
rm -rf Payload OneTicket.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qr OneTicket.ipa Payload
echo "== 产物: $OUT/OneTicket.ipa"
ls -lh "$OUT/OneTicket.ipa"
file "$APP/OneTicket" || true

#!/usr/bin/env bash
# theos-style 裸编译：clang(darwin target) + ld64.lld + iPhoneOS SDK sysroot + ldid ad-hoc 签名
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
SDK="${SDK:-/opt/sdks/iPhoneOS16.5.sdk}"
OUT="$HERE/build"
APP="$OUT/OneTicket.app"
TARGET="arm64-apple-ios15.0"

echo "== SDK: $SDK"
[ -d "$SDK" ] || { echo "SDK 不存在：$SDK"; exit 1; }

# 找 Mach-O 链接器（ld64.lld）
LD64=""
for c in ld64.lld /usr/bin/ld64.lld /usr/lib/llvm-*/bin/ld64.lld "$(command -v ld64.lld || true)"; do
  if [ -x "$c" ] || command -v "$c" >/dev/null 2>&1; then LD64="$c"; break; fi
done
echo "== ld64: ${LD64:-<clang 默认>}"

mkdir -p "$APP"
rm -f "$APP/OneTicket"

SRCS=$(ls "$HERE"/Sources/*.m)

set -x
clang -target "$TARGET" \
      -isysroot "$SDK" \
      -fobjc-arc -fblocks -fmodules -O2 -Wall \
      -Wno-unused-variable \
      -o "$APP/OneTicket" \
      $SRCS \
      -framework UIKit -framework Foundation -framework CoreGraphics \
      ${LD64:+-fuse-ld="$LD64"} \
      -Wl,-dead_strip
set +x

cp "$HERE/Info.plist" "$APP/Info.plist"

# ad-hoc 签名（越狱机 / TrollStore 均可用）
if command -v ldid >/dev/null 2>&1; then
  ldid -S "$APP/OneTicket" && echo "== ldid 签名完成"
else
  echo "!! 没有 ldid，产物未签名（TrollStore 可能拒装）"
fi

# 打 IPA
cd "$OUT"
rm -rf Payload OneTicket.ipa
mkdir -p Payload
cp -R "$APP" Payload/
zip -qr OneTicket.ipa Payload
echo "== 产物: $OUT/OneTicket.ipa"
ls -lh "$OUT/OneTicket.ipa"
file "$APP/OneTicket" || true

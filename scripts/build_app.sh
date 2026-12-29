#!/bin/bash
# ネットワークアクセスは行わない。
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP="$ROOT/build/Mado.app"

echo "==> swift build -c release"
swift build -c release --product Mado
BIN="$(swift build -c release --show-bin-path)/Mado"
if [ ! -x "$BIN" ]; then
  echo "release binary not found: $BIN" >&2
  exit 1
fi

echo "==> generate icon"
rm -rf "$ROOT/build/AppIcon.iconset" "$ROOT/build/AppIcon.icns"
swift "$ROOT/scripts/make_icon.swift" "$ROOT/build/AppIcon.iconset"
iconutil -c icns "$ROOT/build/AppIcon.iconset" -o "$ROOT/build/AppIcon.icns"

echo "==> assemble bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Mado"
cp "$ROOT/build/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 署名"
"$ROOT/scripts/sign-app.sh" "$APP"

echo "==> self-test in bundle"
"$APP/Contents/MacOS/Mado" --self-test

echo "Built $APP"

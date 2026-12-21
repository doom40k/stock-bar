#!/usr/bin/env bash
set -euo pipefail

APP_NAME="AStockVolume"
DISPLAY_NAME="A股量能"
VERSION="1.0.0"
BUILD_NUMBER="1"
ARCH="universal"
SKIP_DMG="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      VERSION="$2"
      shift 2
      ;;
    --build)
      BUILD_NUMBER="$2"
      shift 2
      ;;
    --arch)
      ARCH="$2"
      shift 2
      ;;
    --skip-dmg)
      SKIP_DMG="true"
      shift 1
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Packaging $APP_NAME v$VERSION (build $BUILD_NUMBER, arch: $ARCH)"

rm -rf "$DIST_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cd "$ROOT_DIR"

if [[ "$ARCH" == "universal" ]]; then
  echo "==> Building arm64..."
  swift build -c release --arch arm64 ${SWIFT_BUILD_FLAGS:-}
  ARM_DIR="$(swift build -c release --arch arm64 ${SWIFT_BUILD_FLAGS:-} --show-bin-path)"
  ARM_BIN="$ARM_DIR/$APP_NAME"

  echo "==> Building x86_64..."
  swift build -c release --arch x86_64 ${SWIFT_BUILD_FLAGS:-}
  X86_DIR="$(swift build -c release --arch x86_64 ${SWIFT_BUILD_FLAGS:-} --show-bin-path)"
  X86_BIN="$X86_DIR/$APP_NAME"

  echo "==> Merging universal binary with lipo..."
  lipo -create "$ARM_BIN" "$X86_BIN" -output "$MACOS_DIR/$APP_NAME"
else
  echo "==> Building $ARCH..."
  swift build -c release --arch "$ARCH" ${SWIFT_BUILD_FLAGS:-}
  BIN_DIR="$(swift build -c release --arch "$ARCH" ${SWIFT_BUILD_FLAGS:-} --show-bin-path)"
  BIN_PATH="$BIN_DIR/$APP_NAME"
  cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
fi

chmod +x "$MACOS_DIR/$APP_NAME"

# 生成 Info.plist
sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD_NUMBER/g" \
  "$ROOT_DIR/Resources/Info.plist" > "$CONTENTS_DIR/Info.plist"

# 生成 .icns 应用图标
swift "$ROOT_DIR/scripts/make_icon.swift" "$RESOURCES_DIR/AppIcon.icns"

# 签名（默认使用 ad-hoc 签名；若配置了 APPLE_SIGNING_IDENTITY 则使用证书签名）
SIGN_IDENTITY="${APPLE_SIGNING_IDENTITY:--}"
echo "==> Signing app bundle with identity: $SIGN_IDENTITY"
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

# 打包 ZIP
ZIP_NAME="${APP_NAME}-${VERSION}-${ARCH}.zip"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"
echo "==> Creating $ZIP_NAME..."
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

# 打包 DMG
if [[ "$SKIP_DMG" != "true" ]]; then
  DMG_NAME="${APP_NAME}-${VERSION}-${ARCH}.dmg"
  DMG_PATH="$DIST_DIR/$DMG_NAME"
  DMG_STAGE="$DIST_DIR/dmg_stage"
  mkdir -p "$DMG_STAGE"
  cp -R "$APP_BUNDLE" "$DMG_STAGE/"
  ln -s /Applications "$DMG_STAGE/Applications"

  echo "==> Creating $DMG_NAME..."
  hdiutil create \
    -volname "$DISPLAY_NAME" \
    -srcfolder "$DMG_STAGE" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

  rm -rf "$DMG_STAGE"
fi

echo "==> Done! Output files:"
ls -lh "$DIST_DIR"

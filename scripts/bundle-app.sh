#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

BUILD_CONFIG="debug"
INSTALL_MODE=false
UNIVERSAL_MODE=false
DIST_MODE=false
APP_VERSION="2.1.0"
BUILD_NUMBER="1"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --release)
      BUILD_CONFIG="release"
      shift
      ;;
    --install)
      BUILD_CONFIG="release"
      INSTALL_MODE=true
      shift
      ;;
    --universal)
      BUILD_CONFIG="release"
      UNIVERSAL_MODE=true
      shift
      ;;
    --dist)
      BUILD_CONFIG="release"
      DIST_MODE=true
      shift
      ;;
    --version)
      APP_VERSION="${2:-}"
      shift 2
      ;;
    --build-number)
      BUILD_NUMBER="${2:-}"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      echo "Usage: $0 [--release] [--install] [--universal] [--dist] [--version X.Y.Z] [--build-number N]" >&2
      exit 1
      ;;
  esac
done

APP_VERSION="${APP_VERSION#v}"
if [[ ! "$APP_VERSION" =~ ^[0-9]+(\.[0-9]+)*(-[0-9A-Za-z.-]+)?$ ]]; then
  echo "[option1] Invalid --version: $APP_VERSION" >&2
  exit 1
fi
if [[ ! "$BUILD_NUMBER" =~ ^[0-9]+$ ]]; then
  echo "[option1] Invalid --build-number: $BUILD_NUMBER" >&2
  exit 1
fi

echo "[option1] Building ($BUILD_CONFIG, universal=$UNIVERSAL_MODE, version=$APP_VERSION build=$BUILD_NUMBER)..."
if [[ "$UNIVERSAL_MODE" == true ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
elif [[ "$BUILD_CONFIG" == "release" ]]; then
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
else
  swift build
  BIN_DIR="$(swift build --show-bin-path)"
fi
BIN_PATH="$BIN_DIR/option1"

if [[ ! -x "$BIN_PATH" ]]; then
  echo "[option1] Built binary not found at $BIN_PATH" >&2
  exit 1
fi

APP_DIR="$ROOT_DIR/.build/option1.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/option1"
chmod +x "$APP_DIR/Contents/MacOS/option1"

ICON_SOURCE="$ROOT_DIR/Resources/AppIcon.icns"
if [[ -f "$ICON_SOURCE" ]]; then
  cp "$ICON_SOURCE" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleExecutable</key>
  <string>option1</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.option1.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>option1</string>
  <key>CFBundleDisplayName</key>
  <string>option1</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${APP_VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${BUILD_NUMBER}</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

echo "[option1] Ad-hoc signing $APP_DIR..."
codesign --force --deep --sign - "$APP_DIR" >/dev/null
plutil -lint "$APP_DIR/Contents/Info.plist"
codesign --verify --deep --strict "$APP_DIR"

if [[ "$INSTALL_MODE" == true ]]; then
  DEST_DIR="$HOME/Applications"
  mkdir -p "$DEST_DIR"
  DEST_APP="$DEST_DIR/option1.app"
  rm -rf "$DEST_APP"
  cp -R "$APP_DIR" "$DEST_APP"
  codesign --force --deep --sign - "$DEST_APP" >/dev/null
  touch "$DEST_APP"
  echo "[option1] Installed to $DEST_APP"
fi

if [[ "$DIST_MODE" == true ]]; then
  DIST_DIR="$ROOT_DIR/.build/dist"
  STAGING_DIR="$ROOT_DIR/.build/dmg-staging"
  rm -rf "$DIST_DIR" "$STAGING_DIR"
  mkdir -p "$DIST_DIR" "$STAGING_DIR"

  ARCH_LABEL="macos-$(uname -m)"
  if [[ "$UNIVERSAL_MODE" == true ]]; then
    ARCH_LABEL="macos-universal"
  fi

  ZIP_NAME="option1-v${APP_VERSION}-${ARCH_LABEL}.zip"
  DMG_NAME="option1-v${APP_VERSION}-${ARCH_LABEL}.dmg"

  echo "[option1] Creating $ZIP_NAME..."
  ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$DIST_DIR/$ZIP_NAME"

  echo "[option1] Creating $DMG_NAME..."
  cp -R "$APP_DIR" "$STAGING_DIR/option1.app"
  ln -s /Applications "$STAGING_DIR/Applications"
  hdiutil create \
    -volname "option1 v${APP_VERSION}" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DIST_DIR/$DMG_NAME" >/dev/null
  rm -rf "$STAGING_DIR"

  (cd "$DIST_DIR" && shasum -a 256 "$ZIP_NAME" "$DMG_NAME" > SHA256SUMS.txt)
  echo "[option1] Release artifacts ready in $DIST_DIR:"
  ls -lh "$DIST_DIR"
else
  echo "[option1] Bundled at $APP_DIR"
fi

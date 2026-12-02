#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

BUILD_CONFIG="debug"
INSTALL_MODE=false

for arg in "$@"; do
  case "$arg" in
    --release)
      BUILD_CONFIG="release"
      ;;
    --install)
      BUILD_CONFIG="release"
      INSTALL_MODE=true
      ;;
    *)
      echo "Unknown option: $arg" >&2
      echo "Usage: $0 [--release] [--install]" >&2
      exit 1
      ;;
  esac
done

echo "[smart1] Building ($BUILD_CONFIG)..."
if [[ "$BUILD_CONFIG" == "release" ]]; then
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
else
  swift build
  BIN_DIR="$(swift build --show-bin-path)"
fi
BIN_PATH="$BIN_DIR/smart1"

if [[ ! -x "$BIN_PATH" ]]; then
  echo "[smart1] Built binary not found at $BIN_PATH" >&2
  exit 1
fi

APP_DIR="$ROOT_DIR/.build/smart1.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/smart1"
chmod +x "$APP_DIR/Contents/MacOS/smart1"

cat > "$APP_DIR/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleExecutable</key>
  <string>smart1</string>
  <key>CFBundleIdentifier</key>
  <string>com.smart1.app</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>smart1</string>
  <key>CFBundleDisplayName</key>
  <string>smart1</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

echo "[smart1] Ad-hoc signing $APP_DIR..."
codesign --force --deep --sign - "$APP_DIR" >/dev/null

if [[ "$INSTALL_MODE" == true ]]; then
  DEST_DIR="$HOME/Applications"
  mkdir -p "$DEST_DIR"
  DEST_APP="$DEST_DIR/smart1.app"
  rm -rf "$DEST_APP"
  cp -R "$APP_DIR" "$DEST_APP"
  codesign --force --deep --sign - "$DEST_APP" >/dev/null
  echo "[smart1] Installed to $DEST_APP"
else
  echo "[smart1] Bundled at $APP_DIR"
fi

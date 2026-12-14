#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="PKbrain"
BUNDLE_NAME="PKbrain"
BUNDLE_ID="io.github.mondary.pkbrain"
MIN_SYSTEM_VERSION="13.0"
BUILD_CHANNEL="dev"
# CalVer lu depuis CHANGELOG.md (source de vérité, convention PK).
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_VERSION="$(sed -nE 's/^##? \[([0-9]+\.[0-9]+\.[0-9]+)\].*/\1/p' "$ROOT_DIR/CHANGELOG.md" | sed -n '1p')"
if [[ -z "$APP_VERSION" ]]; then
  echo "erreur: aucune version CalVer trouvée en tête de CHANGELOG.md" >&2
  exit 1
fi
# Build dev : suffixe -dev + CFBundleVersion epoch pour que Sparkle ordonne
# Dev et Stable entre eux (pattern PKmonitor).
# Version technique alignée sur le feed Dev publié +1 : un build local de test
# n'est pas « en avance » sur le prochain build publié, donc « Rechercher les
# mises à jour » peut réellement proposer le Dev publié dès qu'il existe.
BUILD_VERSION="$(date +%s)"
PUBLISHED_DEV_FEED="${PKBRAIN_DEV_FEED:-https://raw.githubusercontent.com/mondary/PKbrain/main/appcast-dev.xml}"
PUBLISHED_DEV_BUILD="$(curl -fsSL --max-time 8 "$PUBLISHED_DEV_FEED" 2>/dev/null | sed -nE 's#.*<sparkle:version>([0-9]+)</sparkle:version>.*#\1#p' | head -1)"
if [[ -n "$PUBLISHED_DEV_BUILD" && "$PUBLISHED_DEV_BUILD" =~ ^[0-9]+$ ]]; then
  BUILD_VERSION="$((PUBLISHED_DEV_BUILD + 1))"
fi
MARKETING_VERSION="$APP_VERSION-dev.$(date -u +%H%M)"

REPO_ROOT="$ROOT_DIR"
DIST_DIR="$REPO_ROOT/releases"

# SDK : avec CommandLineTools seul, le SDK par défaut (27.x) casse les macros
# SwiftUI (@State) — le plugin SwiftUIMacros est absent du toolchain. Retomber
# sur le dernier SDK 26.x fonctionnel quand il est présent et qu'aucun Xcode
# n'est sélectionné.
SWIFT_BUILD_SDK_ARGS=()
if [[ -z "${SDKROOT:-}" ]] && ! xcode-select -p 2>/dev/null | grep -q "Xcode"; then
  LEGACY_SDK="$(find /Library/Developer/CommandLineTools/SDKs -maxdepth 1 -name 'MacOSX26.*.sdk' 2>/dev/null | sort -V | tail -1)"
  if [[ -n "$LEGACY_SDK" ]]; then
    export SDKROOT="$LEGACY_SDK"
    SWIFT_BUILD_SDK_ARGS=(--sdk "$LEGACY_SDK")
    echo "SDK: utilisation de $SDKROOT (macros SwiftUI incompatibles SDK 27.x)"
  fi
fi
LEGACY_DIST_LINK="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$BUNDLE_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"

if [[ "$MODE" != "--build-only" ]] && pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  /usr/bin/osascript -e "tell application \"$BUNDLE_NAME\" to quit" >/dev/null 2>&1 || true

  for _ in {1..20}; do
    if ! pgrep -x "$APP_NAME" >/dev/null 2>&1; then
      break
    fi
    sleep 0.1
  done

  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
fi

cd "$ROOT_DIR"
# Build release, comme la version publiée : en debug Sparkle est désactivé
# (`#if DEBUG`), donc « Rechercher les mises à jour » ne ferait rien.
swift build -c release ${SWIFT_BUILD_SDK_ARGS[@]+"${SWIFT_BUILD_SDK_ARGS[@]}"}
BUILD_DIR="$(swift build -c release --show-bin-path ${SWIFT_BUILD_SDK_ARGS[@]+"${SWIFT_BUILD_SDK_ARGS[@]}"})"
BUILD_BINARY="$BUILD_DIR/$APP_NAME"

# Keep legacy path for older docs/scripts: dist -> releases.
if [[ -e "$LEGACY_DIST_LINK" && ! -L "$LEGACY_DIST_LINK" ]]; then
  rm -rf "$LEGACY_DIST_LINK"
fi
if [[ ! -L "$LEGACY_DIST_LINK" ]]; then
  ln -s "releases" "$LEGACY_DIST_LINK" || true
fi

mkdir -p "$DIST_DIR"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

find "$BUILD_DIR" -maxdepth 1 -name '*.bundle' -exec cp -R {} "$APP_RESOURCES/" \;

# Journal des versions pour le bouton « Nouveautés » de l'app.
if [[ -f "$ROOT_DIR/CHANGELOG.md" ]]; then
  cp "$ROOT_DIR/CHANGELOG.md" "$APP_RESOURCES/CHANGELOG.md"
fi

# Frameworks dynamiques (Sparkle) : embarquer dans Contents/Frameworks et
# garantir le rpath du binaire (les exécutables SwiftPM ne l'incluent pas).
APP_FRAMEWORKS="$APP_CONTENTS/Frameworks"
mkdir -p "$APP_FRAMEWORKS"
find "$BUILD_DIR" -maxdepth 1 -name '*.framework' -exec cp -R {} "$APP_FRAMEWORKS/" \;
if compgen -G "$APP_FRAMEWORKS/*.framework" > /dev/null; then
  if ! otool -l "$APP_BINARY" | grep -q "path @executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP_BINARY"
  fi
fi

ICON_SOURCE="$REPO_ROOT/submodules/jorts/data/icons/default/hicolor/512.png"
STATUS_ICON_SOURCE="$REPO_ROOT/submodules/jorts/data/icons/default/hicolor/24.png"
ICONSET="$DIST_DIR/PKbrain.iconset"
ICON_FILE="$APP_RESOURCES/PKbrain.icns"
STATUS_ICON_FILE="$APP_RESOURCES/PKbrainStatus.png"
if [[ -f "$ICON_SOURCE" ]] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
  rm -rf "$ICONSET"
  mkdir -p "$ICONSET"
  sips -z 16 16 "$ICON_SOURCE" --out "$ICONSET/icon_16x16.png" >/dev/null
  sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
  sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET/icon_32x32.png" >/dev/null
  sips -z 64 64 "$ICON_SOURCE" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
  sips -z 128 128 "$ICON_SOURCE" --out "$ICONSET/icon_128x128.png" >/dev/null
  sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
  sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET/icon_256x256.png" >/dev/null
  sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
  sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET/icon_512x512.png" >/dev/null
  cp "$ICON_SOURCE" "$ICONSET/icon_512x512@2x.png"
  iconutil -c icns "$ICONSET" -o "$ICON_FILE"
  rm -rf "$ICONSET"
fi

if [[ -f "$STATUS_ICON_SOURCE" ]]; then
  cp "$STATUS_ICON_SOURCE" "$STATUS_ICON_FILE"
fi

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>PKbrain</string>
  <key>CFBundleDisplayName</key>
  <string>PKbrain</string>
  <key>CFBundleShortVersionString</key>
  <string>$MARKETING_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_VERSION</string>
  <key>SUFeedURL</key>
  <string>https://raw.githubusercontent.com/mondary/PKbrain/main/appcast.xml</string>
  <key>SUPublicEDKey</key>
  <string>icuMuO3hYVv4DNnXQlzW+jnI+6LJhdoaTnQV2ztDDjM=</string>
  <key>SUEnableInstallerLauncherService</key>
  <true/>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>$BUNDLE_ID</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>pkbrain</string>
      </array>
    </dict>
  </array>
  <key>CFBundleIconFile</key>
  <string>PKbrain</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSUserActivityTypes</key>
  <array>
    <string>$BUNDLE_ID.newNote</string>
    <string>$BUNDLE_ID.lastNote</string>
    <string>$BUNDLE_ID.notesList</string>
    <string>$BUNDLE_ID.clipboard</string>
  </array>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>PKbrainBuildChannel</key>
  <string>$BUILD_CHANNEL</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

# Signature stable (même logique que package_macos.sh) : conserve les
# autorisations TCC (Enregistrement de l'écran, Accessibilité) entre les builds.
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "$CODESIGN_IDENTITY" ]]; then
  CODESIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(.*\)"/\1/p' | grep -E '^Developer ID Application' | head -1 || true)"
fi
if [[ -z "$CODESIGN_IDENTITY" ]]; then
  CODESIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(.*\)"/\1/p' | grep -E '^Apple Development' | head -1 || true)"
fi
if [[ -z "$CODESIGN_IDENTITY" ]]; then
  CODESIGN_IDENTITY="-"
  echo "Signature: ad-hoc (identité stable introuvable ; TCC sera réinitialisé à chaque build)"
else
  echo "Signature: $CODESIGN_IDENTITY (identité stable, TCC conservé entre les builds)"
fi
codesign --force --deep --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE"
if [[ "${PK_WIDGETS_ENABLED:-0}" == "1" ]]; then
  bash "$ROOT_DIR/scripts/embed_widgets.sh" "$APP_BUNDLE"
fi

# Ensure LaunchServices registers the URL scheme for the freshly built bundle.
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
  "$LSREGISTER" -f "$APP_BUNDLE" >/dev/null 2>&1 || true
fi

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  --build-only)
    echo "Bundle construit sans lancement: $APP_BUNDLE"
    ;;
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--build-only|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac

#!/usr/bin/env bash
set -euo pipefail

APP_NAME="WebexPresenceMenuBar"
DISPLAY_NAME="Webex Presence Menu Bar"
BUNDLE_NAME="${DISPLAY_NAME}.app"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INFO_PLIST="${REPO_ROOT}/Packaging/Info.plist"
ICONSET="${REPO_ROOT}/Packaging/AppIcon.iconset"
ICON_FILE="${REPO_ROOT}/Packaging/AppIcon.icns"
MENU_BAR_ICON="${ICONSET}/icon_32x32.png"
BUILD_CONFIG="release"
BUILD_DIR="${REPO_ROOT}/.build/${BUILD_CONFIG}"
STAGING_DIR="${REPO_ROOT}/.build/app"
APP_BUNDLE="${STAGING_DIR}/${BUNDLE_NAME}"
INSTALL_DIR="/Applications"

if [[ "${1:-}" == "--user" ]]; then
    INSTALL_DIR="${HOME}/Applications"
elif [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    echo "Usage: Scripts/install-app.sh [--user]"
    echo ""
    echo "Builds an unsigned macOS .app bundle and installs it."
    echo ""
    echo "Options:"
    echo "  --user    Install to ~/Applications instead of /Applications."
    exit 0
elif [[ $# -gt 0 ]]; then
    echo "Unknown option: $1" >&2
    echo "Run Scripts/install-app.sh --help for usage." >&2
    exit 1
fi

if [[ ! -f "${INFO_PLIST}" ]]; then
    echo "Missing ${INFO_PLIST}" >&2
    exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
    echo "Swift is required to build this app. Install Xcode or the Xcode Command Line Tools." >&2
    exit 1
fi

if [[ -d "${ICONSET}" ]] && ! command -v iconutil >/dev/null 2>&1; then
    echo "iconutil is required to build AppIcon.icns from ${ICONSET}. Install Xcode or the Xcode Command Line Tools." >&2
    exit 1
fi

cd "${REPO_ROOT}"

echo "Building ${APP_NAME} (${BUILD_CONFIG})..."
swift build -c "${BUILD_CONFIG}"

EXECUTABLE="${BUILD_DIR}/${APP_NAME}"
if [[ ! -x "${EXECUTABLE}" ]]; then
    echo "Expected executable was not found at ${EXECUTABLE}" >&2
    exit 1
fi

if [[ -d "${ICONSET}" ]]; then
    echo "Building app icon from ${ICONSET}..."
    rm -f "${ICON_FILE}"
    iconutil -c icns "${ICONSET}" -o "${ICON_FILE}"
fi

echo "Creating unsigned app bundle..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"
cp "${INFO_PLIST}" "${APP_BUNDLE}/Contents/Info.plist"
cp "${EXECUTABLE}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"
chmod +x "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

if [[ -f "${ICON_FILE}" ]]; then
    cp "${ICON_FILE}" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
else
    echo "No app icon found. Expected ${ICONSET} or ${ICON_FILE}. Continuing without an app icon."
fi

if [[ -f "${MENU_BAR_ICON}" ]]; then
    cp "${MENU_BAR_ICON}" "${APP_BUNDLE}/Contents/Resources/MenuBarIcon.png"
else
    echo "No menu bar icon found. Expected ${MENU_BAR_ICON}. The app will use the built-in fallback symbol."
fi

mkdir -p "${INSTALL_DIR}"
DESTINATION="${INSTALL_DIR}/${BUNDLE_NAME}"

echo "Installing to ${DESTINATION}..."
if [[ -w "${INSTALL_DIR}" ]]; then
    rm -rf "${DESTINATION}"
    cp -R "${APP_BUNDLE}" "${DESTINATION}"
else
    sudo rm -rf "${DESTINATION}"
    sudo cp -R "${APP_BUNDLE}" "${DESTINATION}"
fi

echo "Installed ${DISPLAY_NAME}."
echo "Open it from ${INSTALL_DIR}, Spotlight, or Launchpad."
echo "Because the app is unsigned, macOS may require you to allow it in System Settings > Privacy & Security the first time you open it."

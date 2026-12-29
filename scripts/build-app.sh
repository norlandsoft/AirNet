#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/AirNet.app"

echo "==> 1. 同步 mihomo 内核与 Geo 数据..."
bash "${ROOT_DIR}/scripts/fetch-core.sh"

echo "==> 2. 从 SVG 渲染多尺寸应用图标..."
bash "${ROOT_DIR}/scripts/render-icon.sh"

echo "==> 3. 编译 AirNet 与 AirNetHelper (Release)..."
cd "${ROOT_DIR}"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
echo "产物目录: ${BIN_DIR}"

echo "==> 4. 组装 ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources/core"
mkdir -p "${APP_BUNDLE}/Contents/Resources/helper"
mkdir -p "${APP_BUNDLE}/Contents/Resources/Icons"

cp -f "${ROOT_DIR}/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp -f "${ROOT_DIR}/Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
cp -Rf "${ROOT_DIR}/Resources/Icons/." "${APP_BUNDLE}/Contents/Resources/Icons/"
cp -f "${BIN_DIR}/AirNet" "${APP_BUNDLE}/Contents/MacOS/AirNet"
cp -f "${BIN_DIR}/AirNetHelper" "${APP_BUNDLE}/Contents/Resources/helper/AirNetHelper"
cp -Rf "${ROOT_DIR}/Resources/core/." "${APP_BUNDLE}/Contents/Resources/core/"

chmod +x "${APP_BUNDLE}/Contents/MacOS/AirNet"
chmod +x "${APP_BUNDLE}/Contents/Resources/helper/AirNetHelper"
chmod +x "${APP_BUNDLE}/Contents/Resources/core/mihomo"

# Ad-hoc codesign so macOS Gatekeeper / local launch runs smoothly
codesign --force --deep --sign - "${APP_BUNDLE}" >/dev/null 2>&1 || true

echo "==> 打包完成: ${APP_BUNDLE}"
echo "运行方式: open \"${APP_BUNDLE}\""
echo "如需安装到应用程序目录: cp -R \"${APP_BUNDLE}\" /Applications/"

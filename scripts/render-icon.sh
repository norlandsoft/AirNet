#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ICON_DIR="${ROOT_DIR}/Resources/Icons"
APP_SVG="${ICON_DIR}/AppIcon.svg"
MENUBAR_SVG="${ICON_DIR}/MenuBarIcon.svg"
ICONSET_DIR="${ROOT_DIR}/build/AppIcon.iconset"
ICNS_OUT="${ROOT_DIR}/Resources/AppIcon.icns"

if [[ ! -f "${APP_SVG}" ]]; then
    echo "错误：未找到 ${APP_SVG}" >&2
    exit 1
fi

RESVG_BIN="$(command -v resvg || echo /opt/homebrew/bin/resvg)"
if [[ ! -x "${RESVG_BIN}" ]]; then
    echo "错误：未找到 resvg，请先运行 brew install resvg" >&2
    exit 1
fi

echo "==> 从 SVG 渲染多尺寸 macOS AppIcon..."
rm -rf "${ICONSET_DIR}"
mkdir -p "${ICONSET_DIR}"

# Required macOS iconset dimensions (1x and 2x)
declare -a SIZES=(
    "16:icon_16x16.png"
    "32:icon_16x16@2x.png"
    "32:icon_32x32.png"
    "64:icon_32x32@2x.png"
    "128:icon_128x128.png"
    "256:icon_128x128@2x.png"
    "256:icon_256x256.png"
    "512:icon_256x256@2x.png"
    "512:icon_512x512.png"
    "1024:icon_512x512@2x.png"
)

for entry in "${SIZES[@]}"; do
    px="${entry%%:*}"
    name="${entry##*:}"
    "${RESVG_BIN}" --width "${px}" --height "${px}" "${APP_SVG}" "${ICONSET_DIR}/${name}"
done

iconutil -c icns "${ICONSET_DIR}" -o "${ICNS_OUT}"
echo "已生成 ${ICNS_OUT}"

# Render crisp in-app PNG assets (used by SwiftUI header and MenuBarExtra)
"${RESVG_BIN}" --width 256 --height 256 "${APP_SVG}" "${ICON_DIR}/AppIcon-256.png"
if [[ -f "${MENUBAR_SVG}" ]]; then
    "${RESVG_BIN}" --width 18 --height 18 "${MENUBAR_SVG}" "${ICON_DIR}/MenuBarIcon.png"
    "${RESVG_BIN}" --width 36 --height 36 "${MENUBAR_SVG}" "${ICON_DIR}/MenuBarIcon@2x.png"
    echo "已生成菜单栏模板图标 MenuBarIcon.png / MenuBarIcon@2x.png"
fi

echo "==> 图标渲染完成"

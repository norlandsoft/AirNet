#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CORE_DIR="${ROOT_DIR}/Resources/core"
mkdir -p "${CORE_DIR}"

echo "==> 准备 mihomo 内核与 Geo 数据..."

# 1. Locate mihomo binary
if [[ -x "/opt/homebrew/bin/mihomo" ]]; then
    cp -f "/opt/homebrew/bin/mihomo" "${CORE_DIR}/mihomo"
    echo "已从 Homebrew 复制 mihomo"
elif [[ -x "/Applications/Clash Verge.app/Contents/MacOS/verge-mihomo" ]]; then
    cp -f "/Applications/Clash Verge.app/Contents/MacOS/verge-mihomo" "${CORE_DIR}/mihomo"
    echo "已从本机 Clash Verge 复制 mihomo 内核"
else
    echo "错误：未找到本机 mihomo，请先运行 brew install mihomo" >&2
    exit 1
fi
chmod +x "${CORE_DIR}/mihomo"
"${CORE_DIR}/mihomo" -v

# 2. Copy GeoIP / GeoSite / MMDB databases if available locally
GEO_SRC="/Applications/Clash Verge.app/Contents/Resources/resources"
for asset in Country.mmdb geoip.dat geosite.dat ASN.mmdb; do
    if [[ -f "${GEO_SRC}/${asset}" ]]; then
        cp -f "${GEO_SRC}/${asset}" "${CORE_DIR}/${asset}"
        echo "已同步 ${asset}"
    fi
done

echo "==> 内核准备完成：${CORE_DIR}"

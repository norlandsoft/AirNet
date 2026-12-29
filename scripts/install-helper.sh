#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
HELPER_BIN="${ROOT_DIR}/build/AirNet.app/Contents/Resources/helper/AirNetHelper"
if [[ ! -x "${HELPER_BIN}" ]]; then
    HELPER_BIN="${ROOT_DIR}/.build/release/AirNetHelper"
fi

if [[ ! -x "${HELPER_BIN}" ]]; then
    echo "错误：未找到编译后的 AirNetHelper，请先运行 bash scripts/build-app.sh" >&2
    exit 1
fi

PLIST_PATH="/Library/LaunchDaemons/com.airnet.helper.plist"
INSTALLED_BIN="/Library/PrivilegedHelperTools/airnet-helper"

echo "==> 安装 AirNetHelper 特权服务（需要管理员密码）..."
sudo mkdir -p /Library/PrivilegedHelperTools
sudo launchctl bootout system/com.airnet.helper 2>/dev/null || true
sudo cp -f "${HELPER_BIN}" "${INSTALLED_BIN}"
sudo chown root:wheel "${INSTALLED_BIN}"
sudo chmod 755 "${INSTALLED_BIN}"

sudo tee "${PLIST_PATH}" >/dev/null <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.airnet.helper</string>
    <key>ProgramArguments</key>
    <array>
        <string>/Library/PrivilegedHelperTools/airnet-helper</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>/var/log/airnet-helper.log</string>
    <key>StandardErrorPath</key>
    <string>/var/log/airnet-helper.log</string>
</dict>
</plist>
EOF

sudo chown root:wheel "${PLIST_PATH}"
sudo chmod 644 "${PLIST_PATH}"
sudo launchctl bootstrap system "${PLIST_PATH}"
sudo launchctl kickstart -k system/com.airnet.helper

echo "==> AirNetHelper 安装完成，Socket: /var/run/airnet-helper.sock"

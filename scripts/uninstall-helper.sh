#!/usr/bin/env bash
set -euo pipefail

echo "==> 卸载 AirNetHelper 特权服务..."
sudo launchctl bootout system/com.airnet.helper 2>/dev/null || true
sudo rm -f /Library/LaunchDaemons/com.airnet.helper.plist
sudo rm -f /Library/PrivilegedHelperTools/airnet-helper
sudo rm -f /var/run/airnet-helper.sock
echo "==> 已卸载 AirNetHelper"

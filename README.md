# AirNet

专为 macOS 打造的原生代理客户端（Swift + SwiftUI + mihomo 内核），重点解决 Clash Verge 白名单难配、可视化分流规则缺失与设置繁琐的问题。

## 核心特性

- **白名单一等公民**：独立的「直连白名单 / 强制代理 / 屏蔽黑名单」清单，直接粘贴网址、域名、IP/网段或应用进程名，回车即生效，零 YAML 语法。
- **可视化规则分流**：
  - 个人规则与机场订阅完全隔离，自动置顶（最高优先级），更新订阅绝不覆盖。
  - 支持原生拖拽排序调整优先级、单条启停开关、表单化新建与编辑。
  - 订阅自带规则支持搜索与一键「覆写到我的规则」。
  - 内置「分流命中测试器」，输入任意网址/域名立即定位命中规则与出口。
- **实时连接一键改分流**：看到任何走错线路的连接，直接点「直连 / 代理 / 屏蔽」写入白名单、热重载内核并立即重连。
- **完整 TUN 虚拟网卡模式**：内置轻量特权守护进程 `AirNetHelper`（LaunchDaemon），在 App 内一键授权安装一次，即可免密开关 TUN 模式，并支持自动接管/还原 macOS DNS 防止断网。
- **原生菜单栏控制**：实时网速、一键开关系统代理/TUN、快捷切节点，以及「把剪贴板网址一键加入直连白名单」。

## 构建与运行

```bash
cd /opt/AirNet

# 运行核心单元测试
swift test

# 编译 Release 并组装原生 AirNet.app（内置 mihomo 与 AirNetHelper）
bash scripts/build-app.sh

# 启动应用
open /opt/AirNet/build/AirNet.app
```

## TUN 特权服务管理

- 推荐在 `AirNet` 界面内（概览页或「偏好设置」）点击 **「一键安装特权服务」** 完成一次管理员授权。
- 也可在终端手动安装/卸载：
  - 安装：`bash /opt/AirNet/scripts/install-helper.sh`
  - 卸载：`bash /opt/AirNet/scripts/uninstall-helper.sh`

## 本地数据目录

- 配置、白名单与订阅存储于：`~/Library/Application Support/AirNet/`
- 合成后的内核配置：`~/Library/Application Support/AirNet/runtime/config.yaml`
- 内核运行日志：`~/Library/Application Support/AirNet/logs/mihomo.log`

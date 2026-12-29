<p align="center">
  <img src="Resources/Icons/AppIcon.svg" width="128" height="128" alt="AirNet Icon" />
</p>

<h1 align="center">AirNet</h1>

<p align="center">
  专为 macOS 打造的原生代理客户端（Swift + SwiftUI + mihomo 内核）<br/>
  <strong>零 YAML 白名单 · 可视化规则分流 · 免密 TUN 虚拟网卡 · 状态栏常驻</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B%20(Apple%20Silicon%20%2F%20Intel)-blue?style=flat-square" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-6.0%20%7C%20SwiftUI-orange?style=flat-square" alt="SwiftUI" />
  <img src="https://img.shields.io/badge/core-mihomo%20(Clash.Meta)-0EA5E9?style=flat-square" alt="mihomo" />
  <img src="https://img.shields.io/badge/license-Apache--2.0-green?style=flat-square" alt="Apache-2.0" />
</p>

---

## 为什么做 AirNet？

常见的跨平台 Clash 客户端（如 Clash Verge 等）在 macOS 上存在几个典型痛点：
- **加白名单太麻烦**：规则页只能只读查看，想放行一个域名得去写 YAML Merge / Script。
- **分流规则难管理**：无法拖拽调整优先级，也难以排查某个网站究竟命中了哪条规则。
- **界面与交互不够原生**：WebView 外壳内存占用高，设置项杂乱。

**AirNet** 直接复用成熟的开源代理内核 **mihomo（Clash.Meta）**（100% 兼容现有机场订阅），用纯原生 **Swift + SwiftUI** 重写整个控制面与交互体验：

| 痛点场景 | 传统 Clash 客户端 | AirNet 的解法 |
| :--- | :--- | :--- |
| 添加直连白名单 | 找覆写配置 → 手写 `DOMAIN-SUFFIX,xxx,DIRECT` | **白名单一等公民**：粘贴网址/域名/IP/应用名，回车即生效 |
| 规则优先级调整 | 手动编辑 YAML 文本行顺序 | **可视化规则列表**：原生拖拽排序、单条开关、表单编辑 |
| 更新订阅丢规则 | 容易被机场配置覆盖或合并报错 | **个人规则与订阅彻底隔离**：自动置顶合并，更新订阅绝不覆盖 |
| 排查走错线路 | 翻日志或猜规则 | **内置分流命中测试器** + **实时连接一键「直连 / 代理 / 屏蔽」** |
| TUN 模式提权 | 手动敲 sudo 或配置复杂 | **内置轻量 LaunchDaemon (`AirNetHelper`)**：App 内授权一次，后续免密开关 |
| 日常后台常驻 | 关窗口仍占 Dock 或体验割裂 | **右上角状态栏常驻**：关闭主窗口自动从 Dock 移除，点击状态栏随时唤出 |

---

## 核心特性

### 1. 白名单与黑白名单管理（零 YAML）
- 独立的 **直连白名单（DIRECT）** / **强制代理** / **广告屏蔽（REJECT）** 三栏清单。
- 支持直接粘贴完整 URL（自动提取域名与主域名）、通配符域名（`*.example.com`）、IPv4/IPv6 网段、应用进程名（如 `Safari`、`curl`、`WeChat`）或原始 Clash 规则行，并实时预览解析结果。
- 支持批量多行导入、单条临时启停开关、备注、搜索以及一键切换去向。

### 2. 可视化规则分流与命中测试器
- **个人规则自动置顶**：每次变更都会通过 `Yams` 无损合成最终配置，并将启用的个人规则排在机场订阅规则之前；自动适配不同机场的默认策略组名称（如 `PROXY`、`🚀 节点选择` 等）。
- **拖拽排序 & 订阅规则覆写**：个人规则支持直接拖拽调优先级；订阅自带规则支持检索，并可一键生成高优先级覆写规则加入「我的规则」。
- **内置分流命中测试器**：输入任意网址、域名、IP 或 `process:应用名`，立即定位命中的规则行号、来源（我的规则 / 订阅规则）与最终出口。

### 3. 实时连接一键改分流
- 实时查看当前所有经过内核的连接（目标主机、进程、命中规则、上下行流量）。
- 发现任何网站或应用走错线路，点击该行右侧的 **直连 / 代理 / 屏蔽**，自动写入白名单、热重载内核并立即断开旧连接按新规则重连。

### 4. 完整 TUN 虚拟网卡模式（免密 + 防断网）
- 配套纯 Swift 编写的特权守护进程 `AirNetHelper`（安装为 macOS `LaunchDaemon`，仅监听 `/var/run/airnet-helper.sock`，对内核路径与 DNS 参数执行严格白名单校验）。
- 在 App 的「概览」或「偏好设置」中点击 **一键安装特权服务** 完成一次系统密码授权后，即可免密自由开关 TUN 模式（支持 `Mixed` / `System` / `gVisor` 协议栈）。
- **自动 DNS 接管与防断网还原**：开启 TUN 时自动备份并设置 DNS 以确保 Fake-IP 劫持生效；关闭 TUN 或退出 AirNet 时自动还原系统代理与原始 DNS，防止断网。

### 5. 右上角状态栏常驻 & Dock 自动隐藏
- 启动后在 macOS 屏幕右上角状态栏显示 AirNet 专属单色模板图标（自动适配浅色/深色菜单栏，内核停止时自动变暗提示）。
- **关闭主窗口后自动从 Dock（程序坞）移除图标**，内核与状态栏菜单继续在后台静默运行；点击状态栏图标 → **打开主界面** 时重新在 Dock 显示并置顶窗口。
- 菜单栏内支持实时网速、一键开关系统代理/TUN、切换分流模式、快速切换主分组节点，以及 **「将剪贴板网址/域名加入直连白名单」**。

---

## 系统架构

```text
┌────────────────────────────────────────────────────────────────────┐
│                        AirNet.app (SwiftUI)                        │
│  主窗口（白名单 / 规则分流 / 节点 / 实时连接 / 订阅 / 设置）         │
│  右上角状态栏 MenuBarExtra（关闭主窗口自动切 .accessory 移出 Dock）  │
└───────────────────────────────┬────────────────────────────────────┘
                                │
┌───────────────────────────────▼────────────────────────────────────┐
│                     AirNetCore (Swift Library)                     │
│  RuleInputParser · ConfigComposer (Yams) · RuleMatcher             │
│  MihomoClient (REST/WS) · SubscriptionFetcher · SystemProxyManager │
└───────────────┬─────────────────────────────────┬──────────────────┘
                │ 普通模式（系统代理）              │ TUN 模式（Unix Socket IPC）
                ▼                                 ▼
       mihomo (当前用户)                 AirNetHelper (root LaunchDaemon)
                                                  │
                                                  ▼
                                        mihomo (root + utun + Fake-IP)
```

---

## 快速开始

### 环境要求
- **macOS 14.0+**（推荐 Apple Silicon）
- **Xcode / Swift 6+**
- **resvg**（用于从 SVG 渲染多尺寸 `.icns` 图标：`brew install resvg`）
- **mihomo** 内核（脚本会自动从本机 Homebrew 或已有 Clash Verge 同步；也可先 `brew install mihomo`）

### 一键构建与安装

```bash
git clone https://github.com/norlandsoft/AirNet.git /opt/AirNet
cd /opt/AirNet

# 编译 Release 版本、自动渲染 SVG 图标并打包原生 AirNet.app
bash scripts/build-app.sh

# 启动 AirNet
open /opt/AirNet/build/AirNet.app

# （可选）安装到「应用程序」目录
cp -R /opt/AirNet/build/AirNet.app /Applications/
```

### 首次使用建议
1. 若本机正在运行其他代理软件（如 Clash Verge），建议先退出以免系统代理或 TUN 路由冲突。
2. 打开 AirNet 后，先在 **「订阅配置」** 添加机场订阅链接或导入本地 `.yaml` 配置文件（默认本地端口 `7890`，控制端口 `19090`）。
3. 如需开启 TUN 模式，在 **「概览」** 或 **「偏好设置」** 点击 **「一键安装特权服务」**（仅需输入一次管理员密码）。
4. 日常配置完成后可直接关闭主窗口，AirNet 会自动从 Dock 隐藏并常驻屏幕右上角状态栏。

---

## TUN 特权服务手动管理

除在 App 界面内一键安装/卸载外，也可通过终端脚本操作：

```bash
# 安装 LaunchDaemon (/Library/LaunchDaemons/com.airnet.helper.plist)
bash /opt/AirNet/scripts/install-helper.sh

# 彻底卸载特权服务并清理 Socket
bash /opt/AirNet/scripts/uninstall-helper.sh
```

---

## 图标定制（SVG 驱动）

AirNet 的应用图标与状态栏图标均采用矢量 SVG 维护，方便随时调整配色或导出任意尺寸：

- 主应用图标源文件：`Resources/Icons/AppIcon.svg`（1024×1024）
- 状态栏模板图标源文件：`Resources/Icons/MenuBarIcon.svg`（32×32 单色矢量）

修改 SVG 后执行以下命令即可重新生成全套多分辨率 `AppIcon.icns`（16px–1024px）与菜单栏 PNG：

```bash
bash /opt/AirNet/scripts/render-icon.sh
bash /opt/AirNet/scripts/build-app.sh
```

---

## 项目目录与本地数据

### 仓库结构
```text
AirNet/
├── Package.swift                 # SwiftPM 工程定义（AirNetCore / AirNetHelper / AirNet）
├── Resources/
│   ├── Info.plist                # macOS 应用包元信息
│   ├── AppIcon.icns              # 由 SVG 自动生成的多尺寸图标包
│   └── Icons/                    # AppIcon.svg / MenuBarIcon.svg 及渲染图
├── Sources/
│   ├── AirNetCore/               # 模型、规则引擎、YAML 合并器、API 客户端、系统代理与 IPC
│   ├── AirNetHelper/             # 特权 LaunchDaemon 守护进程（支撑免密 TUN 模式）
│   └── AirNet/                   # 原生 SwiftUI 主界面与右上角状态栏 UI
├── Tests/AirNetCoreTests/        # 单元测试（含真实 mihomo -t 配置校验）
└── scripts/
    ├── fetch-core.sh             # 同步 mihomo 内核与 GeoIP/GeoSite 数据库
    ├── render-icon.sh            # 从 SVG 生成全尺寸 .icns 与状态栏图标
    ├── build-app.sh              # Release 编译、组装并签名 AirNet.app
    ├── install-helper.sh         # 手动安装特权服务
    └── uninstall-helper.sh       # 手动卸载特权服务
```

### 运行时本地数据目录
- 配置文件、白名单与订阅索引：`~/Library/Application Support/AirNet/`
- 合成后的内核运行配置：`~/Library/Application Support/AirNet/runtime/config.yaml`
- 内核运行日志：`~/Library/Application Support/AirNet/logs/mihomo.log`
- 特权服务日志：`/var/log/airnet-helper.log`

---

## 开发与测试

```bash
cd /opt/AirNet

# 运行全部单元测试（包含规则解析、YAML 合并、分流命中测试及 mihomo -t 实测）
swift test

# Debug 构建
swift build
```

---

## 开源协议

本项目基于 [Apache License 2.0](LICENSE) 开源。

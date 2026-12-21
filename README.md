<div align="center">

<img src="assets/app-icon.png" alt="A股量能 AStockVolume macOS App Icon" width="112" height="112" />

# A股量能 · AStockVolume

**极简原生 macOS 状态栏 A股实时成交额监控工具**  
*A lightweight native macOS menu bar app for China A-share market turnover, YoY intraday comparison & full-day volume forecasting — crafted with SwiftUI & Liquid Glass.*

[![Release](https://img.shields.io/github/v/release/doom40k/stock-bar?style=flat-square&color=e63f38&label=Release)](https://github.com/doom40k/stock-bar/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/doom40k/stock-bar/total?style=flat-square&color=0fad5e&label=Downloads)](https://github.com/doom40k/stock-bar/releases)
[![Build](https://img.shields.io/github/actions/workflow/status/doom40k/stock-bar/build-macos.yml?style=flat-square&label=CI)](https://github.com/doom40k/stock-bar/actions)
[![Platform](https://img.shields.io/badge/macOS-13.0%2B%20(Apple%20Silicon%20%26%20Intel)-1c1c1e?style=flat-square&logo=apple)](https://github.com/doom40k/stock-bar/releases/latest)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20Charts-F05138?style=flat-square&logo=swift&logoColor=white)](Package.swift)
[![License](https://img.shields.io/github/license/doom40k/stock-bar?style=flat-square&color=blue)](LICENSE)

[**下载最新版本 (.dmg / .zip)**](https://github.com/doom40k/stock-bar/releases/latest) · [功能亮点](#功能亮点) · [计算口径](#数据来源与计算口径) · [安装说明](#安装与使用) · [本地构建](#本地构建与打包) · [常见问题](#常见问题-faq)

</div>

---

## 简介

**A股量能（AStockVolume）** 是一款开源、免费、免登录的原生 **macOS 菜单栏（Menu Bar / 状态栏）应用**。它常驻于桌面顶部状态栏（不占用 Dock 图标），点击一枚极简趋势图标即可展开 **Liquid Glass 液态玻璃** 下拉面板，一眼掌握：

- **沪深两市实时总成交额**（全市场口径：上证指数 + 深证综指）
- **较上一交易日同期放量 / 缩量多少**（金额与涨跌百分比，精准修正当前未走完分钟）
- **今日全天预计成交额**（双模型实时外推：昨日节奏法 + 近 4 日平均分时占比法）
- **今日 vs 昨日分时累计成交额对比折线图**（支持鼠标悬停查看任意分钟差值）
- **沪市 / 深市独立点位、涨跌幅及成交额明细**

> **关键词 / Topics**：A股成交额、A股量能监控、沪深两市成交额、放量缩量对比、预计全天成交额、macOS 状态栏应用、Menu Bar App、SwiftUI、Swift Charts、Liquid Glass 毛玻璃、macOS Tahoe、免费开源看盘工具。

---

## 功能亮点

- **原生 Liquid Glass 液态玻璃质感**：在 macOS 26+ 上启用系统原生 `GlassEffectContainer` 与 `.glassEffect`，结合 behind-window 真透底毛玻璃与 `26pt` 同心连续大圆角；macOS 13–15 自动平稳降级为 `.ultraThinMaterial` 高光玻璃。
- **极简克制，不打扰工作**：顶部状态栏仅显示一枚单色趋势图标，弹窗采用 A 股红涨绿跌（放量红 / 缩量绿）语义色，无广告、无弹窗推送、无账号登录。
- **秒级进度对齐，盘中对比更准**：当处于交易分钟中间（例如 `10:19:30`）时，自动按当前秒数对上一交易日对应分钟做线性插值，避免因分钟未走完导致的“虚假缩量”。
- **双口径全天成交预测**：同时展示「按昨日同比例节奏外推」与「按近 4 个完整交易日平均分时占比曲线」两种预估结果，减少单一交易日异动带来的偏差。
- **可交互分时对比图**：基于原生 Swift Charts 绘制今日实线（渐变面积）与昨日虚线，鼠标移动即可实时查看该分钟的今日成交额、昨日成交额与差值。
- **智能交易时段轮询**：A 股盘中每 15 秒自动静默刷新；午休、收盘及周末自动停止高频轮询，极低内存与电量占用。

---

## 安装与使用

### 方式一：直接下载安装包（推荐）

前往 [GitHub Releases](https://github.com/doom40k/stock-bar/releases/latest) 下载最新的 **Universal（Apple Silicon + Intel 通用版）** 安装包：

- **`AStockVolume-x.x.x-universal.dmg`**：双击打开，将 `AStockVolume.app` 拖入 `Applications`（应用程序）文件夹即可。
- **`AStockVolume-x.x.x-universal.zip`**：解压后将 `AStockVolume.app` 移至 `Applications` 文件夹。

> **首次打开提示**：由于个人开源项目未购买 Apple Developer 公证证书，首次启动如遇「无法打开，因为无法验证开发者」提示，请执行以下任一操作：
> 1. 打开 **系统设置 → 隐私与安全性**，在安全性区域点击 **“仍要打开”**；
> 2. 或在终端执行一行命令移除隔离属性：
>    ```bash
>    xattr -cr /Applications/AStockVolume.app
>    ```

### 系统要求

- macOS 13.0 Ventura 及以上（推荐 macOS 26 Tahoe+ 以体验完整原生 Liquid Glass 效果）
- 支持 Apple Silicon（M1 / M2 / M3 / M4）与 Intel Mac（Universal 二进制）

---

## 数据来源与计算口径

应用直接请求公开行情接口，**不经过任何第三方中转服务器，不收集任何用户数据**。

| 市场 | 指数代码 | 说明 |
| :--- | :--- | :--- |
| 沪市全市场 | `sh000001` | 上证综合指数（覆盖上交所全部股票成交额） |
| 深市全市场 | `sz399106` | 深证综合指数（覆盖深交所全部股票成交额，**非**仅 500 只样本股的 `399001`） |

### 核心计算公式

设截至当前对齐时刻 $t$，沪深两市当日累计成交额为 $V_{\text{today}}(t)$，上一交易日同期累计成交额为 $V_{\text{prev}}(t)$，上一交易日全天总成交额为 $V_{\text{prev, full}}$：

1. **较昨日同期增减（放量 / 缩量）**：
   $$\Delta V = V_{\text{today}}(t) - V_{\text{prev}}(t), \quad \text{幅度} = \frac{\Delta V}{V_{\text{prev}}(t)} \times 100\%$$

2. **预计全天 · 昨日节奏外推法**：
   $$\hat{V}_{\text{prev}} = V_{\text{prev, full}} \times \frac{V_{\text{today}}(t)}{V_{\text{prev}}(t)}$$

3. **预计全天 · 近 $N$ 日平均分时占比法**（默认取最近 4 个完整交易日）：
   $$\bar{W}(t) = \frac{1}{N}\sum_{i=1}^{N} \frac{V_{i}(t)}{V_{i, \text{full}}}, \quad \hat{V}_{\text{avg}} = \frac{V_{\text{today}}(t)}{\bar{W}(t)}$$

> **免责声明**：公开行情数据可能存在轻微延迟，本应用仅用于个人学习、研究与盘面参考，不构成任何投资建议。

---

## 本地构建与打包

开发环境要求：macOS 13.0+，Xcode 或 Xcode Command Line Tools（Swift 5.9+）。

```bash
# 克隆仓库
git clone https://github.com/doom40k/stock-bar.git
cd stock-bar

# 运行单元测试（需完整 Xcode）
swift test

# 本地调试运行
swift run

# 打包当前架构（输出在 dist/ 目录）
bash scripts/package.sh --version 1.0.0 --arch arm64

# 打包 Universal 通用架构（Apple Silicon + Intel）
bash scripts/package.sh --version 1.0.0 --arch universal
```

## GitHub Actions 自动打包与发布

项目内置 [.github/workflows/build-macos.yml](.github/workflows/build-macos.yml)，运行于 `macos-26` Runner：

1. **Push 到 `main` 或发起 PR**：自动执行 `swift test`，打包 Universal `.dmg` 与 `.zip` 并上传至 Workflow Artifacts。
2. **Push 版本标签（如 `v1.0.0`）**：自动构建并发布 GitHub Release，附带可直接下载的安装包与自动生成的 Release Notes。
3. **手动触发**：在仓库 `Actions` → `Build & Release macOS App` → `Run workflow` 中自定义版本号与目标架构。

---

## 常见问题 (FAQ)

<details>
<summary><b>为什么使用深证综指（399106）而不是深证成指（399001）？</b></summary>

`399001` 深证成指仅统计 500 只样本股的成交额；而 `399106` 深证综指才是深交所全市场综合指数，其成交额与上证综指（`000001`）相加才准确对应沪深两市全市场成交额。
</details>

<details>
<summary><b>为什么盘中显示的“预计全天”会比简单线性外推更准？</b></summary>

A 股成交量具有显著的日内 **U 型分布**（早盘开盘与尾盘半小时成交密集、盘中相对清淡）。直接用 `当前成交额 / 已开盘分钟数 × 240` 在早盘往往会严重高估，本应用基于历史同分钟真实累计占比与昨日节奏进行预测，贴近主流看盘软件口径。
</details>

<details>
<summary><b>应用占用系统资源多吗？</b></summary>

非常轻量。纯原生 SwiftUI / AppKit 构建，安装包约 1 MB 左右，且非交易时段自动暂停高频轮询，几乎不消耗 CPU 与电量。
</details>

<details>
<summary><b>是否包含北交所成交额？</b></summary>

当前版本聚焦最核心且口径最精准的**沪深两市全市场**。北证 50（`899050`）仅包含北交所 50 只样本股，后续版本计划提供可选的北交所/全市场扩展口径。
</details>

---

## 项目结构

```text
AStockVolume/
├── Sources/AStockVolume/
│   ├── AStockVolumeApp.swift          # MenuBarExtra 入口
│   ├── Models/MarketModels.swift      # 数据模型与金额格式化
│   ├── Services/MarketDataService.swift # 腾讯 5 日分时拉取、对齐与预测算法
│   ├── ViewModels/MarketViewModel.swift # 交易时段智能轮询
│   └── Views/
│       ├── LiquidGlassStyles.swift    # 原生 Liquid Glass 与窗口大圆角
│       ├── PopoverContentView.swift   # 主弹窗界面
│       └── IntradayChartView.swift    # 分时累计对比折线图
├── Tests/AStockVolumeTests/           # 核心计算单元测试
├── Resources/Info.plist               # 应用元信息（LSUIElement=true）
├── scripts/
│   ├── make_icon.swift                # 多分辨率 .icns 图标生成器
│   └── package.sh                     # .app / .zip / .dmg 打包脚本
└── .github/workflows/build-macos.yml  # GitHub Actions CI/CD 工作流
```

## License

本项目基于 [MIT License](LICENSE) 开源，欢迎 Star、Issue 与 Pull Request。

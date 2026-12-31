# ClipShot

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![零系统权限](https://img.shields.io/badge/权限-零隐私权限-22c55e)](#为什么做-clipshot)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

专为 macOS 打造的**零系统隐私权限**原生开源截图编辑器——无需录屏权限、无需辅助功能权限、无需管理员密码。

继续使用 macOS 系统自带截图（`⌘⌃⇧4` 或 `⌘⇧5` 存至剪贴板），ClipShot 监听到新图片后在屏幕角落弹出 CleanShot X 同款**悬浮卡片**，点击即可标注、打码、聚光灯、裁切、置顶贴图或按 `1x/2x` 倍率导出复制。

[English](README.md)

---

## 界面预览

### 编辑器（macOS 26 Tahoe Liquid Glass 风格）

![ClipShot 编辑器预览](docs/images/editor-preview.png)

### 标注与打码效果

![ClipShot 全工具渲染效果](docs/images/annotations-showcase.png)

### 偏好设置（侧边栏与交互式四角选择器）

| 通用 | 悬浮卡片位置选择器 |
| :---: | :---: |
| ![ClipShot 偏好设置 - 通用](docs/images/preferences-preview.png) | ![ClipShot 偏好设置 - 悬浮卡片](docs/images/preferences-overlay.png) |

---

## 为什么做 ClipShot？

在没有 admin 权限的公司电脑上，第三方截图软件无法获得「录屏与系统音频录制」权限。ClipShot 将**截图**（交给系统自带工具）与**编辑**（交给纯本地编辑器）彻底解耦：

- **零隐私权限**：不引入也不调用 `ScreenCaptureKit`、`CGWindowListCreateImage`、`CGEvent.tapCreate`、`AXIsProcessTrusted`，可直接安装到 `~/Applications` 运行。
- **macOS 26 Tahoe 现代化设计**：适配 Liquid Glass 通透材质（`#available(macOS 26.0, *)` `.glassEffect`，macOS 14–15 自动降级为 `.ultraThinMaterial`），搭配定制午夜蓝玻璃 Squircle 应用图标与专属菜单栏矢量模板图标（清晰区分监听/暂停态）。
- **智能剪贴板监听**：精准识别系统截图（纯 `PNG`/`TIFF`），自动忽略文字、访达文件复制（`public.file-url`）、带 `HTML/URL` 的网页图片复制（可在设置中切换）、临时剪贴板标记，以及 ClipShot 自己写回剪贴板的结果；设置页提供直观的过滤规则芯片。
- **可选截图文件夹监听**：支持通过 `DispatchSource` 额外监听指定目录（如 `~/Pictures/Screenshots`）。
- **角落悬浮卡片（Quick Access）**：不抢焦点、可堆叠显示（`16:10` 友好比例不裁切标题栏），底部带自动消失倒计时细进度条（悬停自动暂停并高亮）；支持同时写入 `public.file-url` 与 `public.png`，直接拖拽发送到微信 / 飞书 / Slack / Notion / Finder，并提供编辑、保存、置顶（Pin）、关闭按钮。
- **Pin 贴图窗**：无边框置顶浮窗，支持滚轮缩放（25%–400%）、悬浮玻璃工具栏、透明度滑块与居中百分比指示、复制对勾反馈、双击返回编辑、右键菜单与 `Esc` 关闭。
- **CleanShot X 风格矢量编辑器**：
  - 一体化透明工具栏 + **悬浮玻璃属性胶囊条**（悬停放大色环、粗细线条指示器、打码样式与强度、填充、文字字号与底色、步骤序号重置、裁切控制）+ **右下角悬浮玻璃缩放条**。
  - 选择/移动/缩放（含实时悬停轮廓与多向缩放光标）、箭头、矩形（空心/填充）、椭圆（空心/填充）、直线、平滑画笔、正片叠底荧光笔、行内文字编辑（`NSAttributedString` 精确选框）、隐私打码（马赛克 / 高斯模糊 / 纯色遮挡）、步骤序号气泡（`1, 2, 3…`）、`evenOdd` 聚光灯压暗、三分线裁切。
  - 顺滑画布交互：双指捏合缩放、`⌘`+滚轮锚点缩放、`Space`+拖拽平移、方向键像素微调（`1px` / `10px`）、透明 PNG 棋盘格底纹与完整撤销 / 重做（`⌘Z` / `⌘⇧Z`）。
  - **记住上次编辑配置**：实时持久化工具（临时的裁切不覆盖）、颜色、线条粗细、打码样式与强度、形状填充、文字字号与背景、聚光灯暗度、导出倍率（`1x`/`2x`）及格式（`PNG`/`JPG`），重启应用后自动恢复，并支持一键**重置已记住的编辑选项**；选中已有标注仅临时同步工具栏，不污染默认配置。
  - **Retina 导出控制**：一键切换 `1x`（72 DPI）/ `2x`（144 DPI）以及 `PNG` / `JPG`，实时显示输出像素尺寸。
  - **高频零摩擦收尾**：按 `⌘C` / `⌘↵` 复制并自动关闭编辑窗口、收起对应角落卡片（关闭「复制后自动关闭」时弹出居中 `Copied` HUD 提示）；也支持 `⌘S` 保存与拖拽手柄直接拖出编辑后图片。
- **现代侧边栏偏好设置**：6 个通透侧边栏分区（`通用`、`监听`、`悬浮卡片`、`编辑`、`快捷键`、`隐私`），内置可交互迷你屏幕**四角位置选择器**与**预览悬浮卡片**按钮、键帽版**快捷键速查页**；历史记录**默认仅存内存**（退出即清空），可按需开启磁盘缓存（`~/Library/Caches/app.solocraft.clipshot/history/`）并一键清空。
- **自动双语界面**：跟随系统语言自动切换简体中文 / English。

---

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `V` | 选择 / 移动 / 缩放 |
| `A` | 箭头 |
| `R` | 矩形 |
| `O` | 椭圆 |
| `L` | 直线 |
| `P` | 画笔 |
| `H` | 荧光笔高亮 |
| `T` | 文字（双击已有文字重新编辑） |
| `B` | 隐私打码（马赛克 / 高斯模糊 / 纯色遮挡） |
| `N` | 步骤序号气泡（`1, 2, 3…`） |
| `S` | 聚光灯 |
| `C` | 裁切（`Return` 应用，`Esc` 取消） |
| `↑ ↓ ← →` / `⇧+方向键` | 微调选中标注（`1px` / `10px`） |
| `Space+拖拽` | 放大状态下平移画布 |
| `⌘+滚轮` / 捏合 | 以光标为锚点缩放画布 |
| `⌘+` / `⌘-` / `⌘0` / `⌘1` | 放大 / 缩小 / 适应窗口 / 原始比例 (100%) |
| `⌘Z` / `⌘⇧Z` | 撤销 / 重做 |
| `⌘C` / `⌘↵` | 复制并关闭编辑器 |
| `⌘S` | 保存为文件 |
| `Delete` | 删除选中标注 |
| `Esc` | 取消裁切 / 取消选中 / 关闭编辑器或贴图窗 |

*（行内编辑文字时会自动屏蔽单键工具切换。）*

---

## 环境要求

- macOS 14.0 (Sonoma) 及以上（在 macOS 26 Tahoe 上自动启用原生 Liquid Glass 视觉效果）
- Universal 通用架构（Apple Silicon & Intel）
- Xcode 或 Command Line Tools *（仅源码自行构建时需要）*

## 下载安装

### 直接下载 DMG（推荐）

前往 [GitHub Releases](https://github.com/addozhang/ClipShot/releases/latest) 下载最新版本的 `ClipShot-*.dmg`（已经 Developer ID 签名并通过 Apple 公证，开箱无 Gatekeeper 拦截）。打开后将 `ClipShot.app` 拖入 `/Applications`，或无管理员权限时直接拖入 `~/Applications`。

### Homebrew 安装

```bash
brew tap addozhang/clipshot https://github.com/addozhang/ClipShot
brew install --cask clipshot
```

> 若在无管理员权限的公司电脑上使用，可安装到用户目录：
> ```bash
> brew install --cask clipshot --appdir=~/Applications
> ```

### 源码构建（无需 admin 权限）

```bash
git clone https://github.com/addozhang/ClipShot.git
cd ClipShot
chmod +x scripts/build-app.sh
./scripts/build-app.sh --install
```

脚本会编译 Release 版本、生成 `AppIcon.icns`、组装并签名 `dist/ClipShot.app`，随后安装至 `~/Applications/ClipShot.app`。

运行单元测试：

```bash
swift test
```

## 推荐工作流

1. 启动 `~/Applications/ClipShot.app`（纯菜单栏常驻，不占 Dock）。
2. 按 `⌘⇧5` →「选项」→ 保存到「**剪贴板**」（或直接使用 **`⌘⌃⇧4`**）。
3. 截完图后屏幕角落自动弹出悬浮卡片：
   - 不想编辑直接 `⌘V` 粘贴；
   - 直接拖走发送到微信 / 飞书 / Slack / Notion / Finder；
   - 点开卡片加箭头、打码、编号、聚光灯或切 `1x`/`2x`，按 `⌘C` / `⌘↵` 秒复制并关闭。

## 目录结构

```
Sources/
  ClipShotCore/          # 核心库（数据模型、设置持久化、剪贴板过滤、历史、渲染引擎、双语文案）
  ClipShot/              # AppKit + SwiftUI 菜单栏应用、悬浮卡片、贴图窗与编辑器画布
Tests/
  ClipShotCoreTests/     # 单元测试与渲染回归测试
scripts/
  generate-icon.swift    # 生成 macOS 26 玻璃质感圆角图标 (.icns)
  build-app.sh           # Universal Release 构建、图标生成、打包与代码签名脚本
  release.sh             # Developer ID 签名、Apple 公证、DMG/ZIP 打包与 Cask 同步脚本
Casks/
  clipshot.rb            # Homebrew Cask 安装配置
```

## 许可证

[MIT](LICENSE)

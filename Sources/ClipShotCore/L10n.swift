import Foundation

public enum AppLanguage: String, Equatable, Sendable {
    case en
    case zhHans = "zh-Hans"
}

public enum L10n {
    private static var overrideLanguage: AppLanguage?

    public static func setLanguageOverride(_ language: AppLanguage?) {
        overrideLanguage = language
    }

    public static var currentLanguage: AppLanguage {
        if let overrideLanguage {
            return overrideLanguage
        }
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if preferred.hasPrefix("zh") {
            return .zhHans
        }
        return .en
    }

    public static var isChinese: Bool {
        currentLanguage == .zhHans
    }

    public static func text(_ en: String, _ zh: String) -> String {
        isChinese ? zh : en
    }

    // MARK: - General & Menu Bar
    public static var appName: String { "ClipShot" }
    public static var editClipboardImage: String { text("Edit Clipboard Image", "编辑当前剪贴板图片") }
    public static var openImageFile: String { text("Open Image File...", "打开图片文件…") }
    public static var recentCaptures: String { text("Recent Captures", "最近截图") }
    public static var noRecentCaptures: String { text("No Recent Captures", "暂无最近截图") }
    public static var pauseMonitoring: String { text("Pause Monitoring", "暂停监听") }
    public static var resumeMonitoring: String { text("Resume Monitoring", "恢复监听") }
    public static var clearHistory: String { text("Clear History", "清空历史记录") }
    public static var launchAtLogin: String { text("Launch at Login", "开机自启") }
    public static var preferences: String { text("Preferences...", "偏好设置…") }
    public static var quit: String { text("Quit ClipShot", "退出 ClipShot") }
    public static var noImageInClipboard: String { text("No image found in clipboard.", "剪贴板中没有可用图片。") }
    public static var monitoringPaused: String { text("Paused", "已暂停") }

    // MARK: - Overlay & Pin
    public static var edit: String { text("Edit", "编辑") }
    public static var save: String { text("Save", "保存") }
    public static var pin: String { text("Pin", "置顶") }
    public static var close: String { text("Close", "关闭") }
    public static var copy: String { text("Copy", "复制") }
    public static var copyAndClose: String { text("Copy", "复制") }
    public static var copied: String { text("Copied", "已复制") }
    public static var opacity: String { text("Opacity", "透明度") }
    public static var dragToShare: String { text("Drag edited image", "拖拽导出图片") }
    public static var editInClipShot: String { text("Edit in ClipShot", "在 ClipShot 中编辑") }

    // MARK: - Tools
    public static var toolSelect: String { text("Select (V)", "选择 (V)") }
    public static var toolArrow: String { text("Arrow (A)", "箭头 (A)") }
    public static var toolRectangle: String { text("Rectangle (R)", "矩形 (R)") }
    public static var toolEllipse: String { text("Ellipse (O)", "椭圆 (O)") }
    public static var toolLine: String { text("Line (L)", "直线 (L)") }
    public static var toolPen: String { text("Pen (P)", "画笔 (P)") }
    public static var toolHighlighter: String { text("Highlighter (H)", "荧光笔 (H)") }
    public static var toolText: String { text("Text (T)", "文字 (T)") }
    public static var toolRedact: String { text("Redact (B)", "打码 (B)") }
    public static var toolStep: String { text("Step Counter (N)", "步骤序号 (N)") }
    public static var toolSpotlight: String { text("Spotlight (S)", "聚光灯 (S)") }
    public static var toolCrop: String { text("Crop (C)", "裁切 (C)") }

    // MARK: - Redaction & Options
    public static var pixelate: String { text("Pixelate", "马赛克") }
    public static var blur: String { text("Blur", "高斯模糊") }
    public static var solid: String { text("Solid", "纯色遮挡") }
    public static var fill: String { text("Fill", "填充") }
    public static var background: String { text("Background", "背景") }
    public static var intensity: String { text("Intensity", "强度") }
    public static var strokeWidth: String { text("Stroke", "粗细") }
    public static var fontSize: String { text("Size", "字号") }
    public static var resetStepCounter: String { text("Reset #", "重置序号") }
    public static var nextStepPrefix: String { text("Next", "下一个") }
    public static var applyCrop: String { text("Apply Crop", "应用裁切") }
    public static var resetCrop: String { text("Reset Crop", "重置裁切") }
    public static var cancel: String { text("Cancel", "取消") }
    public static var undo: String { text("Undo (⌘Z)", "撤销 (⌘Z)") }
    public static var redo: String { text("Redo (⌘⇧Z)", "重做 (⌘⇧Z)") }
    public static var deleteSelected: String { text("Delete", "删除") }
    public static var zoomIn: String { text("Zoom In", "放大") }
    public static var zoomOut: String { text("Zoom Out", "缩小") }
    public static var zoomFit: String { text("Fit", "适应") }
    public static var dimOpacity: String { text("Dim", "暗度") }
    public static var cornerRadius: String { text("Radius", "圆角") }
    public static var typeTextPlaceholder: String { text("Type text…", "输入文字…") }
    public static var editorTitle: String { text("ClipShot Editor", "ClipShot 编辑器") }
    public static var preferencesTitle: String { text("ClipShot Preferences", "ClipShot 偏好设置") }
    public static var saveImageTitle: String { text("Save Image", "保存图片") }

    // MARK: - Preferences Sections
    public static var sectionMonitoring: String { text("Monitoring", "监听触发") }
    public static var enableClipboardMonitoring: String { text("Monitor Clipboard for Screenshots", "自动监听剪贴板新图片") }
    public static var smartPureImageFilter: String { text("Smart Pure-Image Filter (skip web/file copies)", "智能纯图片过滤（忽略网页/文件复制）") }
    public static var smartPureImageFilterHelp: String {
        text(
            "When enabled, macOS screenshots copied to clipboard trigger the overlay while images copied from browsers or Finder files are ignored.",
            "开启后，系统截图复制到剪贴板会自动弹出悬浮卡片；从网页右键复制的图片或访达文件会被忽略。"
        )
    }
    public static var enableFolderWatch: String { text("Watch Screenshot Folder", "同时监听截图文件夹") }
    public static var folderLabel: String { text("Folder", "目录") }
    public static var chooseFolder: String { text("Choose…", "选择…") }

    public static var sectionOverlay: String { text("Quick Access Overlay", "角落悬浮卡片") }
    public static var overlayCornerLabel: String { text("Screen Corner", "显示位置") }
    public static var autoDismissLabel: String { text("Auto-dismiss", "自动消失") }
    public static var neverDismiss: String { text("Never", "从不") }
    public static func secondsFormat(_ seconds: Int) -> String {
        isChinese ? "\(seconds) 秒" : "\(seconds)s"
    }

    public static var cornerBottomLeft: String { text("Bottom Left", "左下角") }
    public static var cornerBottomRight: String { text("Bottom Right", "右下角") }
    public static var cornerTopLeft: String { text("Top Left", "左上角") }
    public static var cornerTopRight: String { text("Top Right", "右上角") }

    public static var sectionEditorExport: String { text("Editor & Export", "编辑与导出") }
    public static var defaultScaleLabel: String { text("Default Scale", "默认导出倍率") }
    public static var defaultFormatLabel: String { text("Default Format", "默认导出格式") }
    public static var jpegQualityLabel: String { text("JPEG Quality", "JPEG 质量") }
    public static var closeAfterCopyLabel: String { text("Close editor after copying", "复制后自动关闭编辑窗口") }

    public static var sectionPrivacyHistory: String { text("History & Privacy", "历史记录与隐私") }
    public static var persistHistoryLabel: String { text("Persist recent 20 captures to disk cache", "将最近 20 张截图缓存到本地磁盘") }
    public static var persistHistoryHelp: String {
        text(
            "Default is memory-only (cleared when ClipShot quits). When enabled, cached images are stored in ~/Library/Caches/app.solocraft.clipshot/history/.",
            "默认仅保存在内存中（退出即清空，不私自落盘）。开启后将缓存至 ~/Library/Caches/app.solocraft.clipshot/history/。"
        )
    }
    public static var historyCountLabel: String { text("Stored items", "当前保留") }
    public static func itemCount(_ count: Int) -> String {
        isChinese ? "\(count) 张" : "\(count) items"
    }

    public static var sectionGeneral: String { text("General", "通用") }
    public static var zeroPermissionTitle: String { text("Zero System Permissions Required", "零系统隐私权限") }
    public static var zeroPermissionDetail: String {
        text(
            "ClipShot never requests Screen Recording or Accessibility permissions. Pair it with macOS screenshots (⌘⌃⇧4 or ⌘⇧5 → Clipboard).",
            "ClipShot 不申请录屏或辅助功能权限，无需管理员密码即可在 ~/Applications 运行。配合系统截图（⌘⌃⇧4 或 ⌘⇧5 存至剪贴板）使用。"
        )
    }
    public static var subtitleGeneral: String {
        text("Startup behavior, version, and privacy guarantees.", "启动行为、版本信息与零权限说明。")
    }
    public static var subtitleMonitoring: String {
        text("Choose how ClipShot detects new screenshots.", "配置 ClipShot 自动捕获新截图的触发方式。")
    }
    public static var subtitleOverlay: String {
        text("Customize the floating Quick Access card.", "自定义截图后弹出的角落悬浮卡片。")
    }
    public static var subtitleEditor: String {
        text("Default export format, scale, and remembered tool state.", "默认导出倍率、格式与编辑选项记忆。")
    }
    public static var subtitlePrivacy: String {
        text("Control where recent captures are stored.", "控制最近截图的保留方式与缓存位置。")
    }
    public static var revealInFinder: String { text("Reveal in Finder", "在访达中显示") }
    public static var resetEditorDefaults: String { text("Reset Remembered Options", "重置已记住的编辑选项") }
    public static var rememberedOptionsNote: String {
        text(
            "ClipShot automatically remembers your last tool, color, stroke width, redaction style, text styling, and export settings across restarts.",
            "ClipShot 会自动记住上次使用的工具、颜色、粗细、打码样式、文字样式与导出设置，重启后依然保留。"
        )
    }
    public static var cacheLocationLabel: String { text("Cache Location", "缓存位置") }
    public static var versionLabel: String { text("Version", "版本") }
    public static var overlayCornerHelp: String {
        text("Choose which screen corner new screenshots appear in.", "选择新截图悬浮卡片在屏幕哪个角落弹出。")
    }
    public static var appHeroSubtitle: String {
        text("Zero-permission screenshot editor for macOS", "零权限原生 macOS 截图编辑器")
    }
    public static var sectionStartup: String { text("Startup", "启动") }
    public static var sectionClipboard: String { text("Clipboard", "剪贴板") }
    public static var sectionFolderWatch: String { text("Screenshot Folder", "截图文件夹") }
    public static var sectionBehavior: String { text("Behavior", "行为") }
    public static var sectionExport: String { text("Export", "导出") }
    public static var sectionRememberedState: String { text("Remembered Tool State", "编辑选项记忆") }
    public static var sectionStorage: String { text("Storage", "存储") }
    public static var badgeZeroPermissions: String { text("Zero Permissions", "零隐私权限") }
    public static var sidebarGeneral: String { text("General", "通用") }
    public static var sidebarMonitoring: String { text("Monitoring", "监听触发") }
    public static var sidebarOverlay: String { text("Overlay", "悬浮卡片") }
    public static var sidebarEditor: String { text("Editor", "编辑与导出") }
    public static var sidebarShortcuts: String { text("Shortcuts", "快捷键") }
    public static var sidebarPrivacy: String { text("Privacy", "隐私与历史") }
    public static var sectionShortcuts: String { text("Keyboard Shortcuts", "快捷键速查") }
    public static var subtitleShortcuts: String {
        text("Master annotation tools, canvas navigation, and pin gestures.", "掌握标注工具、画布导航与置顶窗口快捷操作。")
    }
    public static var resetDoneHint: String { text("Defaults restored", "已恢复默认") }

    // MARK: - Monitoring Filter Chips & Status
    public static var monitoringActiveStatus: String { text("Monitoring", "监听中") }
    public static var filterExamplesLabel: String { text("Smart filter rules", "过滤规则示例") }
    public static var chipScreenshotTrigger: String { text("⌘⌃⇧4 Screenshot", "⌘⌃⇧4 系统截图") }
    public static var chipWebImageSkipped: String { text("Web Image", "网页图片") }
    public static var chipFinderFileSkipped: String { text("Finder File", "访达文件") }
    public static var quickCaptureHint: String { text("Quick capture to clipboard:", "系统截图至剪贴板：") }
    public static var areaToClipboard: String { text("Area → Clipboard", "选区截图至剪贴板") }
    public static var screenToClipboard: String { text("Screen → Clipboard", "全屏截图至剪贴板") }
    public static var screenshotPanel: String { text("Screenshot Panel", "截图控制面板") }

    // MARK: - Overlay Preview
    public static var selectedCornerLabel: String { text("Selected:", "当前位置：") }
    public static var previewOverlay: String { text("Preview Overlay", "预览悬浮卡片") }
    public static var previewOverlayHelp: String {
        text("Pop a sample Quick Access card in the chosen corner.", "在当前选定角落立即弹出示例悬浮卡片。")
    }
    public static var pausedOnHoverHint: String {
        text("Hover pauses the countdown automatically.", "鼠标悬停时自动暂停倒计时。")
    }
    public static var previewBadge: String { text("PREVIEW", "预览") }

    // MARK: - Shortcuts Sheet
    public static var shortcutsToolsSection: String { text("Annotation Tools", "标注工具") }
    public static var shortcutsEditingSection: String { text("Editing & Export", "编辑与导出") }
    public static var shortcutsCanvasSection: String { text("Canvas Navigation", "画布操作") }
    public static var shortcutsPinSystemSection: String { text("Pin Window & macOS", "置顶与系统截图") }
    public static var shortcutCopyExport: String { text("Copy (or Close)", "复制（可自动关闭）") }
    public static var shortcutSaveFile: String { text("Save to File", "保存为文件") }
    public static var shortcutUndoAction: String { text("Undo", "撤销") }
    public static var shortcutRedoAction: String { text("Redo", "重做") }
    public static var shortcutDeleteItem: String { text("Delete Selection", "删除选中标注") }
    public static var shortcutApplyCrop: String { text("Apply Crop", "应用裁切") }
    public static var shortcutCancelEsc: String { text("Cancel / Close Pin", "取消 / 关闭置顶") }
    public static var shortcutNudge1: String { text("Nudge 1px", "微调 1px") }
    public static var shortcutNudge10: String { text("Nudge 10px", "快移 10px") }
    public static var shortcutZoom: String { text("Zoom Canvas", "缩放画布") }
    public static var shortcutPan: String { text("Pan Canvas", "平移画布") }
    public static var shortcutPinResize: String { text("Resize Pin", "滚轮缩放置顶") }
    public static var shortcutPinEdit: String { text("Edit Pin", "双击编辑置顶") }
    public static var shortcutShortSelect: String { text("Select", "选择") }
    public static var shortcutShortArrow: String { text("Arrow", "箭头") }
    public static var shortcutShortRect: String { text("Rectangle", "矩形") }
    public static var shortcutShortEllipse: String { text("Ellipse", "椭圆") }
    public static var shortcutShortLine: String { text("Line", "直线") }
    public static var shortcutShortPen: String { text("Pen", "画笔") }
    public static var shortcutShortHighlighter: String { text("Highlighter", "荧光笔") }
    public static var shortcutShortText: String { text("Text", "文字") }
    public static var shortcutShortRedact: String { text("Redact", "打码") }
    public static var shortcutShortStep: String { text("Step", "序号") }
    public static var shortcutShortSpotlight: String { text("Spotlight", "聚光灯") }
    public static var shortcutShortCrop: String { text("Crop", "裁切") }
    public static var privacySummaryNote: String {
        text("100% local · Zero telemetry · No Screen Recording or Accessibility permissions.", "完全本地运行 · 零数据上传 · 不申请录屏或辅助功能权限。")
    }

    // MARK: - Software Updates (Sparkle)
    public static var sectionUpdates: String { text("Software Updates", "软件更新") }
    public static var autoCheckUpdates: String { text("Automatically check for updates", "自动检查更新") }
    public static var autoCheckUpdatesHelp: String {
        text(
            "Checks solocraft.app in the background and asks before downloading.",
            "在后台静默检查 solocraft.app 新版本，下载安装前会先询问。"
        )
    }
    public static var checkForUpdates: String { text("Check for Updates…", "检查更新…") }
}

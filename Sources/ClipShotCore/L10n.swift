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
            "Default is memory-only (cleared when ClipShot quits). When enabled, cached images are stored in ~/Library/Caches/com.clipshot.app/history/.",
            "默认仅保存在内存中（退出即清空，不私自落盘）。开启后将缓存至 ~/Library/Caches/com.clipshot.app/history/。"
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
}

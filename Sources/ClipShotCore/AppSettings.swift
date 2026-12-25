import Foundation

public enum OverlayCorner: String, CaseIterable, Codable, Identifiable, Sendable {
    case bottomLeft
    case bottomRight
    case topLeft
    case topRight

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bottomLeft: return L10n.cornerBottomLeft
        case .bottomRight: return L10n.cornerBottomRight
        case .topLeft: return L10n.cornerTopLeft
        case .topRight: return L10n.cornerTopRight
        }
    }
}

public enum ExportScale: String, CaseIterable, Codable, Identifiable, Sendable {
    case oneX = "1x"
    case twoX = "2x"

    public var id: String { rawValue }

    public var scaleFactor: Double {
        switch self {
        case .oneX: return 0.5
        case .twoX: return 1.0
        }
    }

    public var dpi: Double {
        switch self {
        case .oneX: return 72.0
        case .twoX: return 144.0
        }
    }
}

public enum ExportFormat: String, CaseIterable, Codable, Identifiable, Sendable {
    case png
    case jpeg

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .png: return "PNG"
        case .jpeg: return "JPG"
        }
    }

    public var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        }
    }

    public var uti: String {
        switch self {
        case .png: return "public.png"
        case .jpeg: return "public.jpeg"
        }
    }
}

@MainActor
public final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    private enum Keys {
        static let isMonitoringEnabled = "isMonitoringEnabled"
        static let smartPureImageFilter = "smartPureImageFilter"
        static let isFolderWatchEnabled = "isFolderWatchEnabled"
        static let watchedFolderPath = "watchedFolderPath"
        static let overlayCorner = "overlayCorner"
        static let overlayAutoDismissSeconds = "overlayAutoDismissSeconds"
        static let persistHistoryToDisk = "persistHistoryToDisk"
        static let defaultExportScale = "defaultExportScale"
        static let defaultExportFormat = "defaultExportFormat"
        static let jpegQuality = "jpegQuality"
        static let closeEditorAfterCopy = "closeEditorAfterCopy"
        static let lastActiveTool = "lastActiveTool"
        static let lastActiveColor = "lastActiveColor"
        static let lastStrokeWidth = "lastStrokeWidth"
        static let lastRedactionStyle = "lastRedactionStyle"
        static let lastRedactionIntensity = "lastRedactionIntensity"
        static let lastShapeFilled = "lastShapeFilled"
        static let lastTextFontSize = "lastTextFontSize"
        static let lastTextHasBackground = "lastTextHasBackground"
        static let lastSpotlightDimOpacity = "lastSpotlightDimOpacity"
    }

    public static var defaultScreenshotsFolderPath: String {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        let url = (pictures ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Pictures"))
            .appendingPathComponent("Screenshots")
        return url.path
    }

    @Published public var isMonitoringEnabled: Bool {
        didSet { defaults.set(isMonitoringEnabled, forKey: Keys.isMonitoringEnabled) }
    }

    @Published public var smartPureImageFilter: Bool {
        didSet { defaults.set(smartPureImageFilter, forKey: Keys.smartPureImageFilter) }
    }

    @Published public var isFolderWatchEnabled: Bool {
        didSet { defaults.set(isFolderWatchEnabled, forKey: Keys.isFolderWatchEnabled) }
    }

    @Published public var watchedFolderPath: String {
        didSet { defaults.set(watchedFolderPath, forKey: Keys.watchedFolderPath) }
    }

    @Published public var overlayCorner: OverlayCorner {
        didSet { defaults.set(overlayCorner.rawValue, forKey: Keys.overlayCorner) }
    }

    @Published public var overlayAutoDismissSeconds: Double {
        didSet { defaults.set(overlayAutoDismissSeconds, forKey: Keys.overlayAutoDismissSeconds) }
    }

    @Published public var persistHistoryToDisk: Bool {
        didSet { defaults.set(persistHistoryToDisk, forKey: Keys.persistHistoryToDisk) }
    }

    @Published public var defaultExportScale: ExportScale {
        didSet { defaults.set(defaultExportScale.rawValue, forKey: Keys.defaultExportScale) }
    }

    @Published public var defaultExportFormat: ExportFormat {
        didSet { defaults.set(defaultExportFormat.rawValue, forKey: Keys.defaultExportFormat) }
    }

    @Published public var jpegQuality: Double {
        didSet { defaults.set(min(max(jpegQuality, 0.3), 1.0), forKey: Keys.jpegQuality) }
    }

    @Published public var closeEditorAfterCopy: Bool {
        didSet { defaults.set(closeEditorAfterCopy, forKey: Keys.closeEditorAfterCopy) }
    }

    @Published public var lastActiveTool: AnnotationTool {
        didSet {
            if lastActiveTool != .crop {
                defaults.set(lastActiveTool.rawValue, forKey: Keys.lastActiveTool)
            }
        }
    }

    @Published public var lastActiveColor: AnnotationColor {
        didSet {
            if let data = try? JSONEncoder().encode(lastActiveColor) {
                defaults.set(data, forKey: Keys.lastActiveColor)
            }
        }
    }

    @Published public var lastStrokeWidth: Double {
        didSet { defaults.set(lastStrokeWidth, forKey: Keys.lastStrokeWidth) }
    }

    @Published public var lastRedactionStyle: RedactionStyle {
        didSet { defaults.set(lastRedactionStyle.rawValue, forKey: Keys.lastRedactionStyle) }
    }

    @Published public var lastRedactionIntensity: Double {
        didSet { defaults.set(min(max(lastRedactionIntensity, 0.1), 1.0), forKey: Keys.lastRedactionIntensity) }
    }

    @Published public var lastShapeFilled: Bool {
        didSet { defaults.set(lastShapeFilled, forKey: Keys.lastShapeFilled) }
    }

    @Published public var lastTextFontSize: Double {
        didSet { defaults.set(min(max(lastTextFontSize, 14.0), 64.0), forKey: Keys.lastTextFontSize) }
    }

    @Published public var lastTextHasBackground: Bool {
        didSet { defaults.set(lastTextHasBackground, forKey: Keys.lastTextHasBackground) }
    }

    @Published public var lastSpotlightDimOpacity: Double {
        didSet { defaults.set(min(max(lastSpotlightDimOpacity, 0.25), 0.85), forKey: Keys.lastSpotlightDimOpacity) }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.isMonitoringEnabled = defaults.object(forKey: Keys.isMonitoringEnabled) as? Bool ?? true
        self.smartPureImageFilter = defaults.object(forKey: Keys.smartPureImageFilter) as? Bool ?? true
        self.isFolderWatchEnabled = defaults.object(forKey: Keys.isFolderWatchEnabled) as? Bool ?? false
        self.watchedFolderPath = defaults.string(forKey: Keys.watchedFolderPath) ?? Self.defaultScreenshotsFolderPath
        self.overlayCorner = OverlayCorner(rawValue: defaults.string(forKey: Keys.overlayCorner) ?? "") ?? .bottomLeft
        self.overlayAutoDismissSeconds = defaults.object(forKey: Keys.overlayAutoDismissSeconds) as? Double ?? 6.0
        self.persistHistoryToDisk = defaults.object(forKey: Keys.persistHistoryToDisk) as? Bool ?? false
        self.defaultExportScale = ExportScale(rawValue: defaults.string(forKey: Keys.defaultExportScale) ?? "") ?? .twoX
        self.defaultExportFormat = ExportFormat(rawValue: defaults.string(forKey: Keys.defaultExportFormat) ?? "") ?? .png
        self.jpegQuality = defaults.object(forKey: Keys.jpegQuality) as? Double ?? 0.9
        self.closeEditorAfterCopy = defaults.object(forKey: Keys.closeEditorAfterCopy) as? Bool ?? true

        let storedTool = AnnotationTool(rawValue: defaults.string(forKey: Keys.lastActiveTool) ?? "") ?? .arrow
        self.lastActiveTool = (storedTool == .crop) ? .arrow : storedTool
        if let colorData = defaults.data(forKey: Keys.lastActiveColor),
           let decoded = try? JSONDecoder().decode(AnnotationColor.self, from: colorData) {
            self.lastActiveColor = decoded
        } else {
            self.lastActiveColor = .red
        }
        self.lastStrokeWidth = defaults.object(forKey: Keys.lastStrokeWidth) as? Double ?? 5.0
        self.lastRedactionStyle = RedactionStyle(rawValue: defaults.string(forKey: Keys.lastRedactionStyle) ?? "") ?? .pixelate
        self.lastRedactionIntensity = defaults.object(forKey: Keys.lastRedactionIntensity) as? Double ?? 0.55
        self.lastShapeFilled = defaults.object(forKey: Keys.lastShapeFilled) as? Bool ?? false
        self.lastTextFontSize = defaults.object(forKey: Keys.lastTextFontSize) as? Double ?? 28.0
        self.lastTextHasBackground = defaults.object(forKey: Keys.lastTextHasBackground) as? Bool ?? true
        self.lastSpotlightDimOpacity = defaults.object(forKey: Keys.lastSpotlightDimOpacity) as? Double ?? 0.6
    }

    public func resetEditorDefaults() {
        lastActiveTool = .arrow
        lastActiveColor = .red
        lastStrokeWidth = 5.0
        lastRedactionStyle = .pixelate
        lastRedactionIntensity = 0.55
        lastShapeFilled = false
        lastTextFontSize = 28.0
        lastTextHasBackground = true
        lastSpotlightDimOpacity = 0.6
        defaultExportScale = .twoX
        defaultExportFormat = .png
    }
}

import AppKit
import Combine
import UniformTypeIdentifiers
import ClipShotCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let updater = AppUpdater()
    private lazy var historyStore = HistoryStore(maxItems: 20, persistToDisk: settings.persistHistoryToDisk)
    private lazy var clipboardMonitor = ClipboardMonitor(settings: settings)
    private let folderWatcher = FolderWatcher()
    private lazy var overlayManager = OverlayManager(settings: settings)
    private let pinManager = PinWindowManager()
    private lazy var statusBarController = StatusBarController(settings: settings, historyStore: historyStore, updater: updater)

    private var editorControllers: [EditorWindowController] = []
    private var preferencesController: PreferencesWindowController?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        DragTempStorage.cleanup()
        setupWiring()
        clipboardMonitor.start()
        folderWatcher.configure(enabled: settings.isFolderWatchEnabled, folderPath: settings.watchedFolderPath)
        statusBarController.updateStatusIcon()

        if CommandLine.arguments.contains("--open-preferences") {
            let tabArg = CommandLine.arguments.first { $0.hasPrefix("--preferences-tab=") }
            let tabName = tabArg?.replacingOccurrences(of: "--preferences-tab=", with: "").lowercased()
            let initialTab = tabName.flatMap { PreferencesTab(rawValue: $0) }
            openPreferences(tab: initialTab)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        clipboardMonitor.stop()
        folderWatcher.stop()
        DragTempStorage.cleanup()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            openImageFile(at: url)
        }
    }

    private func setupWiring() {
        clipboardMonitor.onCapture = { [weak self] item in
            self?.handleNewCapture(item)
        }

        folderWatcher.onCapture = { [weak self] item in
            self?.handleNewCapture(item)
        }

        overlayManager.onEdit = { [weak self] item in
            self?.openEditor(for: item)
        }

        overlayManager.onSave = { [weak self] item in
            self?.saveCapture(item)
        }

        overlayManager.onPin = { [weak self] item in
            guard let self, let cg = item.makeCGImage() else { return }
            self.pinImage(cgImage: cg, pngData: item.imageData, backingScale: item.backingScale)
        }

        statusBarController.onEditClipboard = { [weak self] in
            self?.editCurrentClipboard()
        }

        statusBarController.onOpenFile = { [weak self] in
            self?.promptOpenImageFile()
        }

        statusBarController.onOpenHistoryItem = { [weak self] item in
            self?.openEditor(for: item)
        }

        statusBarController.onOpenPreferences = { [weak self] in
            self?.openPreferences()
        }

        settings.$isFolderWatchEnabled
            .combineLatest(settings.$watchedFolderPath)
            .sink { [weak self] enabled, path in
                self?.folderWatcher.configure(enabled: enabled, folderPath: path)
            }
            .store(in: &cancellables)

        settings.$isMonitoringEnabled
            .sink { [weak self] _ in
                self?.statusBarController.updateStatusIcon()
            }
            .store(in: &cancellables)
    }

    private func handleNewCapture(_ item: CaptureItem) {
        guard historyStore.add(item) else { return }
        overlayManager.show(capture: item)
    }

    private func editCurrentClipboard() {
        guard let item = clipboardMonitor.readCurrentClipboardImage() else {
            let alert = NSAlert()
            alert.messageText = L10n.appName
            alert.informativeText = L10n.noImageInClipboard
            alert.addButton(withTitle: "OK")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }
        historyStore.add(item)
        openEditor(for: item)
    }

    private func promptOpenImageFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            openImageFile(at: url)
        }
    }

    private func openImageFile(at url: URL) {
        guard let data = try? Data(contentsOf: url) else { return }
        let scale = Double(NSScreen.main?.backingScaleFactor ?? 2.0)
        guard let item = CaptureItem.make(from: data, source: .openedFile(url), backingScale: scale) else { return }
        historyStore.add(item)
        openEditor(for: item)
    }

    private func openEditor(for item: CaptureItem) {
        guard let cgImage = item.makeCGImage() else { return }
        openEditor(cgImage: cgImage, captureID: item.id)
    }

    private func openEditor(cgImage: CGImage, captureID: UUID?) {
        let doc = EditorDocument(
            originalImage: cgImage,
            captureID: captureID,
            settings: settings
        )
        let controller = EditorWindowController(
            document: doc,
            settings: settings,
            clipboardMonitor: clipboardMonitor,
            onPinImage: { [weak self] pinnedCG, pinnedData in
                self?.pinImage(cgImage: pinnedCG, pngData: pinnedData, backingScale: Double(NSScreen.main?.backingScaleFactor ?? 2.0))
            },
            onClose: { [weak self] dismissOverlayID, closedController in
                guard let self else { return }
                if let dismissOverlayID {
                    self.overlayManager.dismiss(id: dismissOverlayID)
                }
                self.editorControllers.removeAll { $0 === closedController }
            }
        )
        editorControllers.append(controller)
        controller.present()
    }

    private func pinImage(cgImage: CGImage, pngData: Data, backingScale: Double) {
        pinManager.pin(
            cgImage: cgImage,
            pngData: pngData,
            backingScale: backingScale,
            onEdit: { [weak self] editedCG in
                self?.openEditor(cgImage: editedCG, captureID: nil)
            },
            onCopy: { [weak self] copiedCG, copiedData in
                self?.clipboardMonitor.writeImageToClipboard(data: copiedData, format: .png, cgImage: copiedCG)
            }
        )
    }

    private func saveCapture(_ item: CaptureItem) {
        let panel = NSSavePanel()
        panel.title = L10n.saveImageTitle
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        panel.nameFieldStringValue = "ClipShot-\(formatter.string(from: Date())).png"
        panel.allowedContentTypes = [.png]
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            try? item.imageData.write(to: url, options: .atomic)
            overlayManager.dismiss(id: item.id)
        }
    }

    private func openPreferences(tab: PreferencesTab? = nil) {
        if preferencesController == nil {
            preferencesController = PreferencesWindowController(
                settings: settings,
                historyStore: historyStore,
                updater: updater,
                onPreviewOverlay: { [weak self] in
                    self?.showPreviewOverlay()
                }
            )
        }
        if let tab {
            preferencesController?.selectTab(tab)
        }
        preferencesController?.present()
    }

    private func showPreviewOverlay() {
        guard let sampleItem = makeSamplePreviewCapture() else { return }
        overlayManager.show(capture: sampleItem, isPreview: true)
    }

    private func makeSamplePreviewCapture() -> CaptureItem? {
        let width = 640
        let height = 400
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        // Rich macOS 26 Tahoe gradient wallpaper backdrop
        let bgColors = [
            CGColor(red: 0.14, green: 0.30, blue: 0.62, alpha: 1.0),
            CGColor(red: 0.36, green: 0.24, blue: 0.64, alpha: 1.0),
            CGColor(red: 0.10, green: 0.56, blue: 0.68, alpha: 1.0)
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
            ctx.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: height),
                end: CGPoint(x: width, y: 0),
                options: []
            )
        }

        // Soft glowing orb accent
        let glowColors = [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.28),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
        ] as CFArray
        if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(
                glow,
                startCenter: CGPoint(x: 470, y: 310),
                startRadius: 10,
                endCenter: CGPoint(x: 470, y: 310),
                endRadius: 240,
                options: []
            )
        }

        // Crisp sample frosted card inside screenshot
        let cardRect = CGRect(x: 92, y: 76, width: 456, height: 248)
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: 22, cornerHeight: 22, transform: nil)
        ctx.addPath(cardPath)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.18))
        ctx.fillPath()
        ctx.addPath(cardPath)
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.45))
        ctx.setLineWidth(2)
        ctx.strokePath()

        // Miniature window traffic lights
        let dots: [(CGFloat, CGColor)] = [
            (126, CGColor(red: 1.0, green: 0.37, blue: 0.34, alpha: 1.0)),
            (148, CGColor(red: 1.0, green: 0.74, blue: 0.18, alpha: 1.0)),
            (170, CGColor(red: 0.15, green: 0.79, blue: 0.25, alpha: 1.0))
        ]
        for (cx, color) in dots {
            ctx.setFillColor(color)
            ctx.fillEllipse(in: CGRect(x: cx - 7, y: 288 - 7, width: 14, height: 14))
        }

        // Sample UI skeleton bars
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.72))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 126, y: 228, width: 196, height: 16), cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.fillPath()
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.36))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 126, y: 196, width: 290, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.fillPath()
        ctx.addPath(CGPath(roundedRect: CGRect(x: 126, y: 170, width: 220, height: 12), cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.fillPath()

        // Sample vector highlight rectangle + step badge
        let highlightRect = CGRect(x: 120, y: 108, width: 164, height: 42)
        let highlightPath = CGPath(roundedRect: highlightRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.addPath(highlightPath)
        ctx.setFillColor(CGColor(red: 1.0, green: 0.27, blue: 0.27, alpha: 0.18))
        ctx.fillPath()
        ctx.addPath(highlightPath)
        ctx.setStrokeColor(CGColor(red: 1.0, green: 0.27, blue: 0.27, alpha: 0.95))
        ctx.setLineWidth(4)
        ctx.strokePath()

        // Step badge circle
        ctx.setFillColor(CGColor(red: 1.0, green: 0.27, blue: 0.27, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 344, y: 109, width: 40, height: 40))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 400, y: 120, width: 108, height: 18), cornerWidth: 9, cornerHeight: 9, transform: nil))
        ctx.fillPath()

        guard let cgImage = ctx.makeImage() else { return nil }
        return CaptureItem.make(from: cgImage, source: .clipboard, backingScale: 2.0)
    }
}

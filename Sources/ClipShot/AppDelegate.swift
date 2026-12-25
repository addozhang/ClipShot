import AppKit
import Combine
import UniformTypeIdentifiers
import ClipShotCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private lazy var historyStore = HistoryStore(maxItems: 20, persistToDisk: settings.persistHistoryToDisk)
    private lazy var clipboardMonitor = ClipboardMonitor(settings: settings)
    private let folderWatcher = FolderWatcher()
    private lazy var overlayManager = OverlayManager(settings: settings)
    private let pinManager = PinWindowManager()
    private lazy var statusBarController = StatusBarController(settings: settings, historyStore: historyStore)

    private var editorControllers: [EditorWindowController] = []
    private var preferencesController: PreferencesWindowController?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        DragTempStorage.cleanup()
        setupWiring()
        clipboardMonitor.start()
        folderWatcher.configure(enabled: settings.isFolderWatchEnabled, folderPath: settings.watchedFolderPath)
        statusBarController.updateStatusIcon()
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

    private func openPreferences() {
        if preferencesController == nil {
            preferencesController = PreferencesWindowController(settings: settings, historyStore: historyStore)
        }
        preferencesController?.present()
    }
}

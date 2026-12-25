import AppKit
import ServiceManagement
import ClipShotCore

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu: NSMenu
    private let settings: AppSettings
    private let historyStore: HistoryStore

    var onEditClipboard: (() -> Void)?
    var onOpenFile: (() -> Void)?
    var onOpenHistoryItem: ((CaptureItem) -> Void)?
    var onOpenPreferences: (() -> Void)?

    init(settings: AppSettings, historyStore: HistoryStore) {
        self.settings = settings
        self.historyStore = historyStore
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.menu = NSMenu()
        super.init()

        menu.delegate = self
        statusItem.menu = menu
        updateStatusIcon()
    }

    func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let symbolName = settings.isMonitoringEnabled ? "crop" : "pause.circle"
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: L10n.appName)
        image?.isTemplate = true
        button.image = image
        button.toolTip = settings.isMonitoringEnabled ? L10n.appName : "\(L10n.appName) (\(L10n.monitoringPaused))"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        updateStatusIcon()

        let editClip = NSMenuItem(title: L10n.editClipboardImage, action: #selector(handleEditClipboard), keyEquivalent: "e")
        editClip.keyEquivalentModifierMask = [.command, .shift]
        editClip.target = self
        menu.addItem(editClip)

        let openFile = NSMenuItem(title: L10n.openImageFile, action: #selector(handleOpenFile), keyEquivalent: "o")
        openFile.target = self
        menu.addItem(openFile)

        menu.addItem(.separator())

        // Recent Captures submenu
        let recentParent = NSMenuItem(title: L10n.recentCaptures, action: nil, keyEquivalent: "")
        let recentMenu = NSMenu()
        if historyStore.items.isEmpty {
            let emptyItem = NSMenuItem(title: L10n.noRecentCaptures, action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            recentMenu.addItem(emptyItem)
        } else {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .short
            for item in historyStore.items {
                let title = "\(item.dimensionsText)  ·  \(formatter.localizedString(for: item.createdAt, relativeTo: Date()))"
                let entry = NSMenuItem(title: title, action: #selector(handleSelectHistory(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = item.id
                if let thumb = makeThumbnail(from: item.imageData) {
                    entry.image = thumb
                }
                recentMenu.addItem(entry)
            }
        }
        recentParent.submenu = recentMenu
        menu.addItem(recentParent)

        menu.addItem(.separator())

        let toggleTitle = settings.isMonitoringEnabled ? L10n.pauseMonitoring : L10n.resumeMonitoring
        let toggleItem = NSMenuItem(title: toggleTitle, action: #selector(handleToggleMonitoring), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let clearItem = NSMenuItem(title: L10n.clearHistory, action: #selector(handleClearHistory), keyEquivalent: "")
        clearItem.target = self
        clearItem.isEnabled = !historyStore.items.isEmpty
        menu.addItem(clearItem)

        menu.addItem(.separator())

        let loginItem = NSMenuItem(title: L10n.launchAtLogin, action: #selector(handleToggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(loginItem)

        let prefsItem = NSMenuItem(title: L10n.preferences, action: #selector(handleOpenPreferences), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.quit, action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func makeThumbnail(from pngData: Data) -> NSImage? {
        guard let cg = CaptureItem.decodeCGImage(from: pngData) else { return nil }
        let maxSide: CGFloat = 28
        let ratio = min(maxSide / CGFloat(max(cg.width, 1)), maxSide / CGFloat(max(cg.height, 1)), 1.0)
        let size = NSSize(width: max(12, round(CGFloat(cg.width) * ratio)), height: max(12, round(CGFloat(cg.height) * ratio)))
        let img = NSImage(cgImage: cg, size: size)
        return img
    }

    @objc private func handleEditClipboard() { onEditClipboard?() }
    @objc private func handleOpenFile() { onOpenFile?() }
    @objc private func handleOpenPreferences() { onOpenPreferences?() }
    @objc private func handleQuit() { NSApp.terminate(nil) }

    @objc private func handleToggleMonitoring() {
        settings.isMonitoringEnabled.toggle()
        updateStatusIcon()
    }

    @objc private func handleClearHistory() {
        historyStore.clearHistory()
    }

    @objc private func handleToggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            // Silently ignore if running unsigned outside Applications or disallowed.
        }
    }

    @objc private func handleSelectHistory(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let item = historyStore.item(with: id) else { return }
        onOpenHistoryItem?(item)
    }
}

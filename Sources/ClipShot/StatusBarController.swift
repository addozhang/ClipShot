import AppKit
import ServiceManagement
import ClipShotCore

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu: NSMenu
    private let settings: AppSettings
    private let historyStore: HistoryStore
    private let updater: AppUpdater

    var onEditClipboard: (() -> Void)?
    var onOpenFile: (() -> Void)?
    var onOpenHistoryItem: ((CaptureItem) -> Void)?
    var onOpenPreferences: (() -> Void)?

    init(settings: AppSettings, historyStore: HistoryStore, updater: AppUpdater) {
        self.settings = settings
        self.historyStore = historyStore
        self.updater = updater
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.menu = NSMenu()
        super.init()

        menu.delegate = self
        statusItem.menu = menu
        updateStatusIcon()
    }

    func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let isActive = settings.isMonitoringEnabled
        let description = isActive ? L10n.appName : "\(L10n.appName) — \(L10n.monitoringPaused)"
        let image = makeStatusBarIcon(isActive: isActive, accessibilityDescription: description)
        button.image = image
        button.imagePosition = .imageOnly
        button.toolTip = isActive ? L10n.appName : "\(L10n.appName) (\(L10n.monitoringPaused))"
    }

    private func makeStatusBarIcon(isActive: Bool, accessibilityDescription: String) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)

            let frame = CGRect(x: 2.25, y: 2.5, width: 13.5, height: 13.0)
            let arm: CGFloat = 3.7
            let r: CGFloat = 1.85
            let bracketPath = CGMutablePath()

            // Top-left bracket
            bracketPath.move(to: CGPoint(x: frame.minX, y: frame.maxY - arm))
            bracketPath.addArc(
                tangent1End: CGPoint(x: frame.minX, y: frame.maxY),
                tangent2End: CGPoint(x: frame.minX + arm, y: frame.maxY),
                radius: r
            )
            bracketPath.addLine(to: CGPoint(x: frame.minX + arm, y: frame.maxY))

            // Top-right bracket
            bracketPath.move(to: CGPoint(x: frame.maxX - arm, y: frame.maxY))
            bracketPath.addArc(
                tangent1End: CGPoint(x: frame.maxX, y: frame.maxY),
                tangent2End: CGPoint(x: frame.maxX, y: frame.maxY - arm),
                radius: r
            )
            bracketPath.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY - arm))

            // Bottom-right bracket
            bracketPath.move(to: CGPoint(x: frame.maxX, y: frame.minY + arm))
            bracketPath.addArc(
                tangent1End: CGPoint(x: frame.maxX, y: frame.minY),
                tangent2End: CGPoint(x: frame.maxX - arm, y: frame.minY),
                radius: r
            )
            bracketPath.addLine(to: CGPoint(x: frame.maxX - arm, y: frame.minY))

            // Bottom-left bracket
            bracketPath.move(to: CGPoint(x: frame.minX + arm, y: frame.minY))
            bracketPath.addArc(
                tangent1End: CGPoint(x: frame.minX, y: frame.minY),
                tangent2End: CGPoint(x: frame.minX, y: frame.minY + arm),
                radius: r
            )
            bracketPath.addLine(to: CGPoint(x: frame.minX, y: frame.minY + arm))

            // Base viewfinder + signature diagonal annotation vector arrow
            let inkAlpha: CGFloat = isActive ? 1.0 : 0.42
            ctx.saveGState()
            ctx.setStrokeColor(NSColor.black.withAlphaComponent(inkAlpha).cgColor)
            ctx.setFillColor(NSColor.black.withAlphaComponent(inkAlpha).cgColor)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            ctx.addPath(bracketPath)
            ctx.setLineWidth(1.35)
            ctx.strokePath()

            // Diagonal annotation arrow inside the viewfinder
            let tail = CGPoint(x: 6.1, y: 6.0)
            let tip = CGPoint(x: 12.1, y: 12.0)
            ctx.setLineWidth(1.4)
            ctx.move(to: tail)
            ctx.addLine(to: CGPoint(x: tip.x - 0.35, y: tip.y - 0.35))
            ctx.strokePath()

            // Crisp open dart chevron arrowhead
            ctx.move(to: CGPoint(x: tip.x - 3.35, y: tip.y))
            ctx.addLine(to: tip)
            ctx.addLine(to: CGPoint(x: tip.x, y: tip.y - 3.35))
            ctx.strokePath()

            // Subtle selection anchor dot at tail
            ctx.fillEllipse(in: CGRect(x: tail.x - 1.25, y: tail.y - 1.25, width: 2.5, height: 2.5))
            ctx.restoreGState()

            if !isActive {
                // Clear halo knockout so the pause bars read cleanly over the dimmed reticle
                let badgeCenter = CGPoint(x: 13.7, y: 4.5)
                let cutoutRect = CGRect(
                    x: badgeCenter.x - 4.0,
                    y: badgeCenter.y - 4.0,
                    width: 8.0,
                    height: 8.0
                )
                ctx.saveGState()
                ctx.setBlendMode(.clear)
                ctx.fillEllipse(in: cutoutRect)
                ctx.restoreGState()

                // Crisp high-contrast solid pause bars (two rounded vertical pills)
                ctx.saveGState()
                ctx.setFillColor(NSColor.black.cgColor)
                let barW: CGFloat = 1.55
                let barH: CGFloat = 5.0
                let gap: CGFloat = 1.45
                let leftBar = CGRect(
                    x: badgeCenter.x - gap * 0.5 - barW,
                    y: badgeCenter.y - barH * 0.5,
                    width: barW,
                    height: barH
                )
                let rightBar = CGRect(
                    x: badgeCenter.x + gap * 0.5,
                    y: badgeCenter.y - barH * 0.5,
                    width: barW,
                    height: barH
                )
                ctx.addPath(CGPath(roundedRect: leftBar, cornerWidth: barW * 0.5, cornerHeight: barW * 0.5, transform: nil))
                ctx.addPath(CGPath(roundedRect: rightBar, cornerWidth: barW * 0.5, cornerHeight: barW * 0.5, transform: nil))
                ctx.fillPath()
                ctx.restoreGState()
            }

            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityDescription
        return image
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

        let updateItem = NSMenuItem(title: L10n.checkForUpdates, action: #selector(handleCheckForUpdates), keyEquivalent: "")
        updateItem.target = self
        updateItem.isEnabled = updater.canCheckForUpdates
        menu.addItem(updateItem)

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
    @objc private func handleCheckForUpdates() { updater.checkForUpdates() }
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

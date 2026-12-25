import AppKit
import SwiftUI
import ServiceManagement
import ClipShotCore

struct PreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var historyStore: HistoryStore
    @State private var launchAtLogin = (SMAppService.mainApp.status == .enabled)
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section(L10n.sectionMonitoring) {
                Toggle(L10n.enableClipboardMonitoring, isOn: $settings.isMonitoringEnabled)

                Toggle(L10n.smartPureImageFilter, isOn: $settings.smartPureImageFilter)
                    .disabled(!settings.isMonitoringEnabled)

                Text(L10n.smartPureImageFilterHelp)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Divider()

                Toggle(L10n.enableFolderWatch, isOn: $settings.isFolderWatchEnabled)

                if settings.isFolderWatchEnabled {
                    HStack {
                        Text(L10n.folderLabel)
                        Spacer()
                        Text(settings.watchedFolderPath)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button(L10n.chooseFolder) {
                            chooseFolder()
                        }
                    }
                }
            }

            Section(L10n.sectionOverlay) {
                Picker(L10n.overlayCornerLabel, selection: $settings.overlayCorner) {
                    ForEach(OverlayCorner.allCases) { corner in
                        Text(corner.displayName).tag(corner)
                    }
                }

                Picker(L10n.autoDismissLabel, selection: $settings.overlayAutoDismissSeconds) {
                    Text(L10n.secondsFormat(4)).tag(4.0)
                    Text(L10n.secondsFormat(6)).tag(6.0)
                    Text(L10n.secondsFormat(10)).tag(10.0)
                    Text(L10n.neverDismiss).tag(0.0)
                }
            }

            Section(L10n.sectionEditorExport) {
                Picker(L10n.defaultScaleLabel, selection: $settings.defaultExportScale) {
                    ForEach(ExportScale.allCases) { scale in
                        Text(scale.rawValue).tag(scale)
                    }
                }
                .pickerStyle(.segmented)

                Picker(L10n.defaultFormatLabel, selection: $settings.defaultExportFormat) {
                    ForEach(ExportFormat.allCases) { format in
                        Text(format.displayName).tag(format)
                    }
                }
                .pickerStyle(.segmented)

                if settings.defaultExportFormat == .jpeg {
                    HStack {
                        Text(L10n.jpegQualityLabel)
                        Slider(value: $settings.jpegQuality, in: 0.4...1.0)
                        Text("\(Int(round(settings.jpegQuality * 100)))%")
                            .font(.caption.monospaced())
                            .frame(width: 36, alignment: .trailing)
                    }
                }

                Toggle(L10n.closeAfterCopyLabel, isOn: $settings.closeEditorAfterCopy)
            }

            Section(L10n.sectionPrivacyHistory) {
                Toggle(L10n.persistHistoryLabel, isOn: $settings.persistHistoryToDisk)
                    .onChange(of: settings.persistHistoryToDisk) { _, enabled in
                        historyStore.setPersistToDisk(enabled)
                    }

                Text(L10n.persistHistoryHelp)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack {
                    Text("\(L10n.historyCountLabel): \(L10n.itemCount(historyStore.items.count))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.clearHistory, role: .destructive) {
                        historyStore.clearHistory()
                    }
                    .disabled(historyStore.items.isEmpty)
                }
            }

            Section(L10n.sectionGeneral) {
                Toggle(L10n.launchAtLogin, isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        setLaunchAtLogin(enabled)
                    }

                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Label(L10n.zeroPermissionTitle, systemImage: "checkmark.shield.fill")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.green)
                    Text(L10n.zeroPermissionDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 560)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: (settings.watchedFolderPath as NSString).expandingTildeInPath)
        if panel.runModal() == .OK, let url = panel.url {
            settings.watchedFolderPath = url.path
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLoginError = error.localizedDescription
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }
}

@MainActor
final class PreferencesWindowController: NSWindowController {
    init(settings: AppSettings, historyStore: HistoryStore) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 560),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.preferencesTitle
        window.isReleasedWhenClosed = false
        window.center()
        window.contentView = NSHostingView(rootView: PreferencesView(settings: settings, historyStore: historyStore))
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

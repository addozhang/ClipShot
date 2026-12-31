import AppKit
import SwiftUI
import ServiceManagement
import ClipShotCore

enum PreferencesTab: String, CaseIterable, Identifiable {
    case general
    case monitoring
    case overlay
    case editor
    case shortcuts
    case privacy

    var id: String { rawValue }

    var sidebarTitle: String {
        switch self {
        case .general: return L10n.sidebarGeneral
        case .monitoring: return L10n.sidebarMonitoring
        case .overlay: return L10n.sidebarOverlay
        case .editor: return L10n.sidebarEditor
        case .shortcuts: return L10n.sidebarShortcuts
        case .privacy: return L10n.sidebarPrivacy
        }
    }

    var title: String {
        switch self {
        case .general: return L10n.sectionGeneral
        case .monitoring: return L10n.sectionMonitoring
        case .overlay: return L10n.sectionOverlay
        case .editor: return L10n.sectionEditorExport
        case .shortcuts: return L10n.sectionShortcuts
        case .privacy: return L10n.sectionPrivacyHistory
        }
    }

    var subtitle: String {
        switch self {
        case .general: return L10n.subtitleGeneral
        case .monitoring: return L10n.subtitleMonitoring
        case .overlay: return L10n.subtitleOverlay
        case .editor: return L10n.subtitleEditor
        case .shortcuts: return L10n.subtitleShortcuts
        case .privacy: return L10n.subtitlePrivacy
        }
    }

    var systemImage: String {
        switch self {
        case .general: return "gearshape.fill"
        case .monitoring: return "doc.on.clipboard.fill"
        case .overlay: return "rectangle.inset.bottomleft.filled"
        case .editor: return "slider.horizontal.3"
        case .shortcuts: return "command"
        case .privacy: return "lock.shield.fill"
        }
    }

    var gradientColors: [Color] {
        switch self {
        case .general:
            return [Color(red: 0.30, green: 0.62, blue: 1.0), Color(red: 0.12, green: 0.42, blue: 0.96)]
        case .monitoring:
            return [Color(red: 0.46, green: 0.44, blue: 1.0), Color(red: 0.30, green: 0.25, blue: 0.90)]
        case .overlay:
            return [Color(red: 1.0, green: 0.64, blue: 0.22), Color(red: 0.95, green: 0.42, blue: 0.08)]
        case .editor:
            return [Color(red: 1.0, green: 0.42, blue: 0.52), Color(red: 0.91, green: 0.20, blue: 0.34)]
        case .shortcuts:
            return [Color(red: 0.20, green: 0.78, blue: 0.86), Color(red: 0.06, green: 0.56, blue: 0.74)]
        case .privacy:
            return [Color(red: 0.26, green: 0.84, blue: 0.48), Color(red: 0.10, green: 0.64, blue: 0.32)]
        }
    }
}

final class PreferencesNavigationModel: ObservableObject {
    @Published var selectedTab: PreferencesTab = .general
}

private struct SidebarIconBadge: View {
    let tab: PreferencesTab
    var size: CGFloat = 24

    var body: some View {
        let cornerRadius = size * 0.28
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: tab.gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                )
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.6)
            Image(systemName: tab.systemImage)
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: tab.gradientColors.last?.opacity(0.28) ?? .clear, radius: size * 0.15, y: size * 0.06)
    }
}

// MARK: - Tahoe Surface Helpers

private struct TahoeCard<Content: View>: View {
    var title: String? = nil
    var padding: CGFloat = 14
    var spacing: CGFloat = 10
    @ViewBuilder var content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            if let title {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            VStack(alignment: .leading, spacing: spacing) {
                content()
            }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(cardBorderGradient, lineWidth: 0.8)
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.045),
                radius: colorScheme == .dark ? 8 : 6,
                y: 2
            )
        }
    }

    private var cardBackground: some ShapeStyle {
        if colorScheme == .dark {
            return AnyShapeStyle(Color.white.opacity(0.055))
        }
        return AnyShapeStyle(Color.white.opacity(0.68))
    }

    private var cardBorderGradient: LinearGradient {
        if colorScheme == .dark {
            return LinearGradient(
                colors: [Color.white.opacity(0.14), Color.white.opacity(0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [Color.white.opacity(0.9), Color.black.opacity(0.075)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct TahoeGlassPillModifier: ViewModifier {
    var tint: Color? = nil

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(tint.map { .regular.tint($0.opacity(0.18)) } ?? .regular, in: Capsule())
        } else {
            fallbackBody(content: content)
        }
        #else
        fallbackBody(content: content)
        #endif
    }

    private func fallbackBody(content: Content) -> some View {
        content
            .background {
                ZStack {
                    Capsule().fill(.ultraThinMaterial)
                    if let tint {
                        Capsule().fill(tint.opacity(0.12))
                    }
                }
            }
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7)
            )
    }
}

private struct KeycapBadge: View {
    let keys: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(verbatim: keys)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary.opacity(0.9))
            .padding(.horizontal, keys.count == 1 ? 6 : 7)
            .frame(minWidth: 22, minHeight: 21)
            .background(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color.white.opacity(0.16), Color.white.opacity(0.08)]
                        : [Color.white.opacity(0.98), Color(white: 0.93)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.20) : Color.black.opacity(0.14),
                        lineWidth: 0.75
                    )
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08),
                radius: 1,
                y: 1
            )
    }
}

// MARK: - Main Preferences View

struct PreferencesView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var historyStore: HistoryStore
    @ObservedObject var updater: AppUpdater
    @ObservedObject var navModel: PreferencesNavigationModel
    let onPreviewOverlay: () -> Void

    @State private var launchAtLogin = (SMAppService.mainApp.status == .enabled)
    @State private var launchAtLoginError: String?
    @State private var showResetConfirmation = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            sidebarContent
                .frame(width: 208)
                .frame(maxHeight: .infinity)
                .background(sidebarBackdrop)

            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08))
                .frame(width: 1)

            ZStack {
                detailBackdrop
                VStack(alignment: .leading, spacing: 0) {
                    detailHeader(for: navModel.selectedTab)
                    ScrollView(.vertical, showsIndicators: false) {
                        detailContent(for: navModel.selectedTab)
                            .padding(.horizontal, 24)
                            .padding(.top, 8)
                            .padding(.bottom, 18)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 740, idealWidth: 780, minHeight: 540, idealHeight: 564)
        .ignoresSafeArea(.container, edges: .top)
    }

    // MARK: - Sidebar

    private var sidebarBackdrop: some View {
        Group {
            if colorScheme == .dark {
                Color(red: 0.14, green: 0.15, blue: 0.17).opacity(0.88)
                    .background(.ultraThinMaterial)
            } else {
                Color(red: 0.94, green: 0.945, blue: 0.96).opacity(0.85)
                    .background(.ultraThinMaterial)
            }
        }
    }

    private var sidebarContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Reserve clean header space for native window traffic lights
            Color.clear.frame(height: 46)

            VStack(spacing: 3) {
                ForEach(PreferencesTab.allCases) { tab in
                    SidebarTabRow(
                        tab: tab,
                        isSelected: navModel.selectedTab == tab,
                        action: {
                            withAnimation(.easeInOut(duration: 0.14)) {
                                navModel.selectedTab = tab
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 12)

            Spacer()

            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.07))
                .frame(height: 0.5)
                .padding(.horizontal, 14)

            HStack(spacing: 7) {
                Circle()
                    .fill(settings.isMonitoringEnabled ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                    .shadow(
                        color: (settings.isMonitoringEnabled ? Color.green : Color.orange).opacity(0.55),
                        radius: 3
                    )
                Text(settings.isMonitoringEnabled ? L10n.monitoringActiveStatus : L10n.monitoringPaused)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 6)
                Text(verbatim: "v\(appVersion)")
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private var detailBackdrop: some View {
        Group {
            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.11, green: 0.12, blue: 0.14),
                        Color(red: 0.09, green: 0.10, blue: 0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.965, green: 0.970, blue: 0.985),
                        Color(red: 0.945, green: 0.950, blue: 0.968)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .ignoresSafeArea()
    }

    // MARK: - Detail Header

    private func detailHeader(for tab: PreferencesTab) -> some View {
        HStack(spacing: 13) {
            SidebarIconBadge(tab: tab, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(tab.title)
                    .font(.system(size: 20, weight: .bold))
                Text(tab.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func detailContent(for tab: PreferencesTab) -> some View {
        switch tab {
        case .general:
            generalPane
        case .monitoring:
            monitoringPane
        case .overlay:
            overlayPane
        case .editor:
            editorPane
        case .shortcuts:
            shortcutsPane
        case .privacy:
            privacyPane
        }
    }

    // MARK: - General Pane

    private var generalPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            TahoeCard(padding: 16) {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 62, height: 62)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(L10n.appName)
                                .font(.system(size: 18, weight: .bold))
                            Text(verbatim: "v\(appVersion)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .modifier(TahoeGlassPillModifier())
                        }
                        Text(L10n.appHeroSubtitle)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                        Label(L10n.badgeZeroPermissions, systemImage: "checkmark.shield.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .modifier(TahoeGlassPillModifier(tint: .green))
                            .padding(.top, 1)
                    }
                    Spacer()
                }
            }

            TahoeCard(title: L10n.sectionStartup) {
                HStack {
                    Label(L10n.launchAtLogin, systemImage: "power")
                        .font(.system(size: 13))
                    Spacer()
                    Toggle("", isOn: $launchAtLogin)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .onChange(of: launchAtLogin) { _, enabled in
                            setLaunchAtLogin(enabled)
                        }
                }

                if let launchAtLoginError {
                    Text(launchAtLoginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            TahoeCard(title: L10n.sectionUpdates) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(L10n.autoCheckUpdates, systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13))
                        Text(L10n.autoCheckUpdatesHelp)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Toggle("", isOn: $updater.automaticallyChecksForUpdates)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }

                Divider().opacity(0.45)

                HStack {
                    Text(verbatim: "\(L10n.versionLabel) \(appVersion)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        updater.checkForUpdates()
                    } label: {
                        Label(L10n.checkForUpdates, systemImage: "arrow.down.circle")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .controlSize(.small)
                    .disabled(!updater.canCheckForUpdates)
                }
            }

            TahoeCard(title: L10n.zeroPermissionTitle) {
                HStack(alignment: .top, spacing: 11) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.green)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 9) {
                        Text(L10n.zeroPermissionDetail)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 8) {
                            Text(L10n.quickCaptureHint)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.tertiary)
                            KeycapBadge(keys: "⌘⌃⇧4")
                            KeycapBadge(keys: "⌘⌃⇧3")
                            KeycapBadge(keys: "⌘⇧5")
                        }
                    }
                }
            }
        }
    }

    // MARK: - Monitoring Pane

    private var monitoringPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            TahoeCard(title: L10n.sectionClipboard) {
                HStack {
                    Text(L10n.enableClipboardMonitoring)
                        .font(.system(size: 13))
                    Spacer()
                    Toggle("", isOn: $settings.isMonitoringEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }

                Divider().opacity(0.45)

                HStack {
                    Text(L10n.smartPureImageFilter)
                        .font(.system(size: 13))
                        .foregroundStyle(settings.isMonitoringEnabled ? .primary : .secondary)
                    Spacer()
                    Toggle("", isOn: $settings.smartPureImageFilter)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .disabled(!settings.isMonitoringEnabled)
                }

                Text(L10n.smartPureImageFilterHelp)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider().opacity(0.45)

                VStack(alignment: .leading, spacing: 7) {
                    Text(L10n.filterExamplesLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)

                    HStack(spacing: 8) {
                        FilterRuleChip(
                            allowed: true,
                            label: L10n.chipScreenshotTrigger,
                            dimmed: !settings.isMonitoringEnabled
                        )
                        FilterRuleChip(
                            allowed: !settings.smartPureImageFilter,
                            label: L10n.chipWebImageSkipped,
                            dimmed: !settings.isMonitoringEnabled
                        )
                        FilterRuleChip(
                            allowed: !settings.smartPureImageFilter,
                            label: L10n.chipFinderFileSkipped,
                            dimmed: !settings.isMonitoringEnabled
                        )
                        Spacer(minLength: 0)
                    }
                }
            }

            TahoeCard(title: L10n.sectionFolderWatch) {
                HStack {
                    Text(L10n.enableFolderWatch)
                        .font(.system(size: 13))
                    Spacer()
                    Toggle("", isOn: $settings.isFolderWatchEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }

                if settings.isFolderWatchEnabled {
                    Divider().opacity(0.45)

                    HStack(spacing: 10) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.accentColor)
                        Text(abbreviateHomePath(settings.watchedFolderPath))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button(L10n.revealInFinder) {
                            revealPathInFinder(settings.watchedFolderPath)
                        }
                        .controlSize(.small)
                        Button(L10n.chooseFolder) {
                            chooseFolder()
                        }
                        .controlSize(.small)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: settings.isFolderWatchEnabled)
        }
    }

    // MARK: - Overlay Pane

    private var overlayPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            TahoeCard(title: L10n.overlayCornerLabel, padding: 14) {
                VStack(spacing: 10) {
                    ScreenCornerPicker(selectedCorner: $settings.overlayCorner)
                        .frame(maxWidth: .infinity)

                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Text(L10n.selectedCornerLabel)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Text(settings.overlayCorner.displayName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3.5)
                        .modifier(TahoeGlassPillModifier(tint: .accentColor))

                        Spacer()

                        Text(L10n.pausedOnHoverHint)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            TahoeCard(title: L10n.sectionBehavior) {
                HStack(spacing: 14) {
                    Text(L10n.autoDismissLabel)
                        .font(.system(size: 13))
                    Spacer()
                    Picker("", selection: $settings.overlayAutoDismissSeconds) {
                        Text(L10n.secondsFormat(4)).tag(4.0)
                        Text(L10n.secondsFormat(6)).tag(6.0)
                        Text(L10n.secondsFormat(10)).tag(10.0)
                        Text(L10n.neverDismiss).tag(0.0)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 248)
                }

                Divider().opacity(0.45)

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.previewOverlay)
                            .font(.system(size: 13, weight: .medium))
                        Text(L10n.previewOverlayHelp)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    PreviewOverlayButton(label: L10n.previewOverlay, action: onPreviewOverlay)
                }
            }
        }
    }

    // MARK: - Editor & Export Pane

    private var editorPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            TahoeCard(title: L10n.sectionExport) {
                HStack {
                    Text(L10n.defaultScaleLabel)
                        .font(.system(size: 13))
                    Spacer()
                    Picker("", selection: $settings.defaultExportScale) {
                        ForEach(ExportScale.allCases) { scale in
                            Text(scale.rawValue).tag(scale)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 150)
                }

                Divider().opacity(0.45)

                HStack {
                    Text(L10n.defaultFormatLabel)
                        .font(.system(size: 13))
                    Spacer()
                    Picker("", selection: $settings.defaultExportFormat) {
                        ForEach(ExportFormat.allCases) { format in
                            Text(format.displayName).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 150)
                }

                if settings.defaultExportFormat == .jpeg {
                    Divider().opacity(0.45)
                    HStack(spacing: 12) {
                        Text(L10n.jpegQualityLabel)
                            .font(.system(size: 13))
                        Slider(value: $settings.jpegQuality, in: 0.4...1.0)
                        Text(verbatim: "\(Int(round(settings.jpegQuality * 100)))%")
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }

                Divider().opacity(0.45)

                HStack {
                    Text(L10n.closeAfterCopyLabel)
                        .font(.system(size: 13))
                    Spacer()
                    Toggle("", isOn: $settings.closeEditorAfterCopy)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
            .animation(.easeInOut(duration: 0.18), value: settings.defaultExportFormat)

            TahoeCard(title: L10n.sectionRememberedState) {
                Text(L10n.rememberedOptionsNote)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    if showResetConfirmation {
                        Label(L10n.resetDoneHint, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3)
                            .modifier(TahoeGlassPillModifier(tint: .green))
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    }
                    Spacer()
                    Button(L10n.resetEditorDefaults) {
                        settings.resetEditorDefaults()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showResetConfirmation = true
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showResetConfirmation = false
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Shortcuts Pane

    private var shortcutsPane: some View {
        VStack(alignment: .leading, spacing: 10) {
            TahoeCard(title: L10n.shortcutsToolsSection, padding: 10, spacing: 5) {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8),
                        GridItem(.flexible(), spacing: 8)
                    ],
                    spacing: 5
                ) {
                    toolShortcutCell(icon: "cursorarrow", label: L10n.shortcutShortSelect, key: "V")
                    toolShortcutCell(icon: "arrow.up.right", label: L10n.shortcutShortArrow, key: "A")
                    toolShortcutCell(icon: "rectangle", label: L10n.shortcutShortRect, key: "R")
                    toolShortcutCell(icon: "circle", label: L10n.shortcutShortEllipse, key: "O")
                    toolShortcutCell(icon: "line.diagonal", label: L10n.shortcutShortLine, key: "L")
                    toolShortcutCell(icon: "pencil.tip", label: L10n.shortcutShortPen, key: "P")
                    toolShortcutCell(icon: "highlighter", label: L10n.shortcutShortHighlighter, key: "H")
                    toolShortcutCell(icon: "textformat", label: L10n.shortcutShortText, key: "T")
                    toolShortcutCell(icon: "checkerboard.rectangle", label: L10n.shortcutShortRedact, key: "B")
                    toolShortcutCell(icon: "1.circle.fill", label: L10n.shortcutShortStep, key: "N")
                    toolShortcutCell(icon: "flashlight.on.fill", label: L10n.shortcutShortSpotlight, key: "S")
                    toolShortcutCell(icon: "crop", label: L10n.shortcutShortCrop, key: "C")
                }
            }

            HStack(alignment: .top, spacing: 10) {
                TahoeCard(title: L10n.shortcutsEditingSection, padding: 11, spacing: 7) {
                    shortcutRow(label: L10n.shortcutCopyExport, keys: "⌘C")
                    shortcutRow(label: L10n.shortcutSaveFile, keys: "⌘S")
                    shortcutRow(label: L10n.shortcutUndoAction, keys: "⌘Z")
                    shortcutRow(label: L10n.shortcutRedoAction, keys: "⌘⇧Z")
                    shortcutRow(label: L10n.shortcutDeleteItem, keys: "⌫")
                    shortcutRow(label: L10n.shortcutApplyCrop, keys: "↩")
                }

                VStack(spacing: 10) {
                    TahoeCard(title: L10n.shortcutsCanvasSection, padding: 11, spacing: 6) {
                        shortcutRow(label: L10n.shortcutNudge1, keys: "↑↓←→")
                        shortcutRow(label: L10n.shortcutNudge10, keys: "⇧+Arrow")
                        shortcutRow(label: L10n.shortcutZoom, keys: "⌘+Scroll")
                        shortcutRow(label: L10n.shortcutPan, keys: "Space+Drag")
                    }

                    TahoeCard(title: L10n.shortcutsPinSystemSection, padding: 11, spacing: 6) {
                        shortcutRow(label: L10n.areaToClipboard, keys: "⌘⌃⇧4")
                        shortcutRow(label: L10n.shortcutPinEdit, keys: "2×Click")
                        shortcutRow(label: L10n.shortcutCancelEsc, keys: "Esc")
                    }
                }
            }
        }
    }

    private func toolShortcutCell(icon: String, label: String, key: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 14)
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 2)
            KeycapBadge(keys: key)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func shortcutRow(label: String, keys: String) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.primary.opacity(0.88))
                .lineLimit(1)
            Spacer(minLength: 4)
            KeycapBadge(keys: keys)
        }
    }

    // MARK: - Privacy & History Pane

    private var privacyPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            TahoeCard(title: L10n.sectionStorage) {
                HStack {
                    Text(L10n.persistHistoryLabel)
                        .font(.system(size: 13))
                    Spacer()
                    Toggle("", isOn: $settings.persistHistoryToDisk)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .onChange(of: settings.persistHistoryToDisk) { _, enabled in
                            historyStore.setPersistToDisk(enabled)
                        }
                }

                Text(L10n.persistHistoryHelp)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if settings.persistHistoryToDisk {
                    Divider().opacity(0.45)
                    HStack(spacing: 8) {
                        Image(systemName: "internaldrive")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        Text(verbatim: "~/Library/Caches/app.solocraft.clipshot/history/")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button(L10n.revealInFinder) {
                            revealPathInFinder(HistoryStore.defaultCacheDirectory.path)
                        }
                        .controlSize(.small)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: settings.persistHistoryToDisk)

            TahoeCard(title: L10n.recentCaptures) {
                HStack {
                    Text(L10n.historyCountLabel)
                        .font(.system(size: 13))
                    Spacer()
                    Text(L10n.itemCount(historyStore.items.count))
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .modifier(TahoeGlassPillModifier())
                }

                Divider().opacity(0.45)

                HStack {
                    Spacer()
                    Button(L10n.clearHistory, role: .destructive) {
                        historyStore.clearHistory()
                    }
                    .disabled(historyStore.items.isEmpty)
                }
            }

            HStack(spacing: 9) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.green)
                Text(L10n.privacySummaryNote)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.green.opacity(0.20), lineWidth: 0.7)
            )
        }
    }

    // MARK: - Helpers

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    private func abbreviateHomePath(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    private func revealPathInFinder(_ path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: expanded, isDirectory: true)
        if !FileManager.default.fileExists(atPath: expanded) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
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

// MARK: - Filter Rule Chip

private struct FilterRuleChip: View {
    let allowed: Bool
    let label: String
    var dimmed: Bool = false

    var body: some View {
        HStack(spacing: 4.5) {
            Image(systemName: allowed ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(allowed ? Color.green : Color.secondary.opacity(0.85))
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(allowed ? .primary : .secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .modifier(TahoeGlassPillModifier(tint: allowed ? .green : nil))
        .opacity(dimmed ? 0.48 : 1.0)
        .animation(.easeInOut(duration: 0.16), value: allowed)
    }
}

// MARK: - Preview Overlay Button

private struct PreviewOverlayButton: View {
    let label: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5.5) {
                Image(systemName: "rectangle.on.rectangle.angled")
                    .font(.system(size: 11, weight: .semibold))
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .background(
                LinearGradient(
                    colors: [
                        Color.accentColor.opacity(isHovered ? 1.0 : 0.92),
                        Color.accentColor.opacity(isHovered ? 0.86 : 0.78)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(isHovered ? 0.42 : 0.24), lineWidth: 0.7)
            )
            .shadow(color: Color.accentColor.opacity(isHovered ? 0.34 : 0.18), radius: isHovered ? 7 : 4, y: 2)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
    }
}

// MARK: - Interactive Miniature macOS Display Corner Picker

private struct ScreenCornerPicker: View {
    @Binding var selectedCorner: OverlayCorner
    @State private var hoveredCorner: OverlayCorner?

    var body: some View {
        ZStack {
            // Outer glass bezel
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.19, green: 0.40, blue: 0.72).opacity(0.30),
                            Color(red: 0.48, green: 0.30, blue: 0.68).opacity(0.24),
                            Color(red: 0.14, green: 0.56, blue: 0.66).opacity(0.26)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    // Subtle soft radial highlight mimicking macOS 26 Tahoe wallpaper glow
                    RadialGradient(
                        colors: [
                            Color.white.opacity(0.26),
                            Color.clear
                        ],
                        center: .top,
                        startRadius: 8,
                        endRadius: 210
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.65), Color.primary.opacity(0.18)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.4
                        )
                )
                .shadow(color: Color.black.opacity(0.10), radius: 10, y: 4)

            // Subtle macOS menu bar & floating glass Dock
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    Circle().fill(Color.primary.opacity(0.24)).frame(width: 4, height: 4)
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.primary.opacity(0.16)).frame(width: 24, height: 3.5)
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.primary.opacity(0.12)).frame(width: 18, height: 3.5)
                    Spacer()
                    Circle().fill(Color.primary.opacity(0.18)).frame(width: 3.5, height: 3.5)
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.primary.opacity(0.18)).frame(width: 22, height: 3.5)
                }
                .padding(.horizontal, 10)
                .frame(height: 14)
                .background(Color.white.opacity(0.24))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 15, topTrailingRadius: 15))

                Spacer()

                // Floating glass Dock pill
                HStack(spacing: 5) {
                    ForEach(0..<6, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                            .fill(index == 2 ? Color.accentColor.opacity(0.72) : Color.primary.opacity(0.18))
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.6))
                .padding(.bottom, 6)
            }

            // 4 clickable corner preview cards
            VStack {
                HStack {
                    cornerTile(.topLeft)
                    Spacer()
                    cornerTile(.topRight)
                }
                Spacer()
                HStack {
                    cornerTile(.bottomLeft)
                    Spacer()
                    cornerTile(.bottomRight)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 23)
            .padding(.bottom, 26)
        }
        .frame(width: 356, height: 178)
    }

    private func cornerTile(_ corner: OverlayCorner) -> some View {
        let isSelected = selectedCorner == corner
        let isHovered = hoveredCorner == corner
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                selectedCorner = corner
            }
        } label: {
            VStack(spacing: 3.5) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            isSelected
                                ? Color.accentColor
                                : Color.white.opacity(isHovered ? 0.42 : 0.22)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    isSelected
                                        ? Color.white.opacity(0.75)
                                        : Color.white.opacity(isHovered ? 0.55 : 0.28),
                                    lineWidth: isSelected ? 1.1 : 0.8
                                )
                        )
                        .shadow(
                            color: isSelected ? Color.accentColor.opacity(0.42) : .clear,
                            radius: 7,
                            y: 2.5
                        )

                    // Tiny card thumbnail + button bar inside preview rectangle
                    VStack(spacing: 2.5) {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(isSelected ? Color.white.opacity(0.42) : Color.primary.opacity(0.14))
                            .frame(height: 18)
                        HStack(spacing: 2.5) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(isSelected ? Color.white.opacity(0.85) : Color.primary.opacity(0.22))
                                .frame(height: 5)
                            Circle()
                                .fill(isSelected ? Color.white.opacity(0.55) : Color.primary.opacity(0.16))
                                .frame(width: 5, height: 5)
                            Circle()
                                .fill(isSelected ? Color.white.opacity(0.55) : Color.primary.opacity(0.16))
                                .frame(width: 5, height: 5)
                        }
                    }
                    .padding(4.5)
                }
                .frame(width: 68, height: 36)
                .scaleEffect(isSelected ? 1.04 : (isHovered ? 1.02 : 1.0))

                Text(corner.displayName)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                hoveredCorner = hovering ? corner : (hoveredCorner == corner ? nil : hoveredCorner)
            }
        }
    }
}

// MARK: - Sidebar Tab Row

private struct SidebarTabRow: View {
    let tab: PreferencesTab
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                SidebarIconBadge(tab: tab, size: 23)
                Text(tab.sidebarTitle)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(Color.primary.opacity(isSelected ? 1.0 : 0.84))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(rowBackground, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(
                        isSelected
                            ? (colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.06))
                            : .clear,
                        lineWidth: 0.6
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }

    private var rowBackground: Color {
        if isSelected {
            return colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.085)
        }
        if isHovered {
            return colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.04)
        }
        return .clear
    }
}

// MARK: - Window Controller

@MainActor
final class PreferencesWindowController: NSWindowController {
    private let navModel = PreferencesNavigationModel()

    init(
        settings: AppSettings,
        historyStore: HistoryStore,
        updater: AppUpdater,
        onPreviewOverlay: @escaping () -> Void
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 564),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.preferencesTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unified
        window.minSize = NSSize(width: 740, height: 540)
        window.isReleasedWhenClosed = false
        window.center()

        let hosting = NSHostingView(
            rootView: PreferencesView(
                settings: settings,
                historyStore: historyStore,
                updater: updater,
                navModel: navModel,
                onPreviewOverlay: onPreviewOverlay
            )
        )
        window.contentView = hosting
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func selectTab(_ tab: PreferencesTab) {
        navModel.selectedTab = tab
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

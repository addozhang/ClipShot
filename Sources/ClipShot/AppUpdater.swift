import AppKit
import Foundation
import Sparkle

@MainActor
final class AppUpdater: NSObject, ObservableObject {
    private let controller: SPUStandardUpdaterController
    private var canCheckObservation: NSKeyValueObservation?

    @Published var automaticallyChecksForUpdates: Bool {
        didSet {
            guard controller.updater.automaticallyChecksForUpdates != automaticallyChecksForUpdates else { return }
            controller.updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        }
    }

    @Published private(set) var canCheckForUpdates: Bool = false

    override init() {
        let isBundledApp = Bundle.main.bundlePath.hasSuffix(".app")
        controller = SPUStandardUpdaterController(
            startingUpdater: isBundledApp,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        controller.updater.automaticallyDownloadsUpdates = false
        automaticallyChecksForUpdates = controller.updater.automaticallyChecksForUpdates
        canCheckForUpdates = isBundledApp && controller.updater.canCheckForUpdates
        super.init()

        if isBundledApp {
            canCheckObservation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
                let canCheck = updater.canCheckForUpdates
                Task { @MainActor [weak self] in
                    self?.canCheckForUpdates = canCheck
                }
            }
        }
    }

    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
}

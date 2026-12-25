import Foundation
import AppKit
import ClipShotCore

@MainActor
final class FolderWatcher {
    private static let supportedExtensions: Set<String> = ["png", "jpg", "jpeg", "tiff", "tif", "heic"]

    private var fileDescriptor: Int32 = -1
    private var dispatchSource: DispatchSourceFileSystemObject?
    private var watchedURL: URL?
    private var knownFilenames: Set<String> = []
    private var pendingFilenames: Set<String> = []
    private var isEnabled: Bool = false

    var onCapture: ((CaptureItem) -> Void)?

    func configure(enabled: Bool, folderPath: String) {
        let targetURL = URL(fileURLWithPath: (folderPath as NSString).expandingTildeInPath, isDirectory: true)
        if enabled == isEnabled && watchedURL == targetURL {
            return
        }
        stop()
        isEnabled = enabled
        guard enabled else { return }

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: targetURL.path, isDirectory: &isDir), isDir.boolValue else {
            watchedURL = targetURL
            return
        }

        let fd = open(targetURL.path, O_EVTONLY)
        guard fd >= 0 else { return }

        watchedURL = targetURL
        fileDescriptor = fd
        knownFilenames = Set((try? FileManager.default.contentsOfDirectory(atPath: targetURL.path)) ?? [])

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.handleDirectoryChange()
        }
        source.setCancelHandler { [fd] in
            close(fd)
        }
        dispatchSource = source
        source.resume()
    }

    func stop() {
        if let source = dispatchSource {
            source.cancel()
            dispatchSource = nil
        } else if fileDescriptor >= 0 {
            close(fileDescriptor)
        }
        fileDescriptor = -1
        watchedURL = nil
        knownFilenames.removeAll()
        pendingFilenames.removeAll()
    }

    private func handleDirectoryChange() {
        guard isEnabled, let watchedURL else { return }
        let currentFiles = Set((try? FileManager.default.contentsOfDirectory(atPath: watchedURL.path)) ?? [])
        let newFiles = currentFiles.subtracting(knownFilenames)
        knownFilenames = currentFiles

        for filename in newFiles {
            guard !filename.hasPrefix(".") else { continue }
            let fileURL = watchedURL.appendingPathComponent(filename)
            let ext = fileURL.pathExtension.lowercased()
            guard Self.supportedExtensions.contains(ext) else { continue }
            guard !pendingFilenames.contains(filename) else { continue }

            pendingFilenames.insert(filename)
            // Give macOS ~150ms to flush the screenshot file completely.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self else { return }
                self.pendingFilenames.remove(filename)
                guard let data = try? Data(contentsOf: fileURL) else { return }
                let scale = Double(NSScreen.main?.backingScaleFactor ?? 2.0)
                if let capture = CaptureItem.make(from: data, source: .watchedFolder(fileURL), backingScale: scale) {
                    self.onCapture?(capture)
                }
            }
        }
    }
}

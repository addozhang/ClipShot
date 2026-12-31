import Foundation

private struct PersistedHistoryEntry: Codable {
    let id: UUID
    let createdAt: Date
    let source: CaptureSource
    let filename: String
    let pixelWidth: Int
    let pixelHeight: Int
    let backingScale: Double
    let contentHash: String
}

@MainActor
public final class HistoryStore: ObservableObject {
    @Published public private(set) var items: [CaptureItem] = []

    public let maxItems: Int
    public let cacheDirectory: URL
    public let deduplicationWindow: TimeInterval

    private var persistToDisk: Bool
    private let fileManager: FileManager

    public nonisolated static var defaultCacheDirectory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches")
        return caches.appendingPathComponent("app.solocraft.clipshot/history", isDirectory: true)
    }

    public init(
        maxItems: Int = 20,
        persistToDisk: Bool = false,
        cacheDirectory: URL = HistoryStore.defaultCacheDirectory,
        deduplicationWindow: TimeInterval = 2.0,
        fileManager: FileManager = .default
    ) {
        self.maxItems = maxItems
        self.persistToDisk = persistToDisk
        self.cacheDirectory = cacheDirectory
        self.deduplicationWindow = deduplicationWindow
        self.fileManager = fileManager

        if persistToDisk {
            loadFromDisk()
        }
    }

    public func setPersistToDisk(_ enabled: Bool) {
        guard persistToDisk != enabled else { return }
        persistToDisk = enabled
        if enabled {
            saveToDisk()
        } else {
            removeDiskCache()
        }
    }

    /// Inserts a capture at the front if it is not a duplicate within `deduplicationWindow`.
    /// Returns `true` if inserted, `false` if skipped as duplicate.
    @discardableResult
    public func add(_ item: CaptureItem) -> Bool {
        if let latest = items.first,
           latest.contentHash == item.contentHash,
           abs(item.createdAt.timeIntervalSince(latest.createdAt)) <= deduplicationWindow {
            return false
        }

        items.insert(item, at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }

        if persistToDisk {
            saveToDisk()
        }
        return true
    }

    public func remove(id: UUID) {
        items.removeAll { $0.id == id }
        if persistToDisk {
            saveToDisk()
        }
    }

    public func clearHistory() {
        items.removeAll()
        removeDiskCache()
    }

    public func item(with id: UUID) -> CaptureItem? {
        items.first { $0.id == id }
    }

    // MARK: - Persistence

    private var indexURL: URL {
        cacheDirectory.appendingPathComponent("index.json")
    }

    private func loadFromDisk() {
        guard fileManager.fileExists(atPath: indexURL.path) else { return }
        do {
            let data = try Data(contentsOf: indexURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let entries = try decoder.decode([PersistedHistoryEntry].self, from: data)
            var loaded: [CaptureItem] = []
            for entry in entries.prefix(maxItems) {
                let imageURL = cacheDirectory.appendingPathComponent(entry.filename)
                guard let imageData = try? Data(contentsOf: imageURL) else { continue }
                loaded.append(
                    CaptureItem(
                        id: entry.id,
                        createdAt: entry.createdAt,
                        source: entry.source,
                        imageData: imageData,
                        pixelWidth: entry.pixelWidth,
                        pixelHeight: entry.pixelHeight,
                        backingScale: entry.backingScale,
                        contentHash: entry.contentHash
                    )
                )
            }
            self.items = loaded
        } catch {
            self.items = []
        }
    }

    private func saveToDisk() {
        do {
            try fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            var activeFilenames: Set<String> = ["index.json"]
            var entries: [PersistedHistoryEntry] = []

            for item in items {
                let filename = "\(item.id.uuidString).png"
                activeFilenames.insert(filename)
                let fileURL = cacheDirectory.appendingPathComponent(filename)
                if !fileManager.fileExists(atPath: fileURL.path) {
                    try item.imageData.write(to: fileURL, options: .atomic)
                }
                entries.append(
                    PersistedHistoryEntry(
                        id: item.id,
                        createdAt: item.createdAt,
                        source: item.source,
                        filename: filename,
                        pixelWidth: item.pixelWidth,
                        pixelHeight: item.pixelHeight,
                        backingScale: item.backingScale,
                        contentHash: item.contentHash
                    )
                )
            }

            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let jsonData = try encoder.encode(entries)
            try jsonData.write(to: indexURL, options: .atomic)

            // Clean up orphaned image files
            if let existing = try? fileManager.contentsOfDirectory(atPath: cacheDirectory.path) {
                for name in existing where !activeFilenames.contains(name) {
                    try? fileManager.removeItem(at: cacheDirectory.appendingPathComponent(name))
                }
            }
        } catch {
            // Silently ignore cache write failures so core workflow stays unblocked.
        }
    }

    private func removeDiskCache() {
        guard fileManager.fileExists(atPath: cacheDirectory.path) else { return }
        try? fileManager.removeItem(at: cacheDirectory)
    }
}

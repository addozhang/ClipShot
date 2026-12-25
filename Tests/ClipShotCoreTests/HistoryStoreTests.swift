import XCTest
import CoreGraphics
@testable import ClipShotCore

@MainActor
final class HistoryStoreTests: XCTestCase {
    private func makeCapture(color: (CGFloat, CGFloat, CGFloat), createdAt: Date = Date()) -> CaptureItem {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: color.0, green: color.1, blue: color.2, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        let img = ctx.makeImage()!
        let png = AnnotationRenderer.encode(cgImage: img, format: .png, jpegQuality: 1, exportScale: .twoX)!
        return CaptureItem(createdAt: createdAt, source: .clipboard, imageData: png, pixelWidth: 16, pixelHeight: 16)
    }

    private func makeTempCacheDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipShotHistoryTest-\(UUID().uuidString)", isDirectory: true)
    }

    func testMemoryOnlyDoesNotWriteToDisk() {
        let dir = makeTempCacheDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = HistoryStore(maxItems: 20, persistToDisk: false, cacheDirectory: dir)
        store.add(makeCapture(color: (1, 0, 0)))

        XCTAssertEqual(store.items.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))
    }

    func testDeduplicationWithinWindow() {
        let dir = makeTempCacheDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = HistoryStore(maxItems: 20, persistToDisk: false, cacheDirectory: dir, deduplicationWindow: 2.0)
        let now = Date()
        let first = makeCapture(color: (0, 1, 0), createdAt: now)
        let duplicate = makeCapture(color: (0, 1, 0), createdAt: now.addingTimeInterval(0.5))
        let laterSame = makeCapture(color: (0, 1, 0), createdAt: now.addingTimeInterval(5.0))

        XCTAssertTrue(store.add(first))
        XCTAssertFalse(store.add(duplicate))
        XCTAssertTrue(store.add(laterSame))
        XCTAssertEqual(store.items.count, 2)
    }

    func testCapsAtMaxItems() {
        let dir = makeTempCacheDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = HistoryStore(maxItems: 20, persistToDisk: false, cacheDirectory: dir)
        for i in 0..<25 {
            store.add(makeCapture(color: (CGFloat(i) / 25.0, 0.2, 0.5)))
        }
        XCTAssertEqual(store.items.count, 20)
    }

    func testDiskPersistenceToggleAndClear() {
        let dir = makeTempCacheDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = HistoryStore(maxItems: 20, persistToDisk: false, cacheDirectory: dir)
        let item = makeCapture(color: (0.2, 0.4, 0.9))
        store.add(item)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))

        // Toggle on -> persists
        store.setPersistToDisk(true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("index.json").path))

        // Reload in new instance -> restores
        let reloaded = HistoryStore(maxItems: 20, persistToDisk: true, cacheDirectory: dir)
        XCTAssertEqual(reloaded.items.count, 1)
        XCTAssertEqual(reloaded.items.first?.id, item.id)

        // Toggle off -> removes cache directory
        reloaded.setPersistToDisk(false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))

        // Re-enable then clearHistory -> removes cache directory
        reloaded.setPersistToDisk(true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.path))
        reloaded.clearHistory()
        XCTAssertEqual(reloaded.items.count, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))
    }
}

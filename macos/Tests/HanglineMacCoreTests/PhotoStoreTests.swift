import Foundation
import XCTest
@testable import HanglineMacCore

final class PhotoStoreTests: XCTestCase {
    func testScreenshotNamesAreRecognizedButHiddenAndUnrelatedFilesAreNot() {
        XCTAssertTrue(ScreenshotRules.isScreenshotName("Screenshot 2026-12-19.png"))
        XCTAssertTrue(ScreenshotRules.isScreenshotName("截屏 2026-12-19.png"))
        XCTAssertFalse(ScreenshotRules.isScreenshotName(".Screenshot hidden.png"))
        XCTAssertFalse(ScreenshotRules.isScreenshotName("holiday.png"))
    }

    func testAddingAndRemovingAnImageKeepsTheOriginalFile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let source = root.appendingPathComponent("Screenshot test.png")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data([1, 2, 3]).write(to: source)

        let store = PhotoStore(root: root.appendingPathComponent("data", isDirectory: true))
        let added = try XCTUnwrap(store.add(source))
        XCTAssertEqual(added.kind, .image)
        XCTAssertEqual(store.add(source), added)

        store.remove(added.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
        XCTAssertTrue(store.items.isEmpty)
    }

    func testPhotoListSurvivesStoreRecreation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("Screen Shot 2026.png")
        try Data([4, 5, 6]).write(to: source)
        let dataRoot = root.appendingPathComponent("data", isDirectory: true)

        let original = try XCTUnwrap(PhotoStore(root: dataRoot).add(source, now: Date(timeIntervalSince1970: 42)))
        let restored = try XCTUnwrap(PhotoStore(root: dataRoot).items.first)
        XCTAssertEqual(restored.id, original.id)
        XCTAssertEqual(restored.kind, original.kind)
        XCTAssertEqual(restored.path, original.path)
        XCTAssertEqual(restored.isPinned, original.isPinned)
        XCTAssertEqual(restored.addedAt.timeIntervalSince1970, original.addedAt.timeIntervalSince1970)
    }
}

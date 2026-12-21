import Foundation
#if !HANG_LINE_STANDALONE
import XCTest
@testable import HanglineMacCore
#endif

private enum ParityChecks {
    typealias Check = (name: String, run: () throws -> Void)

    static let lifecycle: [Check] = [
        ("release keeps the original slot after new arrivals", {
            try withStore { store, add in
                let a = try add("a.png"), b = try add("b.png"), c = try add("c.png")
                try expect(store.hold(b.id) == b)
                try expect(store.hold(a.id) == nil)
                let d = try add("d.png")
                try expect(store.items == [d, c, a])
                store.releaseHold()
                try expect(store.items == [d, c, b, a])
            }
        }),
        ("restart restores a held card in place, still pinned, but not held", {
            try withStore { store, add in
                let a = try add("a.png"), b = try add("b.png")
                store.setPinned(a.id, true)
                _ = store.hold(a.id)
                try expect(!store.items.contains(where: { $0.id == a.id }))
                let reopened = PhotoStore(root: store.root)
                try expect(reopened.held == nil)
                try expect(reopened.items.map(\.id) == [b.id, a.id])
                try expect(reopened.items.last?.isPinned == true)
            }
        }),
        ("undo restores only the latest explicit take-down and leaves other changes alone", {
            try withStore { store, add in
                let a = try add("a.png"), b = try add("b.png"), c = try add("c.png"), d = try add("d.png")
                store.remove(d.id)
                store.removeMany([a.id, c.id])
                let arrival = try add("arrival.png")
                store.setPinned(arrival.id, true)
                _ = store.hold(b.id)
                try expect(store.undo())
                try expect(store.items.map(\.id) == [arrival.id, c.id, a.id])
                try expect(store.items.first?.isPinned == true && store.held == b)
                try expect(store.undo())
                try expect(store.items.map(\.id) == [arrival.id, d.id, c.id, a.id])
                try expect(!store.undo())
                store.releaseHold()
                try expect(store.items.map(\.id) == [arrival.id, d.id, c.id, b.id, a.id])
            }
        }),
        ("undo skips a re-added path and a source that is gone", {
            try withStore { store, add in
                let a = try add("a.png"), b = try add("b.png")
                store.removeMany([a.id, b.id])
                let replacement = try add("a.png")
                try FileManager.default.removeItem(at: b.url)
                _ = store.undo()
                try expect(store.items == [replacement])
                try expect(!store.undo())
            }
        }),
        ("capacity protects pinned and held cards and never records an undo", {
            try withStore { store, add in
                let original = try (0..<8).map { try add("\($0).png") }
                store.setPinned(original[0].id, true)
                store.toggleSelection(original[1].id)
                _ = store.hold(original[0].id)
                let first = try add("first.png")
                try expect(store.items.count == 8 && store.items.first == first)
                let second = try add("second.png")
                try expect(store.items.count == 8 && store.items.first == second)
                try expect(!store.items.contains(original[1]) && store.selectedIDs.isEmpty)
                store.releaseHold()
                try expect(store.items.count == 9 && store.items.last?.id == original[0].id)
                try expect(!store.undo())
            }
        }),
    ]

    static let interaction: [Check] = [
        ("only visible card frames can receive pointer input", {
            let layout = RopeCardLayout(width: 640, drop: 240, itemCount: 8)
            try expect(layout.visibleCount == 4)
            let third = layout.frame(at: 2)
            try expect(layout.index(at: CGPoint(x: third.midX, y: third.midY)) == 2)
            let phantom = layout.frame(at: 4)
            try expect(layout.index(at: CGPoint(x: phantom.midX, y: phantom.midY)) == nil)
            let scrolled = RopeCardLayout(width: 640, drop: 240, itemCount: 8, scrollOffset: 4)
            let last = scrolled.frame(at: 7)
            try expect(scrolled.visibleIndices == 4..<8)
            try expect(scrolled.index(at: CGPoint(x: last.midX, y: last.midY)) == 7)
            try expect(scrolled.scrolled(by: 1, itemCount: 8) == 4)
            try expect(scrolled.scrolled(by: -1, itemCount: 8) == 3)
            try expect(layout.index(at: CGPoint(x: third.maxX + 5, y: third.midY)) == nil)
        }),
        ("zoom requires 350 ms on the same image and resets on interruption", {
            var dwell = HoverZoomDwell()
            let a = UUID(), b = UUID()
            try expect(!dwell.update(a, now: 0))
            try expect(!dwell.update(a, now: 0.349))
            try expect(dwell.update(a, now: 0.350))
            try expect(!dwell.update(b, now: 0.351))
            try expect(!dwell.update(nil, now: 1))
            try expect(!dwell.update(b, now: 2))
            try expect(dwell.update(b, now: 2.350))
        }),
        ("clipboard ignores private, self-origin, and file URL content", {
            try expect(ClipboardCard.allowsCapture(types: ["public.utf8-plain-text"]))
            for blocked in ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                            "org.nspasteboard.AutoGeneratedType", "com.hangline.clipboard-origin", "public.file-url"] {
                try expect(!ClipboardCard.allowsCapture(types: [blocked, "public.png", "public.utf8-plain-text"]))
            }
        }),
        ("link and note opt-ins are independent and reject empty or oversized input", {
            let address = "https://example.org/?file=URL=sample"
            try expect(ClipboardCard.kind(of: "  \(address)\n", notesEnabled: false, linksEnabled: true) == .link)
            try expect(ClipboardCard.kind(of: address, notesEnabled: true, linksEnabled: false) == nil)
            try expect(ClipboardCard.kind(of: "note", notesEnabled: true, linksEnabled: false) == .note)
            try expect(ClipboardCard.kind(of: "note", notesEnabled: false, linksEnabled: true) == nil)
            try expect(ClipboardCard.kind(of: " \n", notesEnabled: true, linksEnabled: true) == nil)
            try expect(ClipboardCard.kind(of: String(repeating: "x", count: 100_001), notesEnabled: true, linksEnabled: true) == nil)
            try expect(ClipboardCard.linkAddress("http://user:password@example.org") == nil)
        }),
        ("copy preserves a shortcut URL and uses real blank lines between cards", {
            let address = "https://example.org/?file=URL=sample"
            let shortcut = "[InternetShortcut]\r\nURL=\(address)\r\nIconIndex=0\r\n"
            try expect(ClipboardCard.shortcutAddress(shortcut)?.absoluteString == address)
            try expect(ClipboardCard.copyText(["第一行\n第二行", address]) == "第一行\n第二行\n\n\(address)")
        }),
    ]

    static func expect(_ condition: @autoclosure () -> Bool, line: UInt = #line) throws {
        guard condition() else { throw Failure(description: "expectation failed at line \(line)") }
    }

    static func withStore(_ run: (PhotoStore, (String) throws -> HangingPhoto) throws -> Void) throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("HanglineTests-\(UUID())", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }
        let store = PhotoStore(root: base.appendingPathComponent("data", isDirectory: true))
        try run(store) { name in
            let source = base.appendingPathComponent(name)
            try Data([1]).write(to: source)
            guard let card = store.add(source, now: Date(timeIntervalSince1970: 42)) else {
                throw Failure(description: "could not hang \(name)")
            }
            return card
        }
    }

    struct Failure: Error, CustomStringConvertible { let description: String }
}

#if HANG_LINE_STANDALONE
@main
private enum ParityRunner {
    static func main() {
        var failures = 0
        let checks = ParityChecks.lifecycle + ParityChecks.interaction
        for check in checks {
            do { try check.run(); print("PASS: \(check.name)") }
            catch { failures += 1; print("FAIL: \(check.name): \(error)") }
        }
        print("\(checks.count - failures)/\(checks.count) checks passed")
        exit(failures == 0 ? 0 : 1)
    }
}
#else
final class ParityTests: XCTestCase {
    func testCardLifecycle() {
        for check in ParityChecks.lifecycle { XCTAssertNoThrow(try check.run(), check.name) }
    }

    func testInteractionRules() {
        for check in ParityChecks.interaction { XCTAssertNoThrow(try check.run(), check.name) }
    }
}
#endif

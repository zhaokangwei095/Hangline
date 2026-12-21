import Foundation
import UniformTypeIdentifiers

public enum HangingKind: String, Codable {
    case image
    case file
    case note
    case link
}

public struct HangingPhoto: Codable, Identifiable, Equatable {
    public let id: UUID
    public let kind: HangingKind
    public let path: String
    public let addedAt: Date
    public var isPinned: Bool

    public init(id: UUID = UUID(), kind: HangingKind, path: String, addedAt: Date = Date(), isPinned: Bool = false) {
        self.id = id
        self.kind = kind
        self.path = path
        self.addedAt = addedAt
        self.isPinned = isPinned
    }

    public var url: URL { URL(fileURLWithPath: path) }
}

public enum ScreenshotRules {
    private static let prefixes = ["Screenshot", "Screen Shot", "截屏", "屏幕快照"]
    private static let xattr = "com.apple.metadata:kMDItemIsScreenCapture"

    public static func isImage(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }

    public static func isScreenshotName(_ name: String) -> Bool {
        !name.hasPrefix(".") && prefixes.contains { name.hasPrefix($0) }
    }

    public static func isScreenshot(_ url: URL) -> Bool {
        guard isImage(url), !url.lastPathComponent.hasPrefix(".") else { return false }
        if getxattr(url.path, xattr, nil, 0, 0, 0) > 0 { return true }
        return isScreenshotName(url.lastPathComponent)
    }

    public static func screenshotDirectory(defaults: UserDefaults? = UserDefaults(suiteName: "com.apple.screencapture"), fileManager: FileManager = .default) -> URL {
        if let location = defaults?.string(forKey: "location"), !location.isEmpty {
            let candidate = URL(fileURLWithPath: (location as NSString).expandingTildeInPath, isDirectory: true)
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: candidate.path, isDirectory: &isDirectory), isDirectory.boolValue {
                return candidate
            }
        }
        return fileManager.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }
}

public final class PhotoStore {
    public let root: URL
    public var items: [HangingPhoto] { line.compactMap { $0.photo.id == heldID ? nil : $0.photo } }
    public var held: HangingPhoto? { line.first { $0.photo.id == heldID }?.photo }
    public var canUndo: Bool { !undoStack.isEmpty }
    public var onChange: (() -> Void)?
    public private(set) var selectedIDs: Set<UUID> = []

    private struct Entry {
        var photo: HangingPhoto
        let order: Int
    }

    // Held cards stay in their original slots in the persisted line. Only visibility is session state.
    private var line: [Entry]
    private var nextOrder: Int
    private var heldID: UUID?
    private var undoStack: [[Entry]] = []
    private let indexURL: URL
    private let fileManager: FileManager

    public init(root: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("HanglineMac", isDirectory: true), fileManager: FileManager = .default) {
        self.root = root
        self.fileManager = fileManager
        indexURL = root.appendingPathComponent("photos.json")
        try? fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let loaded = (try? Data(contentsOf: indexURL)).flatMap { try? decoder.decode([HangingPhoto].self, from: $0) } ?? []
        let existing = loaded.filter { fileManager.fileExists(atPath: $0.path) }
        line = existing.enumerated().map { Entry(photo: $0.element, order: existing.count - 1 - $0.offset) }
        nextOrder = existing.count
    }

    @discardableResult
    public func add(_ url: URL, now: Date = Date()) -> HangingPhoto? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        let canonical = url.standardizedFileURL.path
        if let existing = line.first(where: { $0.photo.path == canonical }) { return existing.photo }
        let ext = url.pathExtension.lowercased()
        let kind: HangingKind = ext == "url" ? .link : (ext == "txt" || ext == "md" ? .note : (ScreenshotRules.isImage(url) ? .image : .file))
        let item = HangingPhoto(kind: kind, path: canonical, addedAt: now)
        let capacity = 8
        if line.count - (heldID == nil ? 0 : 1) >= capacity,
           let oldest = line.lastIndex(where: { !$0.photo.isPinned && $0.photo.id != heldID }) {
            selectedIDs.remove(line.remove(at: oldest).photo.id)
        }
        line.insert(Entry(photo: item, order: nextOrder), at: 0)
        nextOrder += 1
        persist()
        return item
    }

    public func toggleSelection(_ id: UUID) {
        guard id != heldID, line.contains(where: { $0.photo.id == id }) else { return }
        if !selectedIDs.insert(id).inserted { selectedIDs.remove(id) }
        onChange?()
    }

    public func clearSelection() {
        guard !selectedIDs.isEmpty else { return }
        selectedIDs.removeAll()
        onChange?()
    }

    public func selection(for anchor: UUID) -> [HangingPhoto] {
        let visible = items
        guard let item = visible.first(where: { $0.id == anchor }) else { return [] }
        guard selectedIDs.contains(anchor) else { return [item] }
        return visible.filter { selectedIDs.contains($0.id) }
    }

    public func setPinned(_ id: UUID, _ pinned: Bool) {
        guard id != heldID, let index = line.firstIndex(where: { $0.photo.id == id }), line[index].photo.isPinned != pinned else { return }
        line[index].photo.isPinned = pinned
        persist()
    }

    @discardableResult
    public func hold(_ id: UUID) -> HangingPhoto? {
        guard heldID == nil, let entry = line.first(where: { $0.photo.id == id }) else { return nil }
        heldID = id
        selectedIDs.remove(id)
        onChange?()
        return entry.photo
    }

    public func releaseHold() {
        guard let item = held else { return }
        heldID = nil
        if fileManager.fileExists(atPath: item.path) {
            onChange?()
        } else {
            line.removeAll { $0.photo.id == item.id }
            persist()
        }
    }

    @discardableResult
    public func undo() -> Bool {
        guard let removed = undoStack.popLast() else { return false }
        var occupied = Set(line.map(\.photo.path))
        for entry in removed where fileManager.fileExists(atPath: entry.photo.path) {
            if occupied.insert(entry.photo.path).inserted { line.append(entry) }
        }
        line.sort { $0.order > $1.order }
        persist()
        return true
    }

    public func remove(_ id: UUID) { removeMany([id]) }

    public func removeMany(_ ids: [UUID]) {
        let requested = Set(ids)
        let removed = line.filter { $0.photo.id != heldID && requested.contains($0.photo.id) }
        guard !removed.isEmpty else { return }
        undoStack.append(removed)
        if undoStack.count > 32 { undoStack.removeFirst() }
        let removedIDs = Set(removed.map(\.photo.id))
        line.removeAll { removedIDs.contains($0.photo.id) }
        selectedIDs.subtract(removedIDs)
        persist()
    }

    public func refreshMissing() {
        let removed = Set(line.filter { !fileManager.fileExists(atPath: $0.photo.path) }.map(\.photo.id))
        guard !removed.isEmpty else { return }
        line.removeAll { removed.contains($0.photo.id) }
        selectedIDs.subtract(removed)
        if let id = heldID, removed.contains(id) { heldID = nil }
        persist()
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(line.map(\.photo)) { try? data.write(to: indexURL, options: .atomic) }
        onChange?()
    }
}

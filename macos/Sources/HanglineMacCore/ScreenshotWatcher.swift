import Foundation
import Darwin

public final class ScreenshotWatcher {
    private let directory: URL
    private let onScreenshot: (URL) -> Void
    private var known: Set<String>
    private var retries: [String: Int] = [:]
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?

    public init(directory: URL, onScreenshot: @escaping (URL) -> Void) throws {
        self.directory = directory
        self.onScreenshot = onScreenshot
        known = Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { throw WatchError.cannotOpenDirectory(directory) }
        let monitor = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        monitor.setEventHandler { [weak self] in self?.scheduleScan(after: 0.2) }
        monitor.setCancelHandler { close(fd) }
        monitor.resume()
        source = monitor
    }

    deinit {
        pending?.cancel()
        source?.cancel()
    }

    public func scan() {
        let names = Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
        for name in names.subtracting(known).sorted() {
            let url = directory.appendingPathComponent(name)
            if ScreenshotRules.isScreenshot(url) {
                known.insert(name)
                retries[name] = nil
                onScreenshot(url)
            } else if !name.hasPrefix("."), ScreenshotRules.isImage(url), retries[name, default: 0] < 3 {
                retries[name, default: 0] += 1
                scheduleScan(after: 0.5)
            } else {
                known.insert(name)
                retries[name] = nil
            }
        }
        known.formIntersection(names)
    }

    private func scheduleScan(after delay: TimeInterval) {
        pending?.cancel()
        let task = DispatchWorkItem { [weak self] in self?.scan() }
        pending = task
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
    }
}

public enum WatchError: Error {
    case cannotOpenDirectory(URL)
}

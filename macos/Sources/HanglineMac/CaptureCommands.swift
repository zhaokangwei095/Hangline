import AppKit
import Carbon
import CoreGraphics

final class CaptureCommands {
    enum Mode: UInt32 {
        case region = 2, screen, window

        var flags: [String] {
            switch self {
            case .region: return ["-i", "-s"]
            case .screen: return ["-m"]
            case .window: return ["-i", "-w", "-o"]
            }
        }
    }

    private static let signature: OSType = 0x484c4e45 // HLNE
    private let folder: URL
    private let onCaptured: (URL) -> Void
    private let onToggleLine: () -> Void
    private var handler: EventHandlerRef?
    private var hotKeys: [EventHotKeyRef] = []
    private var inFlight: Process?

    init(root: URL, onCaptured: @escaping (URL) -> Void, onToggleLine: @escaping () -> Void) {
        folder = root.appendingPathComponent("Screenshots", isDirectory: true)
        self.onCaptured = onCaptured
        self.onToggleLine = onToggleLine

        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let status = InstallEventHandler(target, { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, id.signature == CaptureCommands.signature else { return OSStatus(eventNotHandledErr) }
            let commands = Unmanaged<CaptureCommands>.fromOpaque(context).takeUnretainedValue()
            if id.id == 1 { commands.onToggleLine() }
            else if let mode = Mode(rawValue: id.id) { commands.capture(mode) }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else {
            NSLog("Hangline: could not install hotkey handler (%d)", status)
            return
        }

        let base = UInt32(controlKey | optionKey)
        let capture = base | UInt32(shiftKey)
        register(key: kVK_ANSI_T, modifiers: base, id: 1, target: target)
        register(key: kVK_ANSI_A, modifiers: capture, id: Mode.region.rawValue, target: target)
        register(key: kVK_ANSI_F, modifiers: capture, id: Mode.screen.rawValue, target: target)
        register(key: kVK_ANSI_W, modifiers: capture, id: Mode.window.rawValue, target: target)
    }

    deinit {
        for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        if let inFlight, inFlight.isRunning { inFlight.terminate() }
    }

    private func register(key: Int, modifiers: UInt32, id: UInt32, target: EventTargetRef?) {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(key), modifiers, EventHotKeyID(signature: Self.signature, id: id), target, 0, &ref)
        if let ref, status == noErr { hotKeys.append(ref) }
        else { NSLog("Hangline: could not register hotkey %u (%d)", id, status) }
    }

    func capture(_ mode: Mode) {
        guard inFlight == nil else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            let alert = NSAlert()
            alert.messageText = "无法截图"
            alert.informativeText = "在「系统设置 → 隐私与安全性」中为 Hangline 开启屏幕录制权限，然后重新打开 Hangline。"
            alert.addButton(withTitle: "关闭")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }

        let file = folder.appendingPathComponent("Screenshot \(UUID().uuidString).png")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = mode.flags + ["-x", "-t", "png", file.path]
        process.terminationHandler = { [weak self] finished in
            let succeeded = finished.terminationStatus == 0
            DispatchQueue.main.async { [weak self] in self?.finishCapture(at: file, succeeded: succeeded) }
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            inFlight = process
            try process.run()
        } catch {
            inFlight = nil
            NSLog("Hangline: could not start screen capture: %@", error.localizedDescription)
        }
    }

    private func finishCapture(at file: URL, succeeded: Bool) {
        inFlight = nil
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        if succeeded { onCaptured(file) }
        else { try? FileManager.default.removeItem(at: file) }
    }
}

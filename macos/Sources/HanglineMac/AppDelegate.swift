import AppKit
import HanglineMacCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = PhotoStore()
    private let clipboard = ClipboardWatcher()
    private var captureCommands: CaptureCommands?
    private var rope: RopeWindowController!
    private var watcher: ScreenshotWatcher?
    private var statusItem: NSStatusItem!
    private weak var undoItem: NSMenuItem?
    private let defaults = UserDefaults.standard

    private enum Preference: String {
        case clipboardImages, clipboardNotes, clipboardLinks, zoomOnHover
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        rope = RopeWindowController(store: store)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "paperclip", accessibilityDescription: "Hangline")
        statusItem.menu = makeMenu()
        rope.setKeepOpen(defaults.bool(forKey: "keepRopeOpen"))
        rope.setZoomOnHover(isEnabled(.zoomOnHover))
        captureCommands = CaptureCommands(root: store.root, onCaptured: { [weak self] url in self?.hangCapturedFile(url) }, onToggleLine: { [weak self] in self?.toggleLineFromShortcut() })
        clipboard.onImage = { [weak self] png in self?.hangClipboard(png, extension: "png") }
        clipboard.onText = { [weak self] text, kind in
            switch kind {
            case .note:
                self?.hangClipboard(Data(text.utf8), extension: "txt")
            case .link:
                guard let address = ClipboardCard.linkAddress(text) else { return }
                self?.hangClipboard(Data("[InternetShortcut]\nURL=\(address.absoluteString)\n".utf8), extension: "url")
            default: break
            }
        }
        updateClipboard()

        let directory = ScreenshotRules.screenshotDirectory()
        do {
            watcher = try ScreenshotWatcher(directory: directory) { [weak self] url in
                guard let self, !self.defaults.bool(forKey: "pauseScreenshots") else { return }
                guard self.store.add(url) != nil else { return }
                self.rope.revealForNewContent()
            }
        } catch {
            NSLog("Hangline screenshot watcher could not open %@: %@", directory.path, String(describing: error))
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let pause = NSMenuItem(title: "暂停自动收纳截图", action: #selector(togglePause(_:)), keyEquivalent: "")
        pause.target = self
        pause.state = defaults.bool(forKey: "pauseScreenshots") ? .on : .off
        menu.addItem(pause)

        let keep = NSMenuItem(title: "保持绳子展开", action: #selector(toggleKeepOpen(_:)), keyEquivalent: "")
        keep.target = self
        keep.state = defaults.bool(forKey: "keepRopeOpen") ? .on : .off
        menu.addItem(keep)
        let captures = NSMenuItem(title: "截取屏幕", action: nil, keyEquivalent: "")
        let captureMenu = NSMenu()
        for (title, mode) in [("选取区域", CaptureCommands.Mode.region),
                              ("截取主显示器", .screen),
                              ("选取窗口", .window)] {
            let item = NSMenuItem(title: title, action: #selector(captureScreen(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            captureMenu.addItem(item)
        }
        captures.submenu = captureMenu
        menu.addItem(captures)
        menu.delegate = self
        menu.addItem(.separator())
        for (preference, title) in [(Preference.clipboardImages, "挂上复制的图片"),
                                    (.clipboardNotes, "把复制的文字挂成笔记"),
                                    (.clipboardLinks, "挂上复制的链接"),
                                    (.zoomOnHover, "悬停时放大图片")] {
            let option = NSMenuItem(title: title, action: #selector(togglePreference(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = preference.rawValue
            option.state = isEnabled(preference) ? .on : .off
            if preference != .zoomOnHover { option.toolTip = "内容保存在这台 Mac 的 Hangline 剪贴板文件夹。" }
            menu.addItem(option)
        }

        menu.addItem(.separator())
        let undo = NSMenuItem(title: "撤销取下", action: #selector(undoTakeDown), keyEquivalent: "")
        undo.target = self
        undo.isHidden = !store.canUndo
        menu.addItem(undo)
        undoItem = undo
        let openFolder = NSMenuItem(title: "打开数据文件夹", action: #selector(openDataFolder), keyEquivalent: "")
        openFolder.target = self
        menu.addItem(openFolder)
        let quit = NSMenuItem(title: "退出 Hangline", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        return menu
    }

    @objc private func togglePause(_ sender: NSMenuItem) {
        let next = !defaults.bool(forKey: "pauseScreenshots")
        defaults.set(next, forKey: "pauseScreenshots")
        sender.state = next ? .on : .off
    }

    @objc private func toggleKeepOpen(_ sender: NSMenuItem) {
        let next = !defaults.bool(forKey: "keepRopeOpen")
        defaults.set(next, forKey: "keepRopeOpen")
        sender.state = next ? .on : .off
        self.rope.setKeepOpen(next)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        undoItem?.isHidden = !store.canUndo
    }

    @objc private func undoTakeDown() {
        if store.undo() { rope.revealForNewContent() }
    }

    private func isEnabled(_ preference: Preference) -> Bool {
        defaults.bool(forKey: preference.rawValue)
    }

    @objc private func togglePreference(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String, let preference = Preference(rawValue: key) else { return }
        let next = !isEnabled(preference)
        defaults.set(next, forKey: key)
        sender.state = next ? .on : .off
        if preference == .zoomOnHover { rope.setZoomOnHover(next) }
        else { updateClipboard() }
    }

    private func updateClipboard() {
        clipboard.configure(images: isEnabled(.clipboardImages), notes: isEnabled(.clipboardNotes), links: isEnabled(.clipboardLinks))
    }

    private func hangCapturedFile(_ url: URL) {
        guard store.add(url) != nil else { return }
        rope.revealForNewContent()
    }

    @objc private func captureScreen(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? UInt32, let mode = CaptureCommands.Mode(rawValue: raw) else { return }
        captureCommands?.capture(mode)
    }

    @objc private func toggleLineFromShortcut() {
        rope.toggleExpanded()
    }

    private func hangClipboard(_ data: Data, extension suffix: String) {
        let fm = FileManager.default
        let folder = store.root.appendingPathComponent("Clipboard", isDirectory: true)
        let file = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(suffix)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try data.write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            guard store.add(file) != nil else { try fm.removeItem(at: file); return }
            rope.revealForNewContent()
        } catch {
            try? fm.removeItem(at: file)
            NSLog("Hangline could not save clipboard content.")
        }
    }

    @objc private func openDataFolder() {
        NSWorkspace.shared.open(store.root)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

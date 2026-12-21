import AppKit
import HanglineMacCore

final class HeldPreviewWindow: NSObject, NSWindowDelegate {
    private let store: PhotoStore
    private var panel: NSPanel?
    private var shownID: UUID?
    var onRelease: (() -> Void)?

    init(store: PhotoStore) { self.store = store }

    func update() {
        guard let item = store.held else {
            panel?.orderOut(nil)
            panel = nil
            shownID = nil
            return
        }
        guard shownID != item.id || panel == nil else { return }
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 440, height: 320))
        if item.kind == .image, let image = NSImage(contentsOf: item.url) {
            let imageView = NSImageView(frame: NSRect(x: 16, y: 48, width: 408, height: 256))
            imageView.image = image
            imageView.imageScaling = .scaleProportionallyUpOrDown
            view.addSubview(imageView)
        } else {
            let field = NSTextView(frame: NSRect(x: 16, y: 48, width: 408, height: 256))
            let raw = (item.kind == .note || item.kind == .link) ? try? String(contentsOf: item.url, encoding: .utf8) : nil
            field.string = (item.kind == .link ? raw.flatMap(ClipboardCard.shortcutAddress)?.absoluteString : raw) ?? item.url.lastPathComponent
            field.isEditable = false
            view.addSubview(field)
        }
        let button = NSButton(title: "放回绳上", target: self, action: #selector(releaseHeld))
        button.frame = NSRect(x: 330, y: 12, width: 94, height: 28)
        view.addSubview(button)
        let next = NSPanel(contentRect: view.frame, styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
        next.title = item.url.lastPathComponent
        next.level = .floating
        next.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        next.hidesOnDeactivate = false
        next.isReleasedWhenClosed = false
        next.delegate = self
        next.contentView = view
        shownID = item.id
        panel = next
        next.center()
        next.makeKeyAndOrderFront(nil)
    }

    @objc private func releaseHeld() { panel?.close() }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing === panel,
              let id = shownID else { return }
        panel = nil
        shownID = nil
        guard store.held?.id == id else { return }
        store.releaseHold()
        onRelease?()
    }
}

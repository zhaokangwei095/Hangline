import AppKit
import HanglineMacCore

final class RopeWindowController {
    let ropeView: RopeView
    private let panel: NSPanel
    private var timer: Timer?
    private var hoverStarted: Date?
    private var zoomDwell = HoverZoomDwell()
    private var zoomPanel: HoverZoomOverlay?
    private let heldPreview: HeldPreviewWindow
    private var dismissAt = Date.distantPast
    private var zoomEnabled = false
    private let width: CGFloat = 640
    private let height: CGFloat = 330

    init(store: PhotoStore) {
        ropeView = RopeView(store: store)
        heldPreview = HeldPreviewWindow(store: store)
        panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.contentView = ropeView
        ropeView.onRequestExpand = { [weak self] in self?.expand() }
        ropeView.onInteraction = { [weak self] in self?.resetZoom() }
        position()
        panel.orderFrontRegardless()
        store.onChange = { [weak self] in
            self?.ropeView.needsDisplay = true
            self?.heldPreview.update()
        }
        heldPreview.onRelease = { [weak self] in self?.ropeView.needsDisplay = true }
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.poll() }
    }

    deinit { timer?.invalidate() }

    var keepOpen = false

    func revealForNewContent() {
        dismissAt = Date().addingTimeInterval(6)
        expand()
    }

    func setKeepOpen(_ on: Bool) {
        keepOpen = on
        if on { expand() }
    }

    func toggleExpanded() {
        if ropeView.expanded {
            ropeView.setExpanded(false)
            panel.ignoresMouseEvents = true
            resetZoom()
        } else { expand() }
    }

    func setZoomOnHover(_ on: Bool) {
        zoomEnabled = on
        resetZoom()
    }

    private func resetZoom() {
        zoomDwell = HoverZoomDwell()
        zoomPanel?.close()
        zoomPanel = nil
    }

    @objc private func screenChanged() { position() }

    private func position() {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens.first else { return }
        panel.setFrame(CGRect(x: screen.frame.maxX - width, y: screen.frame.maxY - height, width: width, height: height), display: true)
    }

    private func poll() {
        let now = Date()
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }
        let mouse = NSEvent.mouseLocation
        if keepOpen {
            if !ropeView.expanded { expand() }
            panel.ignoresMouseEvents = false
            updateZoom(at: mouse, screen: screen, now: now)
            return
        }
        let trigger = CGRect(x: screen.frame.maxX - 104, y: screen.frame.maxY - 36, width: 104, height: 36)
        if !ropeView.expanded {
            if trigger.contains(mouse) {
                let start = hoverStarted ?? now
                hoverStarted = start
                if now.timeIntervalSince(start) >= 0.2 { expand() }
            } else { hoverStarted = nil }
            resetZoom()
            return
        }

        let local = ropeView.convert(panel.convertPoint(fromScreen: mouse), from: nil)
        let card = ropeView.card(at: local)
        let interactive = ropeView.acceptsPointer(at: local)
        panel.ignoresMouseEvents = !interactive && !ropeView.isDragging
        if interactive {
            dismissAt = now.addingTimeInterval(1.5)
        } else if !ropeView.isDragging && now >= dismissAt {
            ropeView.setExpanded(false)
            panel.ignoresMouseEvents = true
        }
        updateZoom(at: mouse, screen: screen, now: now, card: card)
    }

    private func updateZoom(at point: CGPoint, screen: NSScreen, now: Date, card: (item: HangingPhoto, frame: CGRect)? = nil) {
        guard zoomEnabled, ropeView.expanded, !ropeView.isDragging, let card = card ?? ropeView.card(at: ropeView.convert(panel.convertPoint(fromScreen: point), from: nil)), card.item.kind == .image else {
            resetZoom()
            return
        }
        guard zoomDwell.update(card.item.id, now: now.timeIntervalSinceReferenceDate) else { return }
        guard zoomPanel == nil, let image = NSImage(contentsOf: card.item.url) else { return }
        let screenFrame = ropeView.convert(card.frame, to: nil)
        zoomPanel = HoverZoomOverlay(image: image, cardFrame: panel.convertToScreen(screenFrame), screen: screen)
    }

    private func expand() {
        hoverStarted = nil
        dismissAt = Date().addingTimeInterval(keepOpen ? 60 * 60 * 24 : 1.5)
        panel.orderFrontRegardless()
        ropeView.setExpanded(true)
    }
}

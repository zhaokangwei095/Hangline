import AppKit
import HanglineMacCore

final class RopeView: NSView, NSDraggingSource {
    let store: PhotoStore
    var expanded = false { didSet { needsDisplay = true } }
    var onRequestExpand: (() -> Void)?
    var onInteraction: (() -> Void)?
    private(set) var isDragging = false
    private var pressedID: UUID?
    private var pressedWasSelected = false
    private var downPoint = CGPoint.zero
    private var tick: Timer?
    private var ropeDrop: CGFloat = 0
    private var ropeVelocity: CGFloat = 0
    private var scrollOffset = 0

    private func layout(itemCount: Int) -> RopeCardLayout {
        RopeCardLayout(width: bounds.width, drop: ropeDrop, itemCount: itemCount, scrollOffset: scrollOffset)
    }

    init(store: PhotoStore) {
        self.store = store
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    private var stubRect: CGRect { CGRect(x: bounds.midX - 18, y: 0, width: 36, height: 30) }
    private var fullDrop: CGFloat { min(260, max(160, bounds.height - 90)) }

    func setExpanded(_ value: Bool) {
        guard value != expanded else { return }
        expanded = value
        startAnimation()
    }

    private func startAnimation() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let target = self.expanded ? self.fullDrop : 0
            let force = (target - self.ropeDrop) * 180 - self.ropeVelocity * 20
            self.ropeVelocity += force / 60
            self.ropeDrop += self.ropeVelocity / 60
            if abs(target - self.ropeDrop) < 0.5 && abs(self.ropeVelocity) < 1 {
                self.ropeDrop = target
                self.ropeVelocity = 0
                timer.invalidate()
                self.tick = nil
            }
            self.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        NSColor.clear.setFill()
        bounds.fill()
        let rope = NSBezierPath()
        rope.lineWidth = 2
        NSColor(calibratedRed: 0.52, green: 0.36, blue: 0.22, alpha: 0.92).setStroke()
        let top = CGPoint(x: bounds.midX, y: 4)
        rope.move(to: top)
        rope.curve(to: CGPoint(x: bounds.maxX - 36, y: 14 + ropeDrop), controlPoint1: CGPoint(x: top.x - 45, y: 36), controlPoint2: CGPoint(x: bounds.maxX - 100, y: 2 + ropeDrop))
        rope.stroke()
        drawKnot(at: CGPoint(x: bounds.maxX - 36, y: 14 + ropeDrop))
        guard expanded else { return }

        let items = store.items
        let layout = layout(itemCount: items.count)
        for index in layout.visibleIndices {
            drawCard(items[index], in: layout.frame(at: index), index: index)
        }
    }

    private func drawKnot(at point: CGPoint) {
        let knot = NSBezierPath(ovalIn: CGRect(x: point.x - 4, y: point.y - 3, width: 8, height: 7))
        NSColor(calibratedRed: 0.58, green: 0.39, blue: 0.21, alpha: 1).setFill()
        knot.fill()
    }

    private func drawCard(_ item: HangingPhoto, in rect: CGRect, index: Int) {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.23)
        shadow.shadowBlurRadius = 8
        shadow.shadowOffset = CGSize(width: 1, height: -3)
        shadow.set()
        let frame = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        NSColor(calibratedWhite: 0.97, alpha: 0.98).setFill()
        frame.fill()
        NSShadow().set()

        if item.kind == .image, let image = NSImage(contentsOf: item.url) {
            let inset = rect.insetBy(dx: 8, dy: 8)
            let imageRect = CGRect(x: inset.minX, y: inset.minY + 12, width: inset.width, height: inset.height - 26)
            image.draw(in: imageRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        } else if item.kind == .note || item.kind == .link {
            let raw = (try? String(contentsOf: item.url, encoding: .utf8)) ?? item.url.lastPathComponent
            let text = item.kind == .link ? ClipboardCard.shortcutAddress(raw)?.absoluteString ?? item.url.lastPathComponent : raw
            let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.darkGray]
            (text as NSString).draw(in: CGRect(x: rect.minX + 8, y: rect.minY + 8, width: rect.width - 16, height: rect.height - 16), withAttributes: style)
        } else {
            let icon = NSWorkspace.shared.icon(forFile: item.path)
            icon.draw(in: CGRect(x: rect.midX - 24, y: rect.midY - 20, width: 48, height: 48))
            let label = item.url.lastPathComponent as NSString
            let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.darkGray]
            label.draw(in: CGRect(x: rect.minX + 8, y: rect.maxY - 22, width: rect.width - 16, height: 15), withAttributes: style)
        }
        if store.selectedIDs.contains(item.id) {
            NSColor.systemBlue.setStroke()
            let selection = NSBezierPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), xRadius: 4, yRadius: 4)
            selection.lineWidth = 2.5
            selection.stroke()
        }
        let peg = CGRect(x: rect.midX - 6, y: rect.minY - 5, width: 12, height: 18)
        NSColor(calibratedRed: [0.83, 0.25, 0.29, 0.91, 0.29][index % 5], green: [0.49, 0.68, 0.64, 0.67, 0.53][index % 5], blue: [0.32, 0.38, 0.24, 0.25, 0.77][index % 5], alpha: 1).setFill()
        NSBezierPath(roundedRect: peg, xRadius: 3, yRadius: 3).fill()
    }

    func card(at point: CGPoint) -> (item: HangingPhoto, frame: CGRect)? {
        guard expanded, bounds.contains(point) else { return nil }
        let items = store.items
        let layout = layout(itemCount: items.count)
        guard let index = layout.index(at: point) else { return nil }
        return (items[index], layout.frame(at: index))
    }

    func acceptsPointer(at point: CGPoint) -> Bool {
        guard bounds.contains(point) else { return false }
        if stubRect.contains(point) { return true }
        let knot = CGPoint(x: bounds.maxX - 36, y: 14 + ropeDrop)
        let knotTarget = CGRect(x: knot.x - 12, y: knot.y - 10, width: 24, height: 20)
        return knotTarget.contains(point) || card(at: point) != nil
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        acceptsPointer(at: convert(point, from: superview)) ? self : nil
    }

    override func scrollWheel(with event: NSEvent) {
        guard expanded, store.items.count > layout(itemCount: store.items.count).visibleCount else { return }
        let items = store.items
        let current = layout(itemCount: items.count)
        let delta = event.scrollingDeltaY > 0 ? 1 : (event.scrollingDeltaY < 0 ? -1 : 0)
        guard delta != 0 else { return }
        let next = current.scrolled(by: delta, itemCount: items.count)
        guard next != scrollOffset else { return }
        onInteraction?()
        scrollOffset = next
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        onInteraction?()
        pressedID = nil
        downPoint = point
        guard let item = card(at: point)?.item else {
            if !expanded { onRequestExpand?() }
            return
        }
        if event.modifierFlags.contains(.shift) {
            store.toggleSelection(item.id)
            return
        }
        pressedWasSelected = store.selectedIDs.contains(item.id)
        if !pressedWasSelected { store.clearSelection() }
        pressedID = item.id
    }

    override func mouseDragged(with event: NSEvent) {
        guard let id = pressedID else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - downPoint.x, point.y - downPoint.y) > 5 else { return }
        let selected = store.selection(for: id)
        guard !selected.isEmpty else { return }
        let items = store.items
        let layout = layout(itemCount: items.count)
        let drags = selected.map { card in
            let drag = NSDraggingItem(pasteboardWriter: card.url as NSURL)
            let index = items.firstIndex(of: card) ?? 0
            let frame = index >= layout.firstIndex && index < layout.firstIndex + layout.visibleCount ? layout.frame(at: index) : layout.frame(at: layout.firstIndex)
            let preview = card.kind == .image ? (NSImage(contentsOf: card.url) ?? NSWorkspace.shared.icon(forFile: card.path)) : NSWorkspace.shared.icon(forFile: card.path)
            drag.setDraggingFrame(frame, contents: preview)
            return drag
        }
        pressedID = nil
        isDragging = true
        onInteraction?()
        beginDraggingSession(with: drags, event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        defer { pressedID = nil; pressedWasSelected = false }
        let point = convert(event.locationInWindow, from: nil)
        guard let id = pressedID, let item = card(at: point)?.item, item.id == id else { return }
        if event.clickCount >= 2 {
            store.clearSelection()
            NSWorkspace.shared.open(item.kind == .link ? linkURL(item) ?? item.url : item.url)
        } else {
            if pressedWasSelected { store.clearSelection(); copy([item]) }
            else { copy(store.selection(for: id)) }
        }
    }

    override func otherMouseDown(with event: NSEvent) {
        onInteraction?()
        let point = convert(event.locationInWindow, from: nil)
        guard let item = card(at: point)?.item else { return }
        PhotoPreview.shared.show(item.url)
    }

    private func copy(_ items: [HangingPhoto]) {
        guard !items.isEmpty else { return }
        let objects = items.map { item -> NSPasteboardItem in
            let object = NSPasteboardItem()
            object.setString(item.url.absoluteString, forType: .fileURL)
            return object
        }
        let first = objects[0]
        let values = items.compactMap { item -> String? in
            switch item.kind {
            case .link: return linkURL(item)?.absoluteString
            case .note: return try? String(contentsOf: item.url, encoding: .utf8)
            default: return nil
            }
        }
        if let text = ClipboardCard.copyText(values) { first.setString(text, forType: .string) }
        if items.count == 1 {
            let item = items[0]
            if item.kind == .image, let tiff = NSImage(contentsOf: item.url)?.tiffRepresentation {
                first.setData(tiff, forType: .tiff)
            } else if item.kind == .link, let url = linkURL(item) {
                first.setString(url.absoluteString, forType: .URL)
            }
        }
        first.setData(Data("Hangline".utf8), forType: NSPasteboard.PasteboardType(ClipboardCard.originType))
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(objects)
    }

    private func linkURL(_ item: HangingPhoto) -> URL? {
        (try? String(contentsOf: item.url, encoding: .utf8)).flatMap(ClipboardCard.shortcutAddress)
    }

    override func rightMouseDown(with event: NSEvent) {
        onInteraction?()
        let point = convert(event.locationInWindow, from: nil)
        guard let item = card(at: point)?.item else { return }
        if !store.selectedIDs.contains(item.id) { store.clearSelection() }
        let selected = store.selection(for: item.id)
        let menu = NSMenu()
        menu.addItem(withTitle: "复制", action: #selector(copyMenu(_:)), keyEquivalent: "").target = self
        menu.items.last?.representedObject = selected.map(\.id)
        if selected.count == 1 {
            let pin = NSMenuItem(title: item.isPinned ? "取消固定卡片" : "固定卡片", action: #selector(pinMenu(_:)), keyEquivalent: "")
            pin.target = self
            pin.representedObject = item.id
            menu.addItem(pin)
            if store.held == nil {
                let hold = NSMenuItem(title: "置前查看", action: #selector(holdMenu(_:)), keyEquivalent: "")
                hold.target = self
                hold.representedObject = item.id
                menu.addItem(hold)
            }
        }
        let remove = NSMenuItem(title: "取下", action: #selector(removeSelected(_:)), keyEquivalent: "")
        remove.target = self
        remove.representedObject = selected.map(\.id)
        menu.addItem(remove)
        if store.canUndo {
            menu.addItem(withTitle: "撤销取下", action: #selector(undoTakeDown), keyEquivalent: "").target = self
        }
        menu.popUp(positioning: nil, at: point, in: self)
    }

    @objc private func copyMenu(_ sender: NSMenuItem) {
        guard let ids = sender.representedObject as? [UUID] else { return }
        copy(ids.compactMap { id in store.items.first { $0.id == id } })
    }

    @objc private func pinMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, let item = store.items.first(where: { $0.id == id }) else { return }
        store.setPinned(id, !item.isPinned)
    }

    @objc private func holdMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        _ = store.hold(id)
    }

    @objc private func removeSelected(_ sender: NSMenuItem) {
        guard let ids = sender.representedObject as? [UUID] else { return }
        store.removeMany(ids)
    }

    @objc private func undoTakeDown() {
        if store.undo() { onRequestExpand?() }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onInteraction?()
        return sender.draggingSource as? RopeView === self ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        var added = false
        for url in urls.reversed() where store.add(url) != nil { added = true }
        if added { onRequestExpand?() }
        return added
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        isDragging = false
    }
}

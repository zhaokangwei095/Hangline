import AppKit

final class HoverZoomOverlay {
    private let panel: NSPanel

    init(image: NSImage, cardFrame: CGRect, screen: NSScreen) {
        let work = screen.visibleFrame
        let maxWidth = min(560, work.width - 40)
        let maxHeight = min(420, work.height - 80)
        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0 else {
            panel = NSPanel()
            return
        }
        let scale = min(maxWidth / imageSize.width, maxHeight / imageSize.height, 1)
        let size = NSSize(width: imageSize.width * scale + 40, height: imageSize.height * scale + 40)
        var frame = CGRect(x: work.midX - size.width / 2, y: work.midY - size.height / 2, width: size.width, height: size.height)
        frame.origin.y = max(work.minY + 20, frame.minY)
        if frame.intersects(cardFrame) {
            frame.origin.y = cardFrame.minY - frame.height - 24 >= work.minY ? cardFrame.minY - frame.height - 24 : min(work.maxY - frame.height, cardFrame.maxY + 24)
        }

        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let view = NSImageView(frame: panel.contentView?.bounds ?? frame)
        view.image = image
        view.imageScaling = .scaleProportionallyUpOrDown
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.96).cgColor
        view.layer?.cornerRadius = 8
        view.layer?.masksToBounds = true
        panel.contentView = view
        panel.orderFrontRegardless()
    }

    func close() { panel.orderOut(nil) }
}

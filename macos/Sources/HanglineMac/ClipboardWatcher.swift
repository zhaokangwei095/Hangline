import AppKit
import HanglineMacCore
import UniformTypeIdentifiers

final class ClipboardWatcher {
    var onImage: ((Data) -> Void)?
    var onText: ((String, HangingKind) -> Void)?

    private var imagesEnabled = false
    private var notesEnabled = false
    private var linksEnabled = false
    private var timer: Timer?
    private var changeCount = 0

    deinit { timer?.invalidate() }

    func configure(images: Bool, notes: Bool, links: Bool) {
        imagesEnabled = images
        notesEnabled = notes
        linksEnabled = links
        timer?.invalidate()
        timer = nil
        guard images || notes || links else { return }

        // Enabling capture should not import whatever was already on the pasteboard.
        changeCount = NSPasteboard.general.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.check() }
    }

    private func check() {
        let pasteboard = NSPasteboard.general
        let revision = pasteboard.changeCount
        guard revision != changeCount else { return }
        changeCount = revision
        let types = Set((pasteboard.types ?? []).map(\.rawValue))
        guard ClipboardCard.allowsCapture(types: types) else { return }

        if types.contains(where: { UTType($0)?.conforms(to: .image) == true }) {
            guard imagesEnabled, let image = NSImage(pasteboard: pasteboard),
                  let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  bitmap.width <= 80_000_000 / max(1, bitmap.height),
                  let png = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:]),
                  png.count <= 64 * 1024 * 1024, pasteboard.changeCount == revision else { return }
            onImage?(png)
            return
        }

        guard notesEnabled || linksEnabled,
              let text = pasteboard.string(forType: .string) ?? pasteboard.string(forType: .URL),
              pasteboard.changeCount == revision,
              let kind = ClipboardCard.kind(of: text, notesEnabled: notesEnabled, linksEnabled: linksEnabled) else { return }
        onText?(text, kind)
    }
}

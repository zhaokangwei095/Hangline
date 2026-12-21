import AppKit
import QuickLookUI

final class PhotoPreview: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = PhotoPreview()
    private var url: URL?

    func show(_ url: URL) {
        self.url = url
        let panel = QLPreviewPanel.shared()!
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { url == nil ? 0 : 1 }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        url as NSURL?
    }
}

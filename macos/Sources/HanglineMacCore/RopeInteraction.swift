import Foundation
import CoreGraphics

public struct RopeCardLayout {
    private let width: CGFloat
    private let drop: CGFloat
    public let visibleCount: Int
    public let firstIndex: Int

    public init(width: CGFloat, drop: CGFloat, itemCount: Int, scrollOffset: Int = 0) {
        self.width = width
        self.drop = drop
        visibleCount = min(itemCount, max(1, Int((width - 100) / 124)))
        firstIndex = min(max(0, scrollOffset), max(0, itemCount - visibleCount))
    }

    public var visibleIndices: Range<Int> { firstIndex..<(firstIndex + visibleCount) }

    public func frame(at index: Int) -> CGRect {
        let slot = index - firstIndex
        return CGRect(x: width - 128 - CGFloat(slot) * 124, y: 28 + min(120, drop), width: 112, height: 118)
    }

    public func index(at point: CGPoint) -> Int? {
        visibleIndices.first { frame(at: $0).contains(point) }
    }

    public func scrolled(by delta: Int, itemCount: Int) -> Int {
        min(max(0, firstIndex + delta), max(0, itemCount - visibleCount))
    }
}

public struct HoverZoomDwell {
    private var candidate: UUID?
    private var showAt: TimeInterval = 0

    public init() {}

    public mutating func update(_ imageID: UUID?, now: TimeInterval) -> Bool {
        if candidate != imageID {
            candidate = imageID
            showAt = now + 0.350
        }
        return imageID != nil && now >= showAt - 1e-9
    }
}

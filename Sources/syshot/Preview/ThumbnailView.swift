import AppKit

/// The thumbnail's content view: click, drag out, swipe away, hover.
@MainActor
final class ThumbnailView: NSView, NSDraggingSource {
    var onClick: (() -> Void)?
    var onDragBegan: (() -> Void)?
    /// The argument is true when the file was accepted by a drop target.
    var onDragEnded: ((Bool) -> Void)?
    var onSwipeAway: (() -> Void)?
    var onHover: ((Bool) -> Void)?

    private static let dragThreshold: CGFloat = 4
    private static let swipeThreshold: CGFloat = 40

    private let image: NSImage
    private let fileURL: URL
    private var mouseDownPoint: NSPoint?
    private var isDragging = false
    private var swipeDistance: CGFloat = 0

    init(frame: NSRect, image: NSImage, fileURL: URL) {
        self.image = image
        self.fileURL = fileURL
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
        layer?.contents = image
        layer?.contentsGravity = .resizeAspectFill
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // The panel never becomes key, so the first click must count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = event.locationInWindow
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isDragging, let start = mouseDownPoint else { return }
        let point = event.locationInWindow
        guard hypot(point.x - start.x, point.y - start.y) > Self.dragThreshold else { return }
        isDragging = true
        let item = NSDraggingItem(pasteboardWriter: fileURL as NSURL)
        item.setDraggingFrame(bounds, contents: image)
        onDragBegan?()
        beginDraggingSession(with: [item], event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        defer { mouseDownPoint = nil }
        if !isDragging { onClick?() }
    }

    /// Two-finger horizontal swipe on a trackpad.
    override func scrollWheel(with event: NSEvent) {
        if event.phase == .began { swipeDistance = 0 }
        swipeDistance += event.scrollingDeltaX
        if abs(swipeDistance) > Self.swipeThreshold {
            swipeDistance = 0
            onSwipeAway?()
        }
    }

    // MARK: - NSDraggingSource

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move] : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        // An empty operation means the drag was cancelled or refused.
        onDragEnded?(operation != [])
    }
}

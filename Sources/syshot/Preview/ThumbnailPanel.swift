import AppKit
import ImageIO

/// The floating thumbnail in the bottom-right corner after a capture,
/// modeled on the one macOS shows.
///
/// - Left alone for a few seconds, or swiped away: the screenshot is saved.
/// - Clicked: saved and opened.
/// - Dragged and dropped somewhere: delivered there only, not saved.
/// - A cancelled drag leaves the thumbnail in place.
@MainActor
final class ThumbnailPanel {
    private static var current: ThumbnailPanel?

    private static let margin: CGFloat = 16
    private static let maxSide: CGFloat = 200
    private static let lifetime: TimeInterval = 5

    private let panel: NSPanel
    private let screen: NSScreen
    private let shot: PendingShot
    private var timer: Timer?
    private var isClosing = false
    private var isHovering = false
    private var isDragging = false

    /// Returns false if the thumbnail could not be shown; the caller should
    /// then save the shot right away.
    static func show(shot: PendingShot, on screen: NSScreen) -> Bool {
        dismissCurrent()
        guard let image = loadThumbnail(shot.tempURL) else { return false }
        current = ThumbnailPanel(image: image, shot: shot, screen: screen)
        return true
    }

    /// Removes the visible thumbnail immediately and saves its screenshot.
    /// Returns true if there was one.
    @discardableResult
    static func dismissCurrent() -> Bool {
        guard let current else { return false }
        current.shot.commit()
        current.close(animated: false)
        return true
    }

    private init(image: NSImage, shot: PendingShot, screen: NSScreen) {
        self.screen = screen
        self.shot = shot

        // Longest side is `maxSide` points; the aspect ratio is kept.
        let ratio = image.size.width / max(image.size.height, 1)
        let size = ratio >= 1
            ? NSSize(width: Self.maxSide, height: (Self.maxSide / ratio).rounded())
            : NSSize(width: (Self.maxSide * ratio).rounded(), height: Self.maxSide)

        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false

        let view = ThumbnailView(frame: NSRect(origin: .zero, size: size), image: image, fileURL: shot.tempURL)
        view.onClick = { [weak self] in
            guard let self else { return }
            let saved = self.shot.commit()
            self.close(animated: true)
            if let saved { NSWorkspace.shared.open(saved) }
        }
        view.onDragBegan = { [weak self] in
            self?.isDragging = true
            self?.timer?.invalidate()
        }
        view.onDragEnded = { [weak self] dropped in
            guard let self else { return }
            self.isDragging = false
            if dropped {
                self.shot.discardAfterDrop()
                self.close(animated: false)
            } else if !self.isHovering {
                self.scheduleClose()
            }
        }
        view.onSwipeAway = { [weak self] in self?.saveAndClose() }
        view.onHover = { [weak self] inside in
            guard let self else { return }
            self.isHovering = inside
            if inside {
                self.timer?.invalidate()
            } else if !self.isDragging {
                self.scheduleClose()
            }
        }
        panel.contentView = view

        // Slide in from beyond the right edge.
        let target = restingFrame(size: size)
        panel.setFrame(target.offsetBy(dx: target.width + Self.margin * 2, dy: 0), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(target, display: true)
            panel.animator().alphaValue = 1
        }
        scheduleClose()
    }

    private func restingFrame(size: NSSize) -> NSRect {
        let visible = screen.visibleFrame
        return NSRect(x: visible.maxX - size.width - Self.margin,
                      y: visible.minY + Self.margin,
                      width: size.width, height: size.height)
    }

    private func scheduleClose() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Self.lifetime, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isDragging, !self.isHovering else { return }
                self.saveAndClose()
            }
        }
    }

    private func saveAndClose() {
        shot.commit()
        close(animated: true)
    }

    private func close(animated: Bool) {
        guard !isClosing else { return }
        isClosing = true
        timer?.invalidate()
        if Self.current === self { Self.current = nil }
        guard animated else {
            panel.orderOut(nil)
            return
        }
        let panel = self.panel
        let offscreen = panel.frame.offsetBy(dx: panel.frame.width + Self.margin * 2, dy: 0)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().setFrame(offscreen, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }

    /// Decodes a small copy instead of the full (often 4K+) PNG.
    private static func loadThumbnail(_ url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxSide * 3),
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }
}

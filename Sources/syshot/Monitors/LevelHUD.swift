import AppKit

/// Shows a monitor's new brightness or volume on that monitor, the way macOS
/// shows its own.
///
/// - macOS 13–15: the system's own indicator, through the private
///   `OSDManager` (see `SystemOSD`).
/// - macOS 26 and later draw that indicator inside Control Center, which
///   cannot be asked to show it for a monitor. `LevelHUD` draws a copy:
///   a Liquid Glass capsule in the top-right corner with the symbol and
///   sixteen segments, measured from the system one.
@MainActor
final class LevelHUD {
    enum Kind {
        case brightness, volume
    }

    private static var shared: LevelHUD?

    private static let size = NSSize(width: 308, height: 66)
    /// Distance from the menu bar and from the right edge of the screen.
    private static let margin: CGFloat = 10
    private static let lifetime: TimeInterval = 1.5

    private let panel: NSPanel
    private let icon = NSImageView()
    private let bar = SegmentedLevelBar()
    private var hideTimer: Timer?
    /// Bumped on every show, so a fade-out that was overtaken does not hide
    /// the panel.
    private var generation = 0

    /// `level` is 0…1, how many of the sixteen segments are lit.
    static func show(_ kind: Kind, level: Double, on displayID: CGDirectDisplayID) {
        let level = min(max(level, 0), 1)
        if #unavailable(macOS 26),
           SystemOSD.show(kind == .brightness ? .brightness : (level == 0 ? .mute : .volume),
                          filled: Int((level * 100).rounded()), total: 100, on: displayID) {
            return
        }
        guard let screen = ActiveDisplayResolver.screen(for: displayID) else { return }
        let hud = shared ?? LevelHUD()
        shared = hud
        hud.show(kind, level: level, on: screen)
    }

    static func hide() {
        shared?.panel.orderOut(nil)
        shared = nil
    }

    private init() {
        let frame = NSRect(origin: .zero, size: Self.size)
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true

        let content = NSView(frame: frame)
        icon.frame = NSRect(x: 22, y: 0, width: 34, height: frame.height)
        icon.imageScaling = .scaleNone
        icon.imageAlignment = .alignCenter
        icon.symbolConfiguration = .init(pointSize: 25, weight: .medium)
        icon.contentTintColor = .white
        bar.frame = NSRect(x: 62.5, y: (frame.height - 4) / 2, width: 214, height: 4)
        content.addSubview(icon)
        content.addSubview(bar)

        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: frame)
            glass.cornerRadius = frame.height / 2
            // Clear glass with a light shade, so the white symbol and bar
            // read on light content too.
            glass.style = .clear
            glass.tintColor = NSColor.black.withAlphaComponent(0.16)
            glass.contentView = content
            panel.contentView = glass
            panel.hasShadow = false  // the glass draws its own edge
        } else {
            // Only used if the system indicator is not available.
            let effect = NSVisualEffectView(frame: frame)
            effect.material = .hudWindow
            effect.appearance = NSAppearance(named: .vibrantDark)
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = frame.height / 2
            effect.layer?.masksToBounds = true
            effect.addSubview(content)
            panel.contentView = effect
            panel.hasShadow = true
        }
    }

    private func show(_ kind: Kind, level: Double, on screen: NSScreen) {
        icon.image = Self.symbol(kind, level: level)
        bar.level = level

        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: screen.frame.maxX - Self.size.width - Self.margin,
                                     y: visible.maxY - Self.size.height - Self.margin))
        generation += 1
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                panel.animator().alphaValue = 1
            }
        } else {
            panel.alphaValue = 1
        }

        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: Self.lifetime, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.fadeOut() }
        }
    }

    private func fadeOut() {
        let generation = self.generation
        let panel = self.panel
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.35
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.generation == generation else { return }
                panel.orderOut(nil)
            }
        })
    }

    private static func symbol(_ kind: Kind, level: Double) -> NSImage? {
        switch kind {
        case .brightness:
            return NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: nil)
        case .volume where level <= 0:
            return NSImage(systemSymbolName: "speaker.slash.fill", accessibilityDescription: nil)
        case .volume:
            // Waves light up with the level, as in the system indicator.
            return NSImage(systemSymbolName: "speaker.wave.3.fill", variableValue: level, accessibilityDescription: nil)
        }
    }
}

/// Sixteen segments filled from the left up to `level` (0…1); a partly
/// filled segment shows finer steps.
private final class SegmentedLevelBar: NSView {
    var level: Double = 0 {
        didSet { needsDisplay = true }
    }

    private static let segments = 16
    private static let gap: CGFloat = 1.25

    override func draw(_ dirtyRect: NSRect) {
        let count = Self.segments
        let width = (bounds.width - Self.gap * CGFloat(count - 1)) / CGFloat(count)
        let filled = min(max(level, 0), 1) * Double(count)

        for index in 0..<count {
            let rect = NSRect(x: CGFloat(index) * (width + Self.gap), y: 0, width: width, height: bounds.height)
            let segment = NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1)
            NSColor.white.withAlphaComponent(0.5).setFill()
            segment.fill()

            let fill = min(max(filled - Double(index), 0), 1)
            guard fill > 0 else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSRect(x: rect.minX, y: rect.minY, width: rect.width * fill, height: rect.height).clip()
            NSColor.white.setFill()
            segment.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

/// The system's own brightness and volume indicator, as macOS 13–15 show it
/// for their displays and speakers, through the private `OSDManager`.
///
/// On macOS 26 and later the call still exists but shows nothing.
@MainActor
enum SystemOSD {
    enum Image: Int64 {
        case brightness = 1
        case volume = 3
        case mute = 4
    }

    private typealias Show = @convention(c) (
        AnyObject, Selector, Int64, UInt32, UInt32, UInt32, UInt32, UInt32, Bool) -> Void

    private static let selector = NSSelectorFromString(
        "showImage:onDisplayID:priority:msecUntilFade:filledChiclets:totalChiclets:locked:")

    private static let manager: NSObject? = {
        guard dlopen("/System/Library/PrivateFrameworks/OSD.framework/OSD", RTLD_NOW) != nil,
              let type = NSClassFromString("OSDManager") as? NSObject.Type,
              type.instancesRespond(to: selector) else { return nil }
        return type.perform(NSSelectorFromString("sharedManager"))?.takeUnretainedValue() as? NSObject
    }()

    /// Returns false if the system indicator is not available.
    static func show(_ image: Image, filled: Int, total: Int, on displayID: CGDirectDisplayID) -> Bool {
        guard let manager, total > 0 else { return false }
        let show = unsafeBitCast(manager.method(for: selector), to: Show.self)
        show(manager, selector, image.rawValue, displayID,
             0x1F4,  // default priority
             1000,  // ms until it fades
             UInt32(filled), UInt32(total), false)
        return true
    }
}

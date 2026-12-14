import AppKit

/// Sees the brightness, volume and mute keys of any keyboard before macOS
/// does, and keeps the presses it handles from reaching macOS.
///
/// The keys reach macOS in two forms: as media key events (volume and mute
/// everywhere, brightness from some keyboards) and, for brightness on Apple's
/// Magic Keyboard, as ordinary key events with their own key codes. Both are
/// watched. Other key events are passed on untouched and never looked at
/// beyond their key code.
///
/// Built on an active event tap, which needs Accessibility access: without
/// it the initializer returns nil.
final class MediaKeyTap {
    enum Key: Int {
        // NX_KEYTYPE_* from IOKit's ev_keymap.h
        case volumeUp = 0
        case volumeDown = 1
        case brightnessUp = 2
        case brightnessDown = 3
        case mute = 7
    }

    /// Returns true if it handled the key; macOS then never sees the press.
    typealias Handler = @MainActor (Key) -> Bool

    private static let systemDefinedEvent: UInt32 = 14  // NX_SYSDEFINED
    private static let auxControlButtons: Int16 = 8  // NX_SUBTYPE_AUX_CONTROL_BUTTONS
    /// Key codes of the brightness keys when they come as key events.
    private static let keyCodes: [Int64: Key] = [144: .brightnessUp, 145: .brightnessDown]

    private let handler: Handler
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    /// Keys whose key-down was kept from macOS, so their key-up is too.
    private var swallowed = Set<Key>()

    init?(handler: @escaping Handler) {
        self.handler = handler
        let mask = CGEventMask(1) << Self.systemDefinedEvent
            | CGEventMask(1) << CGEventType.keyDown.rawValue
            | CGEventMask(1) << CGEventType.keyUp.rawValue
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let tap = Unmanaged<MediaKeyTap>.fromOpaque(userInfo).takeUnretainedValue()
                // The tap is added to the main run loop.
                return MainActor.assumeIsolated { tap.handle(type, event) }
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return nil }
        self.port = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    deinit {
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    @MainActor
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS turns off a tap that is slow or when the user types into a
            // secure field; turn it back on.
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return pass

        case .keyDown, .keyUp:
            guard let key = Self.keyCodes[event.getIntegerValueField(.keyboardEventKeycode)] else { return pass }
            return press(key, isDown: type == .keyDown) ? nil : pass

        default:
            guard type.rawValue == Self.systemDefinedEvent,
                  let nsEvent = NSEvent(cgEvent: event),
                  nsEvent.type == .systemDefined,
                  nsEvent.subtype.rawValue == Self.auxControlButtons,
                  let key = Key(rawValue: (nsEvent.data1 & 0xFFFF_0000) >> 16) else { return pass }
            let isDown = (nsEvent.data1 & 0xFF00) >> 8 == 0x0A  // 0x0B is key-up
            return press(key, isDown: isDown) ? nil : pass
        }
    }

    /// Returns true if the event should be kept from macOS.
    @MainActor
    private func press(_ key: Key, isDown: Bool) -> Bool {
        guard isDown else {
            return swallowed.remove(key) != nil
        }
        // Held keys repeat as further key-downs.
        if handler(key) {
            swallowed.insert(key)
            return true
        }
        swallowed.remove(key)
        return false
    }
}

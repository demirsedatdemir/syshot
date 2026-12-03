import Foundation

/// Turns off macOS's own "Save picture of screen as a file" (⇧⌘3) shortcut
/// while syshot runs, and hands it back on quit.
///
/// Uses the undocumented `CGSSetSymbolicHotKeyEnabled`. The change lasts for
/// the login session only and never touches the preferences file, so the
/// user's setting in System Settings stays the source of truth.
enum SystemShortcut {
    /// Symbolic hot key ID of "Save picture of screen as a file".
    private static let saveScreenToFile: UInt32 = 28

    private typealias IsEnabled = @convention(c) (UInt32) -> Bool
    private typealias SetEnabled = @convention(c) (UInt32, Bool) -> Int32

    private static let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_NOW)
    private static let isEnabled = dlsym(handle, "CGSIsSymbolicHotKeyEnabled").map { unsafeBitCast($0, to: IsEnabled.self) }
    private static let setEnabled = dlsym(handle, "CGSSetSymbolicHotKeyEnabled").map { unsafeBitCast($0, to: SetEnabled.self) }

    private static var tookOver = false

    /// The persistent preference from System Settings (enabled when absent).
    private static var userPrefersEnabled: Bool {
        let all = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys")
        let entry = all?[String(saveScreenToFile)] as? [String: Any]
        return (entry?["enabled"] as? NSNumber)?.boolValue ?? true
    }

    static func disable() {
        guard let isEnabled, let setEnabled else {
            Log.write("cannot disable the system ⌘⇧3 shortcut: CGS functions not found")
            return
        }
        // Take over even if it is already off: a previous syshot may have been
        // killed without restoring it, and we still want to restore on quit.
        tookOver = true
        let error = isEnabled(saveScreenToFile) ? setEnabled(saveScreenToFile, false) : 0
        Log.write("system ⌘⇧3 shortcut disabled (error \(error), enabled now: \(isEnabled(saveScreenToFile)))")
    }

    static func restore() {
        guard tookOver, let setEnabled else { return }
        let enabled = userPrefersEnabled
        _ = setEnabled(saveScreenToFile, enabled)
        tookOver = false
        Log.write("system ⌘⇧3 shortcut restored to the user's preference: \(enabled ? "on" : "off")")
    }
}

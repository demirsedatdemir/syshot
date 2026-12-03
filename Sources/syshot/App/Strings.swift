import Foundation

/// User-facing strings, kept in `Resources/en.lproj/Localizable.strings`.
enum Strings {
    static var captureThisScreen: String { localized("menu.capture") }
    static var launchAtLogin: String { localized("menu.launchAtLogin") }
    static var quit: String { localized("menu.quit") }
    /// File name prefix for saved screenshots.
    static var filePrefix: String { localized("file.prefix") }

    private static func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }
}

import Foundation

/// User-facing strings, kept in `Resources/en.lproj/Localizable.strings`.
enum Strings {
    static var captureThisScreen: String { localized("menu.capture") }
    static var launchAtLogin: String { localized("menu.launchAtLogin") }
    static var quit: String { localized("menu.quit") }
    /// File name prefix for saved screenshots.
    static var filePrefix: String { localized("file.prefix") }

    static var monitorKeys: String { localized("menu.monitorKeys") }
    static var monitorKeysHelp: String { localized("menu.monitorKeys.help") }
    static var allowAccessibilityAccess: String { localized("menu.monitorKeys.allowAccess") }
    static var lookingForMonitors: String { localized("menu.monitorKeys.searching") }
    static var noExternalMonitors: String { localized("menu.monitorKeys.noMonitors") }

    /// "DELL S2725QC: brightness and volume", "…: brightness by dimming"
    /// or "…: not supported".
    static func monitorStatus(_ name: String, controls: [DDCService.Control], dimming: Bool) -> String {
        var names = controls.map { control in
            switch control {
            case .brightness: return localized("menu.monitorKeys.brightness")
            case .volume: return localized("menu.monitorKeys.volume")
            }
        }
        if dimming {
            names.insert(localized("menu.monitorKeys.dimming"), at: 0)
        }
        let detail = names.isEmpty ? localized("menu.monitorKeys.unsupported") : ListFormatter.localizedString(byJoining: names)
        return String(format: localized("menu.monitorKeys.status"), name, detail)
    }

    private static func localized(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }
}

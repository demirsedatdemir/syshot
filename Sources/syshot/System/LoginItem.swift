import Foundation
import ServiceManagement

/// "Launch at Login", backed by `SMAppService`.
enum LoginItem {
    private static let configuredKey = "loginItemConfigured"

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            Log.write("could not change launch at login: \(error)")
        }
    }

    /// Turns the login item on once, on first launch. After that the user's
    /// choice in the menu (or System Settings) is left alone.
    static func enableOnFirstLaunch() {
        guard !UserDefaults.standard.bool(forKey: configuredKey) else { return }
        do {
            try SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: configuredKey)
            Log.write("launch at login enabled")
        } catch {
            Log.write("could not enable launch at login: \(error)")
        }
    }
}

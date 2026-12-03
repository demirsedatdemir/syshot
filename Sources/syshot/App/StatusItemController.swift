import AppKit

/// The menu bar icon and its menu.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let loginItem = NSMenuItem(title: Strings.launchAtLogin, action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    override init() {
        super.init()

        if let url = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "svg"),
           let icon = NSImage(contentsOf: url) {
            icon.size = NSSize(width: 18, height: 18)
            icon.isTemplate = true  // adapts to light and dark menu bars
            statusItem.button?.image = icon
        } else {
            statusItem.button?.title = "Syshot"
        }

        let capture = NSMenuItem(title: Strings.captureThisScreen, action: #selector(capture), keyEquivalent: "3")
        capture.keyEquivalentModifierMask = [.command, .shift]
        capture.target = self
        loginItem.target = self

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(capture)
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: Strings.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        // The user may also change this in System Settings; read it fresh.
        loginItem.state = LoginItem.isEnabled ? .on : .off
    }

    @objc private func capture() {
        // Let the menu close first so it does not end up in the screenshot.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            ScreenCapturer.captureScreenUnderMouse()
        }
    }

    @objc private func toggleLaunchAtLogin() {
        LoginItem.setEnabled(!LoginItem.isEnabled)
    }
}

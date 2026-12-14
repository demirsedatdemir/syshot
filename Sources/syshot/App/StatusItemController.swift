import AppKit

/// The menu bar icon and its menu.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let loginItem = NSMenuItem(title: Strings.launchAtLogin, action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
    private let monitorKeysItem = NSMenuItem(title: Strings.monitorKeys, action: #selector(toggleMonitorKeys), keyEquivalent: "")
    /// The lines under "Control Monitors with Keyboard", rebuilt on every open.
    private var monitorDetailItems: [NSMenuItem] = []
    private let monitorKeys: MonitorKeys

    init(monitorKeys: MonitorKeys) {
        self.monitorKeys = monitorKeys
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
        monitorKeysItem.target = self
        monitorKeysItem.toolTip = Strings.monitorKeysHelp

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(capture)
        menu.addItem(.separator())
        if MonitorKeys.isSupported {
            menu.addItem(monitorKeysItem)
            menu.addItem(.separator())
        }
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: Strings.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        // The user may also change this in System Settings; read it fresh.
        loginItem.state = LoginItem.isEnabled ? .on : .off
        if MonitorKeys.isSupported {
            updateMonitorItems(in: menu)
        }
    }

    private func updateMonitorItems(in menu: NSMenu) {
        monitorKeysItem.state = monitorKeys.isEnabled ? .on : .off
        monitorDetailItems.forEach(menu.removeItem)
        monitorDetailItems = []
        guard monitorKeys.isEnabled else { return }

        if !monitorKeys.hasAccessibilityAccess {
            let allow = NSMenuItem(title: Strings.allowAccessibilityAccess, action: #selector(openAccessibilitySettings), keyEquivalent: "")
            allow.target = self
            allow.indentationLevel = 1
            monitorDetailItems.append(allow)
        }
        let lines: [String]
        if monitorKeys.isSearching {
            lines = [Strings.lookingForMonitors]
        } else if monitorKeys.statuses.isEmpty {
            lines = [Strings.noExternalMonitors]
        } else {
            lines = monitorKeys.statuses.map { Strings.monitorStatus($0.name, controls: $0.controls, dimming: $0.dimming) }
        }
        for line in lines {
            let item = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            item.isEnabled = false
            item.indentationLevel = 1
            monitorDetailItems.append(item)
        }

        var index = menu.index(of: monitorKeysItem) + 1
        for item in monitorDetailItems {
            menu.insertItem(item, at: index)
            index += 1
        }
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

    @objc private func toggleMonitorKeys() {
        monitorKeys.setEnabled(!monitorKeys.isEnabled)
    }

    @objc private func openAccessibilitySettings() {
        monitorKeys.openAccessibilitySettings()
    }
}

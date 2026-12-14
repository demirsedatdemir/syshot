import AppKit

/// "Control Monitors with Keyboard": the keyboard's brightness and volume
/// keys set an external monitor's own brightness and volume over DDC, as if
/// its buttons had been used.
///
/// - Brightness keys change the monitor under the pointer. A monitor that
///   does not answer DDC is dimmed instead (see `SoftwareDimmer`).
/// - Volume and mute keys change the monitor that sound is playing on, when
///   macOS cannot set that monitor's volume itself (DisplayPort and HDMI audio).
/// - ⌥⇧ with either takes finer steps; ⌥ alone is left to macOS, which opens
///   Displays or Sound settings.
///
/// Keys that concern anything else (the built-in display, AirPods, …) are
/// passed on to macOS untouched.
@MainActor
final class MonitorKeys {
    struct MonitorStatus {
        let name: String
        let controls: [DDCService.Control]
        /// Brightness keys dim the picture, as the monitor does not answer DDC.
        let dimming: Bool
    }

    private static let enabledKey = "monitorKeysEnabled"

    /// Apple silicon only: DDC goes through functions Intel Macs do not have.
    static var isSupported: Bool { DDCService.isAvailable }

    private(set) var isEnabled = UserDefaults.standard.bool(forKey: enabledKey)
    /// External monitors found by the last search, supported or not.
    private(set) var statuses: [MonitorStatus] = []
    private(set) var isSearching = false

    private var monitors: [CGDirectDisplayID: ExternalMonitor] = [:]
    private let dimmer = SoftwareDimmer()
    /// External displays without DDC brightness that macOS cannot set either.
    private var dimmable: Set<CGDirectDisplayID> = []
    private var tap: MediaKeyTap?
    private var accessTimer: Timer?
    private var searchTimer: Timer?
    private var searchGeneration = 0
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    var hasAccessibilityAccess: Bool { AXIsProcessTrusted() }

    /// Picks up where the last session left off; asks for nothing.
    func start() {
        guard Self.isSupported, isEnabled else { return }
        activate(askForAccess: false)
    }

    func setEnabled(_ enabled: Bool) {
        guard Self.isSupported, enabled != isEnabled else { return }
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
        Log.write("monitor keys \(enabled ? "on" : "off")")
        if enabled {
            activate(askForAccess: true)
        } else {
            deactivate()
        }
    }

    /// Undoes dimming when Syshot quits.
    func stop() {
        dimmer.restoreAll()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Lifecycle

    private func activate(askForAccess: Bool) {
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification, searchDelay: 2)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification, searchDelay: 3)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.screensDidWakeNotification, searchDelay: 3)
        searchForMonitors()
        installTap(askForAccess: askForAccess)
    }

    private func deactivate() {
        tap = nil
        accessTimer?.invalidate()
        accessTimer = nil
        searchTimer?.invalidate()
        searchTimer = nil
        for (center, observer) in observers { center.removeObserver(observer) }
        observers = []
        searchGeneration += 1  // drop a search still under way
        monitors = [:]
        dimmable = []
        dimmer.restoreAll()
        statuses = []
        isSearching = false
        LevelHUD.hide()
    }

    private func installTap(askForAccess: Bool) {
        guard tap == nil else { return }
        let options = ["AXTrustedCheckOptionPrompt": askForAccess] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            // Wait for the user to allow it in System Settings.
            if accessTimer == nil {
                Log.write("monitor keys: waiting for Accessibility access")
                accessTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                    Task { @MainActor in self?.installTap(askForAccess: false) }
                }
            }
            return
        }
        accessTimer?.invalidate()
        accessTimer = nil
        tap = MediaKeyTap { [weak self] key in self?.handle(key) ?? false }
        Log.write(tap == nil ? "monitor keys: could not install the key event tap" : "monitor keys: listening")
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, searchDelay: TimeInterval) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleSearch(after: searchDelay) }
        }
        observers.append((center, observer))
    }

    // MARK: - Finding monitors

    /// Monitors are slow to answer right after they connect or wake.
    private func scheduleSearch(after delay: TimeInterval, isRetry: Bool = false) {
        searchTimer?.invalidate()
        searchTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.searchForMonitors(isRetry: isRetry) }
        }
    }

    private func searchForMonitors(isRetry: Bool = false) {
        searchGeneration += 1
        let generation = searchGeneration
        let displays: [(id: CGDirectDisplayID, name: String)] = NSScreen.screens.compactMap { screen in
            guard let id = ActiveDisplayResolver.displayID(for: screen), CGDisplayIsBuiltin(id) == 0 else { return nil }
            return (id, screen.localizedName)
        }
        isSearching = true

        // On the DDC queue, so it never overlaps with a write in progress.
        DDCLink.queue.async { [weak self] in
            let services = DDCDiscovery.services(for: displays.map(\.id))
            let found = displays.map { display in
                let service = services[display.id]
                var readings: [DDCService.Control: DDCService.Reading] = [:]
                for control in DDCService.Control.allCases {
                    readings[control] = service?.read(control)
                }
                return (display, service, readings)
            }
            Task { @MainActor in
                guard let self, generation == self.searchGeneration else { return }
                self.isSearching = false
                self.monitors = [:]
                self.dimmable = []
                self.statuses = []
                for (display, service, readings) in found {
                    if let service, !readings.isEmpty {
                        self.monitors[display.id] = ExternalMonitor(
                            displayID: display.id, name: display.name, service: service, readings: readings)
                    }
                    let dimming = readings[.brightness] == nil && !SoftwareDimmer.hasSystemBrightness(display.id)
                    if dimming {
                        self.dimmable.insert(display.id)
                    }
                    self.statuses.append(MonitorStatus(
                        name: display.name,
                        controls: DDCService.Control.allCases.filter { readings[$0] != nil },
                        dimming: dimming))
                    var summary = readings.isEmpty
                        ? (service == nil ? "no DDC channel" : "does not answer DDC")
                        : readings.sorted { $0.key.rawValue < $1.key.rawValue }
                            .map { "\($0.key) \($0.value.value)/\($0.value.max)" }.joined(separator: ", ")
                    if dimming {
                        summary += "; brightness by dimming, at \(self.dimmer.level(for: display.id))"
                    }
                    Log.write("monitor keys: \(display.name): \(summary)")
                }
                self.dimmer.update(dimmable: self.dimmable)
                // A monitor that has a DDC channel but did not answer may just
                // not have been ready yet; ask once more.
                if !isRetry, found.contains(where: { $0.1 != nil && $0.2.isEmpty }) {
                    self.scheduleSearch(after: 15, isRetry: true)
                }
            }
        }
    }

    // MARK: - Keys

    private func handle(_ key: MediaKeyTap.Key) -> Bool {
        let modifiers = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers.contains(.option) && !modifiers.contains(.shift) { return false }
        let fine = modifiers.contains([.option, .shift])

        switch key {
        case .brightnessUp, .brightnessDown:
            guard let screen = ActiveDisplayResolver.screenUnderMouse(),
                  let id = ActiveDisplayResolver.displayID(for: screen) else { return false }
            let up = key == .brightnessUp
            if let monitor = monitors[id], monitor.supports(.brightness) {
                monitor.apply(.step(up: up, fine: fine), to: .brightness) { level in
                    Self.showHUD(.brightness, level, for: monitor)
                }
                return true
            }
            guard dimmable.contains(id) else { return false }
            // The same sixteen steps (⌥⇧: sixty-four) as over DDC.
            let quarters = ExternalMonitor.steps * 4
            let current = Int((dimmer.level(for: id) * Double(quarters)).rounded())
            let next = ExternalMonitor.step(from: current, max: quarters, up: up, steps: fine ? quarters : ExternalMonitor.steps)
            let level = Double(next) / Double(quarters)
            dimmer.setLevel(level, for: id)
            LevelHUD.show(.brightness, level: level, on: id)
            return true

        case .volumeUp, .volumeDown, .mute:
            guard let monitor = monitorPlayingSound() else { return false }
            let change: ExternalMonitor.Change = key == .mute ? .toggleMute : .step(up: key == .volumeUp, fine: fine)
            monitor.apply(change, to: .volume) { level in
                Self.showHUD(.volume, level, for: monitor)
            }
            return true
        }
    }

    /// The monitor whose speakers (or headphone jack) are the sound output,
    /// matched by name: macOS names a monitor's audio device after it.
    private func monitorPlayingSound() -> ExternalMonitor? {
        guard let output = AudioOutput.current(), !output.hasVolumeControl else { return nil }
        // Identical monitors are told apart on screen as "Name (1)", "Name (2)".
        let matches = monitors.values
            .filter { $0.supports(.volume) && ($0.name == output.name || $0.name.hasPrefix(output.name + " (")) }
            .sorted { $0.displayID < $1.displayID }
        if matches.count > 1,
           let screen = ActiveDisplayResolver.screenUnderMouse(),
           let id = ActiveDisplayResolver.displayID(for: screen),
           let underPointer = matches.first(where: { $0.displayID == id }) {
            return underPointer
        }
        return matches.first
    }

    private static func showHUD(_ kind: LevelHUD.Kind, _ level: ExternalMonitor.Level, for monitor: ExternalMonitor) {
        LevelHUD.show(kind, level: level.position, on: monitor.displayID)
    }
}

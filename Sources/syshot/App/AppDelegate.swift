import AppKit
import Carbon.HIToolbox

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: StatusItemController?
    private var hotKey: HotKey?
    private let monitorKeys = MonitorKeys()
    private let sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)

    func applicationDidFinishLaunching(_ notification: Notification) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let granted = CGPreflightScreenCaptureAccess()
        Log.write("Syshot \(version) started; screen recording permission: \(granted ? "granted" : "missing")")
        if !granted {
            // Shows the system prompt once; later calls are no-ops.
            CGRequestScreenCaptureAccess()
        }

        SystemShortcut.disable()
        installTerminationHandler()

        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_3), modifiers: UInt32(cmdKey | shiftKey)) {
            Task { @MainActor in ScreenCapturer.captureScreenUnderMouse() }
        }
        if hotKey == nil {
            Log.write("could not register ⌘⇧3 (another app may own it)")
        }

        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(handleURL(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))

        LoginItem.enableOnFirstLaunch()
        monitorKeys.start()
        statusItem = StatusItemController(monitorKeys: monitorKeys)
    }

    func applicationWillTerminate(_ notification: Notification) {
        PendingShot.commitAll()
        SystemShortcut.restore()
        monitorKeys.stop()
    }

    /// Routes SIGTERM (kill, reinstall, logout) through the normal quit path
    /// so the system shortcut is always handed back.
    private func installTerminationHandler() {
        signal(SIGTERM, SIG_IGN)
        sigterm.setEventHandler { NSApp.terminate(nil) }
        sigterm.resume()
    }

    /// `syshot://capture` triggers a capture without the keyboard shortcut
    /// (handy for scripts and automation tools).
    @objc private func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              URL(string: string)?.host == "capture" else { return }
        ScreenCapturer.captureScreenUnderMouse()
    }
}

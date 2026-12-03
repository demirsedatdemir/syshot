import AppKit

/// Captures the display under the pointer with the system `screencapture` tool.
@MainActor
enum ScreenCapturer {
    private static var isCapturing = false

    /// Captures into a temporary file and shows the thumbnail. The file is
    /// saved when the thumbnail goes away (see `PendingShot`).
    static func captureScreenUnderMouse() {
        guard !isCapturing else { return }
        guard let screen = ActiveDisplayResolver.screenUnderMouse(),
              let displayID = ActiveDisplayResolver.displayID(for: screen),
              let index = ActiveDisplayResolver.screencaptureDisplayIndex(for: displayID) else {
            Log.write("could not resolve the target display")
            NSSound.beep()
            return
        }
        let screenName = screen.localizedName
        isCapturing = true

        // A thumbnail still on screen is saved and removed first, so it does
        // not show up in the new screenshot. Give the window server a moment.
        let delay: TimeInterval = ThumbnailPanel.dismissCurrent() ? 0.15 : 0

        let shot = PendingShot()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // No -x: keep the system shutter sound.
        process.arguments = ["-t", "png", "-D", String(index), shot.tempURL.path]
        process.terminationHandler = { process in
            let status = process.terminationStatus
            Task { @MainActor in
                isCapturing = false
                guard status == 0 else {
                    Log.write("screencapture exited with status \(status)")
                    shot.discard()
                    return
                }
                Log.write("captured display \(index) (\(screenName))")
                if let target = ActiveDisplayResolver.screen(for: displayID),
                   ThumbnailPanel.show(shot: shot, on: target) {
                    // Saved when the thumbnail closes.
                } else {
                    shot.commit()
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            do {
                try process.run()
            } catch {
                isCapturing = false
                shot.discard()
                Log.write("could not launch screencapture: \(error)")
            }
        }
    }
}

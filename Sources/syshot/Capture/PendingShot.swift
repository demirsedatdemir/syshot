import AppKit

/// A screenshot that has been taken but not saved yet.
///
/// Mirrors the macOS behavior: the file is saved when the thumbnail goes away
/// (`commit`), and never reaches the save folder if the thumbnail is dragged
/// and dropped somewhere else (`discardAfterDrop`).
@MainActor
final class PendingShot {
    /// Temporary file. It already carries the final file name, so a drag
    /// delivers a properly named file.
    let tempURL: URL

    private let baseName: String
    private var isResolved = false
    private var tempDirectory: URL { tempURL.deletingLastPathComponent() }

    private static var unresolved: [PendingShot] = []

    init() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        baseName = "\(Strings.filePrefix) \(formatter.string(from: Date()))"

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("syshot-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        tempURL = directory.appendingPathComponent("\(baseName).png")
        Self.unresolved.append(self)
    }

    /// Moves the file into the save folder and returns its final location.
    @discardableResult
    func commit() -> URL? {
        guard resolve() else { return nil }
        defer { removeTempDirectory() }

        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: tempURL.path) else { return nil }

        let directory = Self.saveDirectory()
        var destination = directory.appendingPathComponent("\(baseName).png")
        var suffix = 2
        while fileManager.fileExists(atPath: destination.path) {
            destination = directory.appendingPathComponent("\(baseName) (\(suffix)).png")
            suffix += 1
        }
        do {
            try fileManager.moveItem(at: tempURL, to: destination)
            Log.write("saved → \(destination.path)")
            return destination
        } catch {
            Log.write("could not save: \(error)")
            return nil
        }
    }

    /// Drops the screenshot without saving it.
    func discard() {
        guard resolve() else { return }
        removeTempDirectory()
    }

    /// The thumbnail was dropped onto another app or folder: do not save.
    /// The temporary file is kept for a while because some apps (browsers,
    /// chat apps) read a dropped file a few seconds after the drop.
    func discardAfterDrop() {
        guard resolve() else { return }
        Log.write("dragged and dropped; not saved to the screenshot folder")
        let directory = tempDirectory
        DispatchQueue.main.asyncAfter(deadline: .now() + 300) {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    /// Saves everything still pending, so quitting never loses a screenshot.
    static func commitAll() {
        unresolved.forEach { $0.commit() }
    }

    /// The folder macOS itself saves screenshots to
    /// (`defaults read com.apple.screencapture location`), or the Desktop.
    static func saveDirectory() -> URL {
        let fileManager = FileManager.default
        if let custom = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            let expanded = URL(fileURLWithPath: (custom as NSString).expandingTildeInPath)
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: expanded.path, isDirectory: &isDirectory), isDirectory.boolValue {
                return expanded
            }
        }
        return fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }

    /// Marks the shot as handled; false if it already was.
    private func resolve() -> Bool {
        guard !isResolved else { return false }
        isResolved = true
        Self.unresolved.removeAll { $0 === self }
        return true
    }

    private func removeTempDirectory() {
        try? FileManager.default.removeItem(at: tempDirectory)
    }
}

import CoreGraphics
import Foundation

/// Brightness for monitors that do not answer DDC: the picture is darkened
/// through the display's gamma table.
///
/// The backlight stays as it is, so this only goes down from full, and the
/// lowest step is dim but never black. Screenshots are not affected (the
/// table applies on the way to the monitor), and macOS puts the table back
/// when Syshot quits. Levels are remembered per monitor.
@MainActor
final class SoftwareDimmer {
    private struct GammaTable {
        var red: [CGGammaValue]
        var green: [CGGammaValue]
        var blue: [CGGammaValue]

        func scaled(by factor: CGGammaValue) -> GammaTable {
            GammaTable(red: red.map { $0 * factor }, green: green.map { $0 * factor }, blue: blue.map { $0 * factor })
        }
    }

    private static let defaultsKey = "softwareBrightness"
    /// Light at the lowest step, as a share of full.
    private static let darkest = 0.05

    /// Each display's table as ColorSync set it, before any dimming.
    private var originals: [CGDirectDisplayID: GammaTable] = [:]
    /// The factor currently applied to each dimmed display's table.
    private var applied: [CGDirectDisplayID: CGGammaValue] = [:]

    private typealias CanChangeBrightness = @convention(c) (CGDirectDisplayID) -> Bool
    private static let canChangeBrightness = dlsym(
        dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
        "DisplayServicesCanChangeBrightness"
    ).map { unsafeBitCast($0, to: CanChangeBrightness.self) }

    /// Whether macOS sets this display's brightness itself: the built-in
    /// display and Apple's own monitors. Those are left alone.
    static func hasSystemBrightness(_ display: CGDirectDisplayID) -> Bool {
        CGDisplayIsBuiltin(display) != 0 || canChangeBrightness?(display) == true
    }

    /// Brightness as the keys see it, 0…1; 1 is not dimmed.
    func level(for display: CGDirectDisplayID) -> Double {
        stored[Self.key(for: display)] ?? 1
    }

    func setLevel(_ level: Double, for display: CGDirectDisplayID) {
        var levels = stored
        levels[Self.key(for: display)] = level < 1 ? level : nil
        UserDefaults.standard.set(levels, forKey: Self.defaultsKey)
        apply(level, to: display)
    }

    /// Brings the tables in line with the remembered levels: after a search
    /// for monitors, at start-up and when displays change or wake, which can
    /// reset the tables. `displays` are the ones to dim; any other display
    /// Syshot dimmed gets its own table back.
    func update(dimmable displays: Set<CGDirectDisplayID>) {
        for display in applied.keys where !displays.contains(display) {
            restore(display)
        }
        for display in originals.keys where !displays.contains(display) {
            originals[display] = nil
        }
        for display in displays {
            if let factor = applied[display], let original = originals[display],
               let current = Self.table(of: display), !Self.matches(current, original.scaled(by: factor)) {
                // macOS put its own table back: that is the original now.
                originals[display] = current
                applied[display] = nil
            }
            apply(level(for: display), to: display)
        }
    }

    /// Gives every dimmed display its own table back.
    func restoreAll() {
        for display in applied.keys {
            restore(display)
        }
        originals = [:]
    }

    private func apply(_ level: Double, to display: CGDirectDisplayID) {
        guard level < 1 else {
            restore(display)
            return
        }
        if originals[display] == nil {
            originals[display] = Self.table(of: display)
        }
        guard let original = originals[display] else { return }
        // Even steps in perceived light: the table holds encoded values,
        // which light follows with a gamma of about 2.2.
        let light = Self.darkest + (1 - Self.darkest) * max(level, 0)
        let factor = CGGammaValue(pow(light, 1 / 2.2))
        guard applied[display] != factor else { return }
        if Self.set(original.scaled(by: factor), on: display) {
            applied[display] = factor
        }
    }

    private func restore(_ display: CGDirectDisplayID) {
        guard applied[display] != nil else { return }
        if let original = originals[display] {
            _ = Self.set(original, on: display)
        }
        applied[display] = nil
    }

    private var stored: [String: Double] {
        UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: Double] ?? [:]
    }

    /// Survives reconnecting and restarts, unlike the display ID.
    private static func key(for display: CGDirectDisplayID) -> String {
        "\(CGDisplayVendorNumber(display))-\(CGDisplayModelNumber(display))-\(CGDisplaySerialNumber(display))"
    }

    private static func table(of display: CGDirectDisplayID) -> GammaTable? {
        let capacity = CGDisplayGammaTableCapacity(display)
        guard capacity > 0 else { return nil }
        var red = [CGGammaValue](repeating: 0, count: Int(capacity))
        var green = red
        var blue = red
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(display, capacity, &red, &green, &blue, &count) == .success, count > 0 else {
            return nil
        }
        return GammaTable(red: Array(red.prefix(Int(count))),
                          green: Array(green.prefix(Int(count))),
                          blue: Array(blue.prefix(Int(count))))
    }

    private static func set(_ table: GammaTable, on display: CGDirectDisplayID) -> Bool {
        let result = CGSetDisplayTransferByTable(display, UInt32(table.red.count), table.red, table.green, table.blue)
        if result != .success {
            Log.write("could not set the gamma table of display \(display): error \(result.rawValue)")
        }
        return result == .success
    }

    private static func matches(_ a: GammaTable, _ b: GammaTable) -> Bool {
        guard a.red.count == b.red.count else { return false }
        return zip(a.red, b.red).allSatisfy { abs($0 - $1) < 0.01 }
            && zip(a.green, b.green).allSatisfy { abs($0 - $1) < 0.01 }
            && zip(a.blue, b.blue).allSatisfy { abs($0 - $1) < 0.01 }
    }
}

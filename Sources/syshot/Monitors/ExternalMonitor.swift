import AppKit

/// An external monitor whose brightness and volume can be set over DDC.
///
/// Levels are cached so a key press gets an answer at once, and the monitor
/// is written in the background. After a pause the level is read back first,
/// in case it was changed with the monitor's own buttons in the meantime.
@MainActor
final class ExternalMonitor {
    typealias Control = DDCService.Control

    struct Level {
        var value: Int
        let max: Int
        /// The exponent of the curve the key steps follow, see `curve(for:)`.
        let curve: Double

        init(_ reading: DDCService.Reading, control: Control) {
            value = reading.value
            max = reading.max
            curve = ExternalMonitor.curve(for: control)
        }

        /// How far along the key steps the level is, 0…1: what the indicator
        /// shows. Each step lights one more segment; a value between two
        /// steps (set with the monitor's buttons) lights part of one.
        var position: Double {
            let grid = ExternalMonitor.grid(max: max, steps: ExternalMonitor.steps, curve: curve)
            guard let upper = grid.firstIndex(where: { $0 >= value }) else { return 1 }
            guard upper > 0, grid[upper] != value else { return Double(upper) / Double(grid.count - 1) }
            let lower = grid[upper - 1]
            let between = Double(value - lower) / Double(grid[upper] - lower)
            return (Double(upper - 1) + between) / Double(grid.count - 1)
        }
    }

    enum Change {
        case step(up: Bool, fine: Bool)
        case toggleMute
    }

    let displayID: CGDirectDisplayID
    let name: String
    /// The controls the monitor answered for, in `Control.allCases` order.
    let controls: [Control]

    /// A level older than this is read back from the monitor before it changes.
    private static let trustCachedLevelFor: TimeInterval = 10
    /// Steps from 0 to max, as on a Mac's own display; ⌥⇧ divides each by four.
    nonisolated static let steps = 16

    private let link: DDCLink
    private var levels: [Control: Level]
    private var lastChanged: [Control: Date] = [:]
    private var waiting: [Control: [(Change, (Level) -> Void)]] = [:]
    private var volumeBeforeMute: Int?

    init(displayID: CGDirectDisplayID, name: String, service: DDCService, readings: [Control: DDCService.Reading]) {
        self.displayID = displayID
        self.name = name
        self.link = DDCLink(service: service, name: name)
        self.levels = Dictionary(uniqueKeysWithValues: readings.map { ($0.key, Level($0.value, control: $0.key)) })
        self.controls = Control.allCases.filter { readings[$0] != nil }
    }

    func supports(_ control: Control) -> Bool {
        levels[control] != nil
    }

    /// Changes a control and calls `report` with the new level, at once or,
    /// if the level has to be read back first, a moment later.
    func apply(_ change: Change, to control: Control, report: @escaping (Level) -> Void) {
        guard levels[control] != nil else { return }
        if let changed = lastChanged[control], Date().timeIntervalSince(changed) < Self.trustCachedLevelFor {
            report(commit(change, to: control))
            return
        }
        // Presses that arrive while the read is under way are applied after it.
        let isReading = waiting[control] != nil
        waiting[control, default: []].append((change, report))
        guard !isReading else { return }
        link.read(control) { [weak self] reading in
            guard let self else { return }
            if let reading {
                self.levels[control] = Level(reading, control: control)
            }
            for (change, report) in self.waiting.removeValue(forKey: control) ?? [] {
                report(self.commit(change, to: control))
            }
        }
    }

    private func commit(_ change: Change, to control: Control) -> Level {
        guard var level = levels[control] else { return Level(.init(value: 0, max: 1), control: control) }
        let old = level.value
        level.value = newValue(for: change, from: level, control: control)
        levels[control] = level
        lastChanged[control] = Date()
        if level.value != old {
            link.write(control, value: level.value)
        }
        return level
    }

    private func newValue(for change: Change, from level: Level, control: Control) -> Int {
        switch change {
        case .toggleMute:
            // DDC's own mute control is missing or unreliable on many
            // monitors, so muting sets the volume to 0 and unmuting restores it.
            if level.value > 0 {
                volumeBeforeMute = level.value
                return 0
            }
            defer { volumeBeforeMute = nil }
            return volumeBeforeMute ?? Self.step(from: 0, max: level.max, up: true, steps: Self.steps, curve: level.curve)

        case let .step(up, fine):
            var value = level.value
            if control == .volume, value == 0, up, let saved = volumeBeforeMute {
                value = saved  // turning it up again unmutes, like on a Mac
            }
            if control == .volume, up { volumeBeforeMute = nil }
            return Self.step(from: value, max: level.max, up: up,
                             steps: fine ? Self.steps * 4 : Self.steps, curve: level.curve)
        }
    }

    /// Volume steps follow a curve, as hearing does. Monitors count volume
    /// in even units, and most are already loud at a tenth of their range,
    /// so even steps (0, 6, 13, …) leave no room at the quiet end. On the
    /// curve they go 0, 1, 2, 4, 6, 10, 14, … 100. Brightness steps are even.
    nonisolated static func curve(for control: Control) -> Double {
        control == .volume ? 2 : 1
    }

    /// The next point on the grid, so that values set with the monitor's own
    /// buttons snap back onto it.
    nonisolated static func step(from value: Int, max: Int, up: Bool, steps: Int, curve: Double = 1) -> Int {
        let grid = grid(max: max, steps: steps, curve: curve)
        return up ? (grid.first { $0 > value } ?? max) : (grid.last { $0 < value } ?? 0)
    }

    /// The values the keys step through: `steps` steps from 0 to `max`.
    nonisolated static func grid(max: Int, steps: Int, curve: Double) -> [Int] {
        (0...steps).map { index in
            guard index > 0 else { return 0 }
            let point = Double(max) * pow(Double(index) / Double(steps), curve)
            return Swift.max(1, Int(point.rounded()))  // the first step never rounds down to off
        }
    }
}

/// Carries one monitor's DDC traffic off the main thread.
///
/// All monitors share one serial queue: DDC is slow, but there is little of
/// it, and requests never overlap. Writes are coalesced, so holding a key
/// down sends the latest level rather than every level in between.
final class DDCLink: @unchecked Sendable {
    static let queue = DispatchQueue(label: "com.2d1ksoft.syshot.ddc", qos: .userInitiated)

    private let service: DDCService
    private let name: String
    private let lock = NSLock()
    private var pending: [DDCService.Control: Int] = [:]
    private var isFlushing = false

    init(service: DDCService, name: String) {
        self.service = service
        self.name = name
    }

    func read(_ control: DDCService.Control, completion: @escaping @MainActor (DDCService.Reading?) -> Void) {
        Self.queue.async {
            let reading = self.service.read(control)
            Task { @MainActor in completion(reading) }
        }
    }

    func write(_ control: DDCService.Control, value: Int) {
        lock.lock()
        pending[control] = value
        let start = !isFlushing
        isFlushing = true
        lock.unlock()
        if start {
            Self.queue.async { self.flush() }
        }
    }

    private func flush() {
        while true {
            lock.lock()
            guard let (control, value) = pending.first else {
                isFlushing = false
                lock.unlock()
                return
            }
            pending[control] = nil
            lock.unlock()

            if !service.write(control, value: value) {
                let name = self.name
                Task { @MainActor in Log.write("DDC: \(name) did not take \(control) = \(value)") }
            }
        }
    }
}

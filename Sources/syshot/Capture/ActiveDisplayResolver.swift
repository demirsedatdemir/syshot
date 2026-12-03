//
//  ActiveDisplayResolver.swift
//  syshot
//
//  Adapted from Better Shot's ActiveDisplayResolver.swift, reduced to the
//  "which display is the pointer on" logic.
//  https://github.com/KartikLabhshetwar/better-shot
//
//  Copyright (c) 2026, Kartik Labhshetwar
//  BSD 3-Clause License. Full text in THIRD_PARTY_LICENSES.md.
//

import AppKit
import CoreGraphics

@MainActor
enum ActiveDisplayResolver {
    /// The screen the pointer is on, falling back to the main screen.
    static func screenUnderMouse() -> NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return (screen.deviceDescription[key] as? NSNumber)?.uint32Value
    }

    static func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { Self.displayID(for: $0) == displayID }
    }

    /// `screencapture -D<n>` indexes displays by their position in
    /// CGGetActiveDisplayList's ordering (1 = main, 2 = secondary, ...)
    /// rather than by CGDirectDisplayID, so a target display has to be
    /// translated through that same list before it can reach the CLI.
    static func screencaptureDisplayIndex(for displayID: CGDirectDisplayID) -> Int? {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return nil }
        guard let position = ids.firstIndex(of: displayID) else { return nil }
        return position + 1
    }
}

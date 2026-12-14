import CoreGraphics
import Foundation
import IOKit

/// DDC/CI, the protocol behind a monitor's own on-screen menu, spoken over the
/// display connection's I²C channel through IOKit's `IOAVService` functions.
///
/// Those functions are undocumented and only work on Apple silicon, so they
/// are looked up at run time. Every command takes tens of milliseconds and
/// blocks: never call this on the main thread, and never from two threads at
/// once for the same monitor.
final class DDCService {
    /// MCCS control codes ("VCP codes").
    enum Control: UInt8, CaseIterable {
        case brightness = 0x10
        case volume = 0x62
    }

    struct Reading {
        let value: Int
        let max: Int
    }

    private typealias CreateWithService = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias TransferI2C = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    private static let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    private static let createWithService = dlsym(iokit, "IOAVServiceCreateWithService").map { unsafeBitCast($0, to: CreateWithService.self) }
    private static let readI2C = dlsym(iokit, "IOAVServiceReadI2C").map { unsafeBitCast($0, to: TransferI2C.self) }
    private static let writeI2C = dlsym(iokit, "IOAVServiceWriteI2C").map { unsafeBitCast($0, to: TransferI2C.self) }

    static var isAvailable: Bool {
        #if arch(arm64)
        return createWithService != nil && readI2C != nil && writeI2C != nil
        #else
        return false
        #endif
    }

    /// I²C address of a monitor's DDC/CI endpoint (0x6E as an 8-bit write address).
    private static let monitorAddress: UInt32 = 0x37
    /// The host's address, sent as the first byte of every message.
    private static let hostAddress: UInt8 = 0x51
    /// MCCS asks for a pause after each message before the monitor takes the
    /// next one or has its reply ready.
    private static let pause: useconds_t = 50_000

    private let service: CFTypeRef

    /// `entry` is a `DCPAVServiceProxy` from the I/O Registry.
    init?(_ entry: io_service_t) {
        guard Self.isAvailable,
              let service = Self.createWithService?(kCFAllocatorDefault, entry)?.takeRetainedValue() else { return nil }
        self.service = service
    }

    /// The current and maximum value of a control, or nil if the monitor does
    /// not answer or does not have it.
    func read(_ control: Control, attempts: Int = 3) -> Reading? {
        for attempt in 0..<attempts {
            if attempt > 0 { usleep(Self.pause) }
            // "Get VCP Feature"
            guard send([0x82, 0x01, control.rawValue]) else { continue }
            usleep(Self.pause)
            var reply = [UInt8](repeating: 0, count: 12)
            let status = reply.withUnsafeMutableBytes {
                Self.readI2C!(service, Self.monitorAddress, UInt32(Self.hostAddress), $0.baseAddress!, UInt32($0.count))
            }
            if status == kIOReturnSuccess, let reading = Self.parse(reply, control: control) {
                return reading
            }
        }
        return nil
    }

    /// Sets a control. Returns false if the message could not be delivered.
    @discardableResult
    func write(_ control: Control, value: Int, attempts: Int = 2) -> Bool {
        let value = UInt16(clamping: value)
        for attempt in 0..<attempts {
            if attempt > 0 { usleep(Self.pause) }
            // "Set VCP Feature"
            if send([0x84, 0x03, control.rawValue, UInt8(value >> 8), UInt8(value & 0xFF)]) {
                usleep(Self.pause)
                return true
            }
        }
        return false
    }

    /// Writes one message: the payload followed by its checksum.
    private func send(_ payload: [UInt8]) -> Bool {
        // The checksum covers the destination (0x6E) and source address too.
        var message = payload
        message.append(payload.reduce(0x6E ^ Self.hostAddress, ^))
        return message.withUnsafeMutableBytes {
            Self.writeI2C!(service, Self.monitorAddress, UInt32(Self.hostAddress), $0.baseAddress!, UInt32($0.count))
        } == kIOReturnSuccess
    }

    /// A "Get VCP Feature" reply: source 0x6E, length 0x88, opcode 0x02,
    /// result, control, type, max (2 bytes), current (2 bytes), checksum.
    private static func parse(_ reply: [UInt8], control: Control) -> Reading? {
        guard reply.count >= 11,
              reply[0] == 0x6E, reply[1] == 0x88, reply[2] == 0x02,
              reply[3] == 0,  // 0 = no error, 1 = unsupported control
              reply[4] == control.rawValue,
              reply[0..<10].reduce(0x50, ^) == reply[10] else { return nil }
        let max = Int(reply[6]) << 8 | Int(reply[7])
        let value = Int(reply[8]) << 8 | Int(reply[9])
        guard max > 0 else { return nil }
        return Reading(value: min(value, max), max: max)
    }
}

/// Finds the DDC channel that belongs to each display.
enum DDCDiscovery {
    private struct Framebuffer {
        let path: String
        let vendor: Int?
        let product: Int?
        let serial: Int?
    }

    private typealias CreateInfoDictionary = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    private static let coreDisplay = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW)
    private static let createInfoDictionary = dlsym(coreDisplay, "CoreDisplay_DisplayCreateInfoDictionary")
        .map { unsafeBitCast($0, to: CreateInfoDictionary.self) }

    /// The DDC service of each of `displays` that has one. Blocks briefly
    /// while it walks the I/O Registry.
    static func services(for displays: [CGDirectDisplayID]) -> [CGDirectDisplayID: DDCService] {
        guard DDCService.isAvailable else { return [:] }

        // Each display has a framebuffer entry, and its DDC channel is the
        // first external DCPAVServiceProxy after it in registry order.
        var candidates: [(framebuffer: Framebuffer, service: DDCService)] = []
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        defer { IOObjectRelease(root) }
        var iterator = io_iterator_t()
        guard IORegistryEntryCreateIterator(root, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS else {
            return [:]
        }
        defer { IOObjectRelease(iterator) }

        var framebuffer: Framebuffer?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            if IOObjectConformsTo(entry, "IOMobileFramebufferShim") != 0 || IOObjectConformsTo(entry, "AppleCLCD2") != 0 {
                framebuffer = makeFramebuffer(entry)
            } else if IOObjectConformsTo(entry, "DCPAVServiceProxy") != 0,
                      let current = framebuffer,
                      property(entry, "Location") as? String == "External",
                      let service = DDCService(entry) {
                candidates.append((current, service))
                framebuffer = nil
            }
        }

        var result: [CGDirectDisplayID: DDCService] = [:]
        var unmatched = candidates
        // The display's framebuffer path, as CoreDisplay reports it, is exact.
        for display in displays {
            guard let info = createInfoDictionary?(display)?.takeRetainedValue() as NSDictionary?,
                  let location = info["IODisplayLocation"] as? String,
                  let index = unmatched.firstIndex(where: { $0.framebuffer.path == location }) else { continue }
            result[display] = unmatched.remove(at: index).service
        }
        // Otherwise match on the EDID's vendor, product and serial, if that
        // leaves no doubt.
        for display in displays where result[display] == nil {
            let matches = unmatched.indices.filter {
                let framebuffer = unmatched[$0].framebuffer
                return framebuffer.vendor == Int(CGDisplayVendorNumber(display))
                    && framebuffer.product == Int(CGDisplayModelNumber(display))
                    && framebuffer.serial == Int(CGDisplaySerialNumber(display))
            }
            if matches.count == 1 {
                result[display] = unmatched.remove(at: matches[0]).service
            }
        }
        return result
    }

    private static func makeFramebuffer(_ entry: io_registry_entry_t) -> Framebuffer {
        var path = [CChar](repeating: 0, count: 512)  // io_string_t
        IORegistryEntryGetPath(entry, kIOServicePlane, &path)
        let attributes = (property(entry, "DisplayAttributes") as? NSDictionary)?["ProductAttributes"] as? NSDictionary
        return Framebuffer(
            path: String(cString: path),
            vendor: (attributes?["LegacyManufacturerID"] as? NSNumber)?.intValue,
            product: (attributes?["ProductID"] as? NSNumber)?.intValue,
            serial: (attributes?["SerialNumber"] as? NSNumber)?.intValue)
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}

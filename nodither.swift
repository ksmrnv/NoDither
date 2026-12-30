// NoDither • macOS / Apple silicon
import AppKit
import CoreGraphics
import Foundation
import IOKit

func log(_ message: String) {
    FileHandle.standardError.write(Data("\(Date()) \(message)\n".utf8))
}

func flag(_ entry: io_service_t, _ name: String) -> Bool? {
    guard let value = IORegistryEntryCreateCFProperty(
        entry, name as CFString, kCFAllocatorDefault, 0
    )?.takeRetainedValue(), CFGetTypeID(value) == CFBooleanGetTypeID() else {
        return nil
    }
    return value as? Bool
}

enum Mode { case status, once, agent }

// Keep the write behind a closure so read-only and unsupported cases are testable.
enum Outcome: Equatable { case skip, unknown, on, off, changed, failed }

func check(external: Bool?, enabled: Bool?, mode: Mode, disable: () -> Bool) -> Outcome {
    guard external == true else { return .skip }
    guard let enabled = enabled else { return .unknown }
    guard enabled else { return .off }
    guard mode != .status else { return .on }
    return disable() ? .changed : .failed
}

// Exit codes for --once and --status: 0 off, 1 still on or failed, 2 unavailable.
@discardableResult
func scan(_ mode: Mode, reason: String) -> Int32 {
    var iterator: io_iterator_t = 0
    let result = IOServiceGetMatchingServices(
        kIOMainPortDefault, IOServiceMatching("IOMobileFramebufferShim"), &iterator
    )
    guard result == KERN_SUCCESS else {
        log("Cannot enumerate framebuffers (\(result), \(reason))")
        return 2
    }
    defer { IOObjectRelease(iterator) }

    var count = 0
    var unavailable = false
    var stillOn = false
    while case let service = IOIteratorNext(iterator), service != 0 {
        defer { IOObjectRelease(service) }
        let outcome = check(external: flag(service, "external"),
                            enabled: flag(service, "enableDither"), mode: mode) {
            let code = IORegistryEntrySetCFProperty(service, "enableDither" as CFString, kCFBooleanFalse)
            guard code == KERN_SUCCESS else {
                log("Cannot set enableDither (\(code), \(reason))")
                return false
            }
            return flag(service, "enableDither") == false
        }
        if outcome == .skip { continue }
        count += 1
        let label = "External framebuffer \(count)"
        switch outcome {
        case .skip: continue
        case .unknown:
            unavailable = true
            if mode != .agent || reason == "start" { log("\(label): enableDither unavailable, skipped") }
        case .on:
            stillOn = true
            print("\(label): dithering on")
        case .off:
            if mode != .agent { print("\(label): dithering off") }
        case .changed:
            log("\(label): dithering disabled (\(reason))")
        case .failed:
            stillOn = true
            log("\(label): could not verify dithering off (\(reason))")
        }
    }
    if count == 0 && (mode != .agent || reason == "start") {
        log("No supported external framebuffer found")
    }
    if stillOn { return 1 }
    return count == 0 || unavailable ? 2 : 0
}

func runAgent() {
    let result = CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
        if !flags.contains(.beginConfigurationFlag) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                scan(.agent, reason: "display reconfiguration")
            }
        }
    }, nil)
    if result != .success { log("Display callbacks unavailable. Periodic check remains active.") }

    let center = NSWorkspace.shared.notificationCenter
    for event in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
        _ = center.addObserver(forName: event, object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                scan(.agent, reason: "wake")
            }
        }
    }
    _ = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
        scan(.agent, reason: "periodic")
    }
    scan(.agent, reason: "start")
    RunLoop.main.run()
}

#if !TESTING
switch Array(CommandLine.arguments.dropFirst()) {
case []: runAgent()
case ["--status"]: exit(scan(.status, reason: "status"))
case ["--once"]: exit(scan(.once, reason: "once"))
case ["--help"], ["-h"]:
    print("""
    Usage: nodither [--status | --once | --help]
      --status   Read external framebuffer flags without changing them.
      --once     Disable dithering once on supported external framebuffers.
      No option  Keep dithering off until the process is stopped.
    """)
default:
    log("Invalid arguments. Run nodither --help for usage.")
    exit(64)
}
#endif

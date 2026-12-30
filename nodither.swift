// nodither: keeps Apple temporal dithering off on external displays.
// Re-applies at start, on display reconfiguration (replug/mode change), on wake, and every 60s as a fallback.
import Foundation
import IOKit
import CoreGraphics
import AppKit

func log(_ s: String) { FileHandle.standardError.write("\(Date()) \(s)\n".data(using: .utf8)!) }

func apply(_ why: String) {
    var it: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOMobileFramebufferShim"), &it) == KERN_SUCCESS else { return }
    defer { IOObjectRelease(it) }
    var changed = 0
    while case let s = IOIteratorNext(it), s != 0 {
        defer { IOObjectRelease(s) }
        guard let ext = IORegistryEntryCreateCFProperty(s, "external" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool, ext else { continue }
        let cur = IORegistryEntryCreateCFProperty(s, "enableDither" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
        if cur != false {
            let k = IORegistryEntrySetCFProperty(s, "enableDither" as CFString, kCFBooleanFalse)
            changed += 1
            if k != KERN_SUCCESS { log("set failed 0x\(String(k, radix: 16)) (\(why))") }
        }
    }
    if changed > 0 { log("dithering disabled on \(changed) framebuffer(s) (\(why))") }
}

// Display replug / reconfiguration
CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
    if !flags.contains(.beginConfigurationFlag) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { apply("display reconfig") }
    }
}, nil)

// Wake from sleep and screens waking
let nc = NSWorkspace.shared.notificationCenter
for n in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
    nc.addObserver(forName: n, object: nil, queue: .main) { _ in
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { apply("wake") }
    }
}

// Fallback
Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in apply("periodic") }

apply("start")
RunLoop.main.run()

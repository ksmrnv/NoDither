// Exercise the decision to write without contacting IOKit or changing a display.
let flags: [Bool?] = [nil, false, true]
var scenarios = 0

for mode: Mode in [.status, .once, .agent] {
    for external in flags {
        for enabled in flags {
            for success in [true, false] {
                var writes = 0
                let result = check(external: external, enabled: enabled, mode: mode) {
                    writes += 1
                    return success
                }
                let shouldWrite = mode != .status && external == true && enabled == true
                precondition(writes == (shouldWrite ? 1 : 0))
                switch (external, enabled) {
                case (true, nil): precondition(result == .unknown)
                case (true, false): precondition(result == .off)
                case (true, true) where mode == .status: precondition(result == .on)
                case (true, true): precondition(result == (success ? .changed : .failed))
                default: precondition(result == .skip)
                }
                scenarios += 1
            }
        }
    }
}
print("Passed \(scenarios) framebuffer scenarios.")

// Test helper: `probe key <code>` presses a key system-wide; `probe menu` prints how many
// IS Mod Menu windows are on screen.
import CoreGraphics
import Foundation

let a = CommandLine.arguments
if a.count > 2, a[1] == "key", let code = CGKeyCode(a[2]) {
    print("probe can post events: \(CGPreflightPostEventAccess())")
    let src = CGEventSource(stateID: .hidSystemState)
    CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
    usleep(40_000)
    CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
} else if a.count > 1, a[1] == "menu" {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    print(list.filter { ($0[kCGWindowOwnerName as String] as? String) == "IS Mod Menu" && (($0[kCGWindowAlpha as String] as? Double) ?? 1) > 0.5 }.count)
}

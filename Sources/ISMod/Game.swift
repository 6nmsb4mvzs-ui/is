import AppKit

/// Reference space: the game's 1280x720 client area. `A()` converts the Windows
/// script's window coordinates (1px border, 31px title bar) into it, so original numbers stay readable.
@inline(__always) func A(_ x: Int, _ y: Int) -> CGPoint { CGPoint(x: x - 1, y: y - 31) }
@inline(__always) func msleep(_ ms: Int) { if ms > 0 { usleep(useconds_t(ms) * 1000) } }

enum Key: CGKeyCode { case up = 126, down = 125, left = 123, right = 124, space = 49, r = 15, a = 0, d = 2, esc = 53 }

/// Finds the Idle Slayer window and maps reference coordinates to screen points.
final class Game {
    private(set) var pid: pid_t = 0
    private(set) var windowID: CGWindowID = 0
    private(set) var frame: CGRect = .zero    // window, global top-left points
    private(set) var content: CGRect = .zero  // 16:9 game area, global points
    var k: CGFloat { content.width / 1280 }
    var found: Bool { windowID != 0 }

    @discardableResult func locate() -> Bool {
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else { return false }
        var best: (CGWindowID, pid_t, CGRect)?
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let owner = w[kCGWindowOwnerName as String] as? String,
                  owner.localizedCaseInsensitiveContains("idle slayer"),
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: bd as CFDictionary), r.width > 320,
                  let id = w[kCGWindowNumber as String] as? Int,
                  let p = w[kCGWindowOwnerPID as String] as? Int else { continue }
            if best == nil || r.width * r.height > best!.2.width * best!.2.height { best = (CGWindowID(id), pid_t(p), r) }
        }
        guard let b = best else { windowID = 0; return false }
        windowID = b.0; pid = b.1; frame = b.2
        let ch = frame.width * 9 / 16
        if ch <= frame.height {
            let extra = frame.height - ch
            content = CGRect(x: frame.minX, y: frame.minY + (extra <= 40 ? extra : extra / 2), width: frame.width, height: ch)
        } else {
            let cw = frame.height * 16 / 9
            content = CGRect(x: frame.minX + (frame.width - cw) / 2, y: frame.minY, width: cw, height: frame.height)
        }
        return true
    }

    func screen(_ p: CGPoint) -> CGPoint {
        CGPoint(x: content.minX + (p.x + 0.5) * k, y: content.minY + (p.y + 0.5) * k)
    }

    func activate() { NSRunningApplication(processIdentifier: pid)?.activate(options: []) }
}

/// Synthetic keyboard / mouse. Keys go to the game even when it is in the background.
final class Input {
    private let game: Game
    private let src = CGEventSource(stateID: .hidSystemState)
    var isFront: () -> Bool = { true }
    init(_ g: Game) { game = g }

    func key(_ k: Key, _ down: Bool) {
        guard let e = CGEvent(keyboardEventSource: src, virtualKey: k.rawValue, keyDown: down) else { return }
        if isFront() { e.post(tap: .cghidEventTap) } else if game.pid != 0 { e.postToPid(game.pid) }
    }
    func tap(_ k: Key, hold: Int = 22) { key(k, true); msleep(hold); key(k, false) }

    private func mouse(_ t: CGEventType, _ p: CGPoint) {
        CGEvent(mouseEventSource: src, mouseType: t, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
    }
    func move(_ ref: CGPoint) { mouse(.mouseMoved, game.screen(ref)) }
    func click(_ ref: CGPoint, times: Int = 1) {
        let p = game.screen(ref)
        mouse(.mouseMoved, p); msleep(12)
        for _ in 0..<max(1, times) { mouse(.leftMouseDown, p); msleep(18); mouse(.leftMouseUp, p); msleep(28) }
    }
    func press(_ ref: CGPoint, ms: Int) {
        let p = game.screen(ref); mouse(.mouseMoved, p); mouse(.leftMouseDown, p); msleep(ms); mouse(.leftMouseUp, p)
    }
    func scroll(_ lines: Int32, at ref: CGPoint) {
        mouse(.mouseMoved, game.screen(ref)); msleep(8)
        CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
    }
    func drag(_ a: CGPoint, _ b: CGPoint) {
        let pa = game.screen(a), pb = game.screen(b)
        mouse(.mouseMoved, pa); msleep(30); mouse(.leftMouseDown, pa)
        for i in 1...12 {
            let t = CGFloat(i) / 12
            mouse(.leftMouseDragged, CGPoint(x: pa.x + (pb.x - pa.x) * t, y: pa.y + (pb.y - pa.y) * t)); msleep(16)
        }
        mouse(.leftMouseUp, pb)
    }
}

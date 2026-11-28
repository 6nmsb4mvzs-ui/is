// Stand-in "Idle Slayer" window for end-to-end tests on a real Mac.
// Draws game elements at the reference coordinates the engine looks for and logs
// every key / click it receives (in 1280x720 game coordinates) to the file in argv[1].
import AppKit

let out = FileHandle(forWritingAtPath: {
    let p = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/fakegame.log"
    FileManager.default.createFile(atPath: p, contents: nil); return p
}())!
func emit(_ s: String) { out.write((s + "\n").data(using: .utf8)!) }

final class Scene: NSView {
    var box = true, popup = true, chips = 5
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }

    func fill(_ r: NSRect, _ c: UInt32) {
        NSColor(srgbRed: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1).setFill()
        r.fill()
    }
    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, bold: Bool = false, color: NSColor = .white) {
        (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size), .foregroundColor: color])
    }

    override func draw(_ dirty: NSRect) {
        fill(bounds, 0x223344)                                            // sky
        fill(NSRect(x: 0, y: 465, width: 1280, height: 255), 0x3A2A1A)    // ground
        if box { fill(NSRect(x: 639, y: 0, width: 22, height: 14), 0xCA9700) }   // silver box at A(650,36)
        NSColor(srgbRed: 1, green: 0.843, blue: 0, alpha: 1).setFill()    // airborne coins ahead of the player
        for i in 0..<7 { NSBezierPath(ovalIn: NSRect(x: 260 + i * 30, y: 194, width: 12, height: 12)).fill() }
        fill(NSRect(x: 806, y: 110, width: 470, height: 540), 0x1E1E2A)   // shop panel with quests
        text("Quests", 830, 135, 22, bold: true)
        text("Kill 120 Worms", 830, 195, 20); text("37/120", 830, 225, 16, color: .lightGray)
        text("Collect 5M Coins", 830, 285, 20); text("1.2M/5M", 830, 315, 16, color: .lightGray)
        text("Complete 3 Bonus Stages", 830, 375, 20); text("1/3", 830, 405, 16, color: .lightGray)
        text("HORDE!", 560, 66, 40, bold: true)                           // event banner
        fill(NSRect(x: 40, y: 500, width: 320, height: 190), 0x2B2B2B)    // Slayer Lounge machine
        text("Slayer Machine", 60, 512, 22, bold: true); text("Chips: \(chips)", 60, 548, 18)
        if chips > 0 { fill(NSRect(x: 60, y: 610, width: 130, height: 50), 0x00A800); text("Spin", 96, 620, 24, bold: true) }
        else { text("No chips left", 60, 620, 18, color: .lightGray) }
        if popup {                                                        // AFK-money style popup
            fill(NSRect(x: 440, y: 250, width: 360, height: 220), 0x2B2B2B)
            text("Offline earnings", 520, 275, 22, bold: true)
            fill(NSRect(x: 500, y: 390, width: 240, height: 56), 0x00A800)
            text("Collect x2", 556, 402, 26, bold: true)
        }
    }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        emit("CLICK \(Int(p.x)) \(Int(p.y))")
        if box, NSRect(x: 620, y: 0, width: 60, height: 40).contains(p) { box = false; emit("SILVERBOX"); needsDisplay = true }
        if popup, NSRect(x: 500, y: 390, width: 240, height: 56).contains(p) { popup = false; emit("ADCLICK"); needsDisplay = true }
        if chips > 0, NSRect(x: 60, y: 610, width: 130, height: 50).contains(p) { chips -= 1; emit("SPIN"); emit("CHIPS \(chips)"); needsDisplay = true }
    }
    override func keyDown(with e: NSEvent) { emit("KEY \(e.keyCode)") }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let scr = NSScreen.main!.visibleFrame
var w = min(1280, scr.width - 20), h = w * 9 / 16
if h + 28 > scr.height - 10 { h = scr.height - 40; w = h * 16 / 9 }
let win = NSWindow(contentRect: NSRect(x: scr.minX + 4, y: scr.maxY - h - 32, width: w, height: h), styleMask: [.titled, .closable], backing: .buffered, defer: false)
win.title = "Idle Slayer"
let scene = Scene(frame: NSRect(x: 0, y: 0, width: w, height: h))
scene.bounds = NSRect(x: 0, y: 0, width: 1280, height: 720)   // draw & report in reference coordinates
win.contentView = scene
win.makeKeyAndOrderFront(nil)
win.makeFirstResponder(scene)
app.activate(ignoringOtherApps: true)
Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
    if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true); win.makeKeyAndOrderFront(nil) }   // stay in front like a played game
}
emit("READY \(Int(w))x\(Int(h)) scale \(NSScreen.main!.backingScaleFactor)")
app.run()

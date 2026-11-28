import AppKit

/// One-click snapshot of what the engine sees on the current game screen: the frame, every pixel
/// trigger (expected vs actual colour) and all on-screen text. Used to calibrate against the real game.
enum Diagnostics {
    private static let probes: [(String, Int, Int, UInt32)] = [
        ("silverBox", 650, 36, 0xCA9700), ("megahorde", 385, 280, 0x140C1C), ("questClaimable", 1130, 610, 0xCBCB4C),
        ("minionReady", 99, 113, 0xFFFF7A), ("chestHunt1", 187, 296, 0xFFBB31), ("chestHunt2", 187, 303, 0xF68F37),
        ("closePopup", 680, 593, 0xAF0000), ("bonusStage1", 660, 254, 0xFFE737), ("bonusStage2", 638, 236, 0xFFBB31),
        ("boss1", 639, 224, 0xFF878A), ("boss2", 634, 224, 0xF263BD), ("boss3", 644, 224, 0xFFF38F), ("knight", 30, 690, 0x0B0303),
        ("heights", 671, 213, 0xC2F4F9), ("portalButtonA", 1180, 166, 0x830399), ("portalButtonB", 1180, 166, 0x290130),
        ("shopOpenCorner", 807, 147, 0xFFFFFF), ("shopScrollTop", 1254, 167, 0xD6D6D6), ("questScrollTop", 1254, 267, 0xD6D6D6),
        ("upgradeBuyRow1", 1180, 180, 0x11A622), ("equipmentBuy", 1160, 200, 0x11AA23), ("ascendReady1", 260, 480, 0x58188D),
        ("ascendReady2", 260, 600, 0x58188D), ("bonusRetry", 615, 590, 0x00A400), ("bonusFail", 716, 600, 0xAF0000),
        ("bonusStartWhite", 775, 448, 0xFFFFFF), ("chestEnd", 550, 694, 0xAF0000), ("perfectChest", 457, 439, 0xF68F37),
    ]

    /// Blocking (call off the main thread). Returns the folder written.
    static func run(into base: URL) -> URL {
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let dir = base.appendingPathComponent(fmt.string(from: Date()))
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var r = "IS Mod Menu \(Updater.shared.current) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
        let g = Game()
        for _ in 0..<20 where !g.locate() { msleep(200) }   // the game may have just opened
        guard g.found else {
            try? (r + "Idle Slayer window not found (is it open, windowed and on this desktop?)\n").write(to: dir.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
            return dir
        }
        let cap = Engine.shared.cap
        cap.ensure(g)
        var frame: Frame?
        for _ in 0..<80 { if cap.running, let f = cap.frame(g) { frame = f; break }; msleep(100) }
        r = header(g)
        guard let f = frame else {
            try? (r + "Capture failed: \(cap.error ?? "no frame") — check Screen Recording permission\n").write(to: dir.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
            return dir
        }
        _ = save(f, header: r, to: dir, png: "frame.png", txt: "report.txt")
        return dir
    }

    static func header(_ g: Game) -> String {
        "IS Mod Menu \(Updater.shared.current) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n" + String(format: "Window %.0f,%.0f %.0f×%.0f pt · game area %.0f,%.0f %.0f×%.0f · scale %.3f\n",
            g.frame.minX, g.frame.minY, g.frame.width, g.frame.height, g.content.minX, g.content.minY, g.content.width, g.content.height, g.k)
    }

    /// Writes the frame as PNG plus a report (pixel triggers + OCR). Returns a one-line summary.
    static func save(_ f: Frame, header: String, to dir: URL, png: String, txt: String) -> String {
        if let (img, _) = f.image(CGRect(x: 0, y: 0, width: 1280, height: 720)),
           let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent(png) as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
        }
        var r = header, hits: [String] = []
        r += "\nPixel triggers (script coords → expected / actual):\n"
        for (name, x, y, c) in probes {
            let a = f.rgb(A(x, y).x, A(x, y).y), ok = f.is(A(x, y), c)
            if ok { hits.append(name) }
            r += "  \(ok ? "✓" : "·") \(name.padding(toLength: 16, withPad: " ", startingAt: 0))" + String(format: " (%4d,%3d)  %06X / %06X\n", x, y, c, a)
        }
        r += "  soulBonus region: \(f.find(A(625, 143), A(629, 214), 0xA86D0A) != nil ? "found" : "not found")\n"
        r += "\nText on screen (OCR, game coords):\n"
        let boxes = f.text().sorted(by: { ($0.r.minY, $0.r.minX) < ($1.r.minY, $1.r.minX) })
        for b in boxes { r += String(format: "  %4.0f,%3.0f  %3.0f×%2.0f  %@\n", b.r.minX, b.r.minY, b.r.width, b.r.height, b.s as NSString) }
        try? r.write(to: dir.appendingPathComponent(txt), atomically: true, encoding: .utf8)
        return "\(boxes.count) text items · triggers: \(hits.isEmpty ? "none" : hits.joined(separator: ", "))"
    }
}

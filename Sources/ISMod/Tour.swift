import AppKit

/// Calibration tour: visits every game screen the cheats use and saves a snapshot of each
/// (picture + pixel-trigger report + on-screen text). It only opens and closes screens.
extension Engine {
    func calibrationTour(into base: URL) -> URL {
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let dir = base.appendingPathComponent(fmt.string(from: Date()))
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var lines: [String] = [], n = 0
        defer {
            try? (["Calibration tour"] + lines).joined(separator: "\n").write(to: dir.appendingPathComponent("tour.txt"), atomically: true, encoding: .utf8)
            log.add("Calibration tour: \(n) screens saved to \(dir.path)")
        }
        for _ in 0..<20 where !game.locate() { msleep(200) }
        guard game.found else { lines.append("Idle Slayer window not found"); return dir }
        cap.ensure(game)
        for _ in 0..<60 where !cap.running { msleep(100) }
        lines.append(Diagnostics.header(game))
        touring = true; defer { touring = false }

        func snap(_ name: String) {
            n += 1
            let file = String(format: "%02d-", n) + name
            guard let f = cap.frame(game, after: Date(), timeout: 600) else { lines.append("\(file): no frame"); return }
            lines.append("\(file): " + Diagnostics.save(f, header: Diagnostics.header(game) + "Screen: \(name)\n", to: dir, png: file + ".png", txt: file + ".txt"))
        }
        let avoid = ["buy", "craft", "ascend", "claim", "send", "upgrade", "unlock", "spin", "sell", "use", "reset", "watch", "$", "€", "£"]
        do {
            try mouseReady()
            snap("main")
            try openShop(.gear); snap("shop-equipment")
            try click(A(927, 683)); try wait(300); snap("shop-upgrades")
            try click(A(1000, 690)); try wait(300); snap("shop-quests")
            try scroll(-3, at: A(1267, 270)); try wait(400); snap("shop-quests-scrolled")
            try closeShop(); snap("after-shop")
            try click(A(95, 90)); try wait(450); snap("ascension")
            for (p, name) in [(A(93, 680), "ascension-tab"), (A(193, 680), "ascension-tree"), (A(691, 680), "ascension-tab-4"), (A(332, 680), "minions")] {
                try click(p); try wait(350); snap(name)
            }
            try click(A(570, 694)); try wait(350); snap("after-ascension")
            try click(A(160, 100)); try wait(350); snap("menu")
            let tabs = try read(R(30, 650, 720, 715)).filter { t in t.s.count <= 16 && !avoid.contains(where: t.has) }
            for t in tabs.prefix(6) { try click(t.mid); try wait(350); snap("menu-tab-" + t.s.filter { $0.isLetter || $0.isNumber }) }
            try click(A(260, 690)); try wait(350); snap("menu-temporary-items")
            try click(A(440, 690)); try wait(350); snap("after-menu")
            let f = try fresh()
            if f.is(A(1180, 166), 0x830399) || f.is(A(1180, 166), 0x290130) {
                try click(A(1180, 150)); try wait(600); snap("portal-list")
                try click(A(600, 600)); try wait(500); snap("after-portal")
            } else { lines.append("Portal button not visible — skipped") }
        } catch { lines.append("Stopped early (paused, or the game left the front)") }
        return dir
    }
}

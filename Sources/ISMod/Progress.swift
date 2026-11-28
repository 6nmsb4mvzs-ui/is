import Foundation

extension Engine {
    // MARK: Rage

    func rageHorde() throws {
        guard Date() >= (UserDefaults.standard.object(forKey: "nextRage") as? Date ?? .distantPast) else { return }
        let soul = try fresh().find(A(625, 143), A(629, 214), 0xA86D0A) != nil
        if opt.rageSoulOnly && !soul { return }
        input.tap(.r)
        UserDefaults.standard.set(Date().addingTimeInterval(8), forKey: "nextRage")
        log.add(soul ? "Megahorde rage + Soul Bonus" : "Megahorde rage")
    }

    // MARK: Ascension

    private func openAscension() throws { try click(A(95, 90)); try wait(400); try click(A(93, 680)); try wait(400) }
    private func closeAscension() throws { try click(A(570, 694)); try wait(200) }

    /// Ascends once the expected Slayer Point gain reaches the threshold (default 25%).
    func ascend() throws {
        try openAscension()
        let f = try fresh()
        let ready = f.is(A(260, 480), 0x58188D) || f.is(A(260, 600), 0x58188D)
        let boxes = f.text(R(40, 70, 650, 700))
        let pct = gainPercent(boxes)
        let last = UserDefaults.standard.object(forKey: "lastAscend") as? Date ?? .distantPast
        let go = ready && (pct.map { $0 >= Double(opt.ascendPct) } ?? (Date().timeIntervalSince(last) > 1800))
        log.note(.ascend, pct.map { String(format: "SP gain %.0f%% / %d%%", $0, opt.ascendPct) } ?? (ready ? "Gain unreadable — timed mode" : "Not available yet"))
        guard go else { try closeAscension(); return }
        try click(A(260, 600)); try wait(400)
        try click(A(550, 580)); try wait(600)
        try tapText(["yes", "confirm", "ascend"], in: R(300, 200, 980, 660))
        UserDefaults.standard.set(Date(), forKey: "lastAscend")
        log.add("Ascended" + (pct.map { String(format: " at +%.0f%% SP", $0) } ?? ""))
        try wait(3000)
        due[.gear] = .distantPast; due[.upgrades] = .distantPast; due[.minions] = .distantPast
    }

    private func gainPercent(_ b: [TextBox]) -> Double? {
        if let p = b.lazy.compactMap({ groups($0.s, #"\+?\s*([\d.]+)\s*%"#).flatMap { Double($0[1]) } }).first { return p }
        let gain = b.first { ["gain", "earn", "receive", "will get", "+"].contains(where: $0.has) }.flatMap { parseNum($0.s) }
        let cur = b.first { $0.has("slayer point") && !["gain", "earn", "receive", "will"].contains(where: $0.has) }.flatMap { parseNum($0.s) }
        if let g = gain, let c = cur, c > 0 { return g / c * 100 }
        return nil
    }

    // MARK: Minions

    func minions() throws {
        try click(A(95, 90)); try wait(400)
        for p in [A(93, 680), A(193, 680), A(691, 680), A(332, 680)] { try click(p); try wait(220) }
        let panel = R(40, 140, 650, 670)
        if try fresh().find(A(370, 410), A(910, 470), 0x11AA23, 9) != nil {
            try click(A(320, 280), 5); try wait(200); try click(A(320, 280), 5); try wait(200); try click(A(320, 180), 5)
            log.add("Minions: daily bonus + claim/send")
        } else {
            let claimed = try tapText(["claim all"], in: panel); try wait(300)
            let sent = try tapText(["send all"], in: panel); try wait(300)
            if !claimed && !sent { try click(A(318, 182), 5); try wait(200); try click(A(318, 182), 5) }
            if claimed || sent { log.add("Minions: \(claimed ? "claimed " : "")\(sent ? "sent all" : "")") }
        }
        try wait(300)
        try sendBest(panel)
        try closeAscension()
    }

    /// Starts idle minions in order of effectiveness; unaffordable ones are skipped automatically.
    private func sendBest(_ panel: CGRect) throws {
        let boxes = try read(panel)
        let buttons = boxes.filter { ($0.s == "send" || $0.s == "start" || $0.s.hasPrefix("send ")) && !$0.has("all") }
        guard !buttons.isEmpty else { log.note(.minions, "All minions busy"); return }
        func value(_ b: TextBox) -> Double {
            let row = boxes.filter { abs($0.r.midY - b.r.midY) < 30 && $0.r.minX < b.r.minX }
            let hours = row.lazy.compactMap { groups($0.s, #"(\d+(\.\d+)?)\s*h"#).flatMap { Double($0[1]) } }.first ?? 1
            let reward = row.compactMap { parseNum($0.s) }.max() ?? 0
            return reward / max(hours, 0.25) + Double(b.r.minY) * 1e-9
        }
        var started = 0
        for b in buttons.sorted(by: { value($0) > value($1) }) {
            try click(b.mid); try wait(400)
            let still = try read(b.r.insetBy(dx: -10, dy: -6)).contains(where: { $0.has("send") || $0.has("start") })
            if !still { started += 1 }
        }
        log.note(.minions, started > 0 ? "Started \(started) minion(s)" : "Not enough SP for idle minions")
        if started > 0 { log.add("Minions: started \(started)") }
    }

    // MARK: Equipment (best output per cost)

    func gear() throws {
        try openShop(.gear)
        guard try fresh().find(A(807, 140), A(807, 155), 0xFFFFFF) != nil else { try closeShop(); return }
        if !(try fresh().is(A(1257, 340), 0x11AA23)) { try click(A(1253, 592), 3); try wait(250) }  // jump to list bottom
        var bought = 0
        for _ in 0..<60 {
            for _ in 0..<40 {
                guard let p = bestGear(try fresh()) else { break }
                try click(p); bought += 1; try wait(140)
            }
            if !(try fresh().is(A(1260, 168), 0xD6D6D6)) { break }   // reached top of list
            try scroll(1, at: A(1260, 170)); try wait(110)
        }
        if bought > 0 { log.add("Equipment: \(bought) purchase(s)") }
        log.note(.gear, "Last run: \(bought) bought")
        try closeShop()
    }

    private func bestGear(_ f: Frame) -> CGPoint? {
        var rows: [CGFloat] = [], y = A(0, 170).y
        let end = A(0, 590).y, x = A(1160, 0).x
        while y <= end {                                        // green runs in the buy-button column
            if f.is(CGPoint(x: x, y: y), 0x11AA23, 10) { var e = y; while e < end && f.is(CGPoint(x: x, y: e + 2), 0x11AA23, 10) { e += 2 }; rows.append((y + e) / 2); y = e + 10 } else { y += 2 }
        }
        guard !rows.isEmpty else { return nil }
        if rows.count == 1 { return CGPoint(x: x, y: rows[0]) }
        let boxes = f.text(R(808, 160, 1275, 610))
        func info(_ ry: CGFloat) -> (cost: Double?, out: Double?) {
            let row = boxes.filter { abs($0.r.midY - ry) < 34 }
            let cost = row.filter { $0.r.midX > 1075 }.compactMap { parseNum($0.s) }.max()
            let out = row.filter { $0.r.midX <= 1075 && ($0.has("/s") || $0.has("cps") || $0.has("+")) }.compactMap { parseNum($0.s) }.max()
            return (cost, out)
        }
        let data = rows.map { ($0, info($0)) }
        let useOut = data.allSatisfy { $0.1.out != nil && $0.1.cost != nil }
        func score(_ r: (CGFloat, (cost: Double?, out: Double?))) -> Double {
            guard let c = r.1.cost, c > 0 else { return Double(r.0) * 1e-12 }
            return useOut ? (r.1.out ?? 0) / c : 1 / c
        }
        let best = data.max(by: { score($0) < score($1) })!
        return CGPoint(x: x, y: best.0)
    }

    // MARK: Upgrades tab (buy all, cheapest first)

    func upgrades() throws {
        try openShop(.upgrades)
        if try tapText(["buy all"], in: R(808, 140, 1275, 700), avoid: ["$", "€", "£"]) { log.add("Upgrades: Buy All Available"); try wait(400) }
        try scrollTop(A(1254, 172), probe: A(1254, 167))
        var y = 170, n = 0
        while n < 150 {
            let f = try fresh()
            if opt.skipMagnet {
                if f.find(A(882, y), A(909, y + 72), 0xF4B41B) != nil { y += 96 }
                if f.find(A(882, y), A(909, y + 72), 0xE478FF) != nil { y += 96 }
            }
            guard y < 640, f.is(A(1180, y + 10), 0x11A622) || f.is(A(1180, y + 10), 0x0C7418) else { break }
            try click(A(1180, y)); n += 1; try wait(90)
        }
        if n > 0 { log.add("Upgrades: \(n) bought") }
        log.note(.upgrades, "Last run: \(n) bought")
        try closeShop()
    }

    // MARK: Permanent crafting

    func craft() throws {
        try click(A(160, 100)); try wait(300)
        if let t = try read(R(30, 650, 720, 715)).first(where: { $0.has("perm") }) { try click(t.mid) } else { try click(A(350, 690)) }
        try wait(300)
        let f = try fresh()
        var cells: [CGPoint] = []
        for y in stride(from: 350, through: 610, by: 58) {
            for x in stride(from: 70, through: 600, by: 58) {
                let c = A(x, y), base = f.rgb(c.x, c.y)
                let varied = f.count(CGRect(x: c.x - 18, y: c.y - 18, width: 36, height: 36), step: 7) { !Frame.near($0, base, 40) }
                if varied >= 6 { cells.append(c) }
            }
        }
        var made = 0
        for c in cells.prefix(45) {
            try click(c); try wait(170)
            let g = try fresh()
            let green = g.count(R(370, 142, 470, 172), step: 3) { v in let r = Int(v >> 16 & 255), gg = Int(v >> 8 & 255), b = Int(v & 255); return gg > 120 && gg > r + 50 && gg > b + 50 }
            if green >= 8 { try click(A(420, 156)); made += 1; try wait(350) }
        }
        if made > 0 { log.add("Crafted \(made) permanent item(s)") }
        log.note(.craft, "Last run: \(made) crafted, \(cells.count) slots checked")
        try click(A(440, 690)); try wait(150)
    }

    // MARK: Ads, AFK money, bonus popups

    func adsScan(_ f: Frame) throws {
        let boxes = f.text(R(380, 110, 905, 670)).filter { $0.s.count <= 18 }
        guard !boxes.isEmpty else { return }
        let avoid = ["buy", "purchase", "$", "€", "£", "ascend", "spend", "reset", "quit", "no thanks", "cancel"]
        for w in ["x2", "2x", "double", "watch", "claim", "collect", "free", "receive"] {
            guard let b = boxes.first(where: { $0.has(w) && !avoid.contains(where: $0.has) && isButton(f, $0) }) else { continue }
            try click(b.mid)
            log.add("Ads: \(b.s)")
            if w == "watch" {   // real video ads (mobile build): wait for a way out
                for _ in 0..<25 {
                    try wait(2000)
                    if try tapText(["close", "skip", "claim", "collect", "continue"], in: CGRect(x: 0, y: 0, width: 1280, height: 720)) { break }
                }
            }
            return
        }
    }

    /// Text sits on a solid, saturated fill (a game button), not on the playfield or HUD.
    func isButton(_ f: Frame, _ b: TextBox) -> Bool {
        let r = b.r.insetBy(dx: -5, dy: -4)
        let pts = [(r.minX, r.minY), (r.midX, r.minY), (r.maxX, r.minY), (r.minX, r.midY), (r.maxX, r.midY), (r.minX, r.maxY), (r.midX, r.maxY), (r.maxX, r.maxY)]
        let cs = pts.map { f.rgb($0.0, $0.1) }
        guard let c = cs.max(by: { a, b in cs.filter { Frame.near($0, a, 24) }.count < cs.filter { Frame.near($0, b, 24) }.count }) else { return false }
        let same = cs.filter { Frame.near($0, c, 24) }.count
        let ch = [Int(c >> 16 & 255), Int(c >> 8 & 255), Int(c & 255)]
        return same >= 5 && ch.max()! - ch.min()! > 60
    }
}

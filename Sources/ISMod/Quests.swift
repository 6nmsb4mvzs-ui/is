import Foundation

struct Dim { let name: String; let keys: [String]; let color: UInt32 }
let dims = [
    Dim(name: "Hills", keys: ["hill"], color: 0x00CBF8), Dim(name: "Hot Desert", keys: ["desert"], color: 0xBD4348),
    Dim(name: "Jungle", keys: ["jungle"], color: 0x009D93), Dim(name: "Frozen Fields", keys: ["frozen"], color: 0x6FF5F8),
    Dim(name: "Funky", keys: ["funky"], color: 0xB362C7), Dim(name: "Modern City", keys: ["city"], color: 0x000173),
    Dim(name: "Factory", keys: ["factory"], color: 0x00F8B5), Dim(name: "Valley", keys: ["valley"], color: 0xE198BF),
    Dim(name: "Castle", keys: ["castle"], color: 0x4F0085),
]

enum QKind: Equatable { case coins, slayer, kills(String?), bonus, chest, box, rage, portal, boss, heights, generic }

struct Quest {
    let text: String, cat: CheatID, kind: QKind, have: Double?, need: Double?
    var done: Bool { if let h = have, let n = need, n > 0 { return h >= n }; return false }
    var label: String { text.count > 34 ? String(text.prefix(33)) + "…" : text }
}

func groups(_ s: String, _ p: String) -> [String]? {
    guard let re = try? NSRegularExpression(pattern: p), let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
    return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : String(s[Range(m.range(at: $0), in: s)!]) }
}

private let eventWords = ["event", "halloween", "christmas", "xmas", "easter", "summer", "winter", "valentine", "anniversary", "lunar", "holiday", "spooky", "pumpkin", "candy", "snow"]

extension Engine {
    private var store: UserDefaults { .standard }
    var curDim: String? { get { store.string(forKey: "curDim") } set { store.set(newValue, forKey: "curDim") } }
    var dimMap: [String: String] { get { store.dictionary(forKey: "dimMap") as? [String: String] ?? [:] } set { store.set(newValue, forKey: "dimMap") } }

    // MARK: Shop navigation (ported coordinates)

    enum ShopTab { case gear, upgrades, quests }
    func openShop(_ t: ShopTab) throws {
        try click(A(1244, 712)); try wait(150)          // close if open
        try click(A(1163, 655)); try wait(220)          // open shop
        try click(A(850, 690)); try wait(80)            // equipment tab
        if t != .gear { try click(A(927, 683)); try wait(150) }
        if t == .quests { try click(A(1000, 690)); try wait(150) }
    }
    func closeShop() throws { try click(A(1244, 712)); try wait(150) }
    func scrollTop(_ at: CGPoint, probe: CGPoint) throws {
        for _ in 0..<15 { try scroll(20, at: at); try wait(40); if !(try fresh().is(probe, 0xD6D6D6)) { break } }
        try wait(400)
    }

    /// Clicks every green "claim" button on the visible quest page.
    private func claimPage() throws -> Int {
        var n = 0
        while n < 25, let p = try fresh().find(A(1160, 270), A(1160, 590), 0x11A622, 10) { try click(p); n += 1; try wait(260) }
        return n
    }

    func claimQuests() throws {
        try openShop(.quests)
        try scrollTop(A(1254, 272), probe: A(1254, 267))
        var total = 0
        for _ in 0..<40 {
            total += try claimPage()
            let f = try fresh()
            if !f.is(A(1267, 658), 0xA0A0A0) || f.is(A(1267, 655), 0xFFFFFF) { break }
            try scroll(-1, at: A(1267, 270)); try wait(100)
        }
        if total > 0 { log.add("Claimed \(total) quest reward(s)") }
        try closeShop()
    }

    // MARK: Quest reading (OCR)

    private func scanQuests() throws -> [Quest] {
        try openShop(.quests)
        let panel = R(808, 140, 1275, 665)
        // Optional category sub-tabs above the list
        let top = try read(R(808, 140, 1275, 268))
        let tabs: [(CheatID, TextBox)] = top.compactMap { b in
            b.has("temp") || b.has("daily") ? (.questTemp, b) : b.has("event") ? (.questEvent, b) : (b.has("normal") || b.s == "quests") ? (.questNormal, b) : nil
        }
        var out: [Quest] = [], seen = Set<String>()
        for (tabCat, tab) in (tabs.isEmpty ? [(CheatID.questNormal, nil as TextBox?)] : tabs.map { ($0.0, Optional($0.1)) }) {
            if let tab { try click(tab.mid); try wait(250) }
            try scrollTop(A(1254, 272), probe: A(1254, 267))
            var header = tabCat
            for _ in 0..<15 {
                _ = try claimPage()
                let f = try fresh()
                for q in parse(f.text(panel), header: &header) where seen.insert("\(q.cat)|\(q.text)").inserted { out.append(q) }
                if !f.is(A(1267, 658), 0xA0A0A0) || f.is(A(1267, 655), 0xFFFFFF) { break }
                try scroll(-3, at: A(1267, 270)); try wait(220)
            }
        }
        try closeShop()
        return out
    }

    private func parse(_ boxes: [TextBox], header: inout CheatID) -> [Quest] {
        // merge OCR boxes into visual lines
        var lines: [(y: CGFloat, s: String)] = []
        for b in boxes.sorted(by: { $0.r.midY < $1.r.midY }) {
            if let i = lines.indices.last, abs(lines[i].y - b.r.midY) < 12 { lines[i].s += " " + b.s } else { lines.append((b.r.midY, b.s)) }
        }
        var out: [Quest] = []
        for (i, l) in lines.enumerated() {
            let s = l.s
            if s.rangeOfCharacter(from: .decimalDigits) == nil {
                if s.contains("temporary") || s.contains("daily") { header = .questTemp } else if eventWords.contains(where: s.contains) { header = .questEvent }
                else if s.contains("quests") { header = .questNormal }
                continue
            }
            guard groups(s, #"^[^a-z0-9]*(kill|slay|defeat|destroy|collect|earn|gain|get|complete|finish|win|open|use|activate|jump|boost|dash|reach|travel|find|beat|claim|buy|ascend|craft)\b"#) != nil else { continue }
            var have: Double?, need: Double?
            var ctx = s
            for j in (i + 1)..<min(i + 3, lines.count) where lines[j].y - l.y < 48 { ctx += " " + lines[j].s }
            if let g = groups(ctx, #"([\d.,]+\s*[a-z]{0,2})\s*/\s*([\d.,]+\s*[a-z]{0,2})"#) { have = parseNum(g[1]); need = parseNum(g[2]) }
            var cat = header
            if groups(ctx, #"\b\d+\s*[hd]\s*\d*\s*m?\b|\b\d{1,2}:\d{2}\b"#) != nil { cat = .questTemp }
            if eventWords.contains(where: ctx.contains) { cat = .questEvent }
            out.append(Quest(text: s, cat: cat, kind: kind(s), have: have, need: need))
        }
        return out
    }

    private func kind(_ t: String) -> QKind {
        if t.contains("bonus stage") { return .bonus }
        if t.contains("chest") { return .chest }
        if t.contains("silver box") || t.contains("random box") { return .box }
        if t.contains("rage") { return .rage }
        if t.contains("portal") { return .portal }
        if t.contains("boss") { return .boss }
        if t.contains("heights") { return .heights }
        if t.contains("coin") || t.contains("slayer point") { return .coins }   // SP come from coins earned
        if t.contains("soul") { return .slayer }
        if let g = groups(t, #"^[^a-z0-9]*(kill|slay|defeat|destroy|beat)\s+[\d.,]+\s*[a-z]{0,2}\s+([a-z' -]+)"#) {
            var name = g[2].components(separatedBy: " in ").first!.trimmingCharacters(in: .whitespaces)
            if ["enemies", "enemy", "monsters", "monster", "mobs"].contains(name) { return .kills(nil) }
            if name.hasSuffix("ies") { name = String(name.dropLast(3)) + "y" } else if name.hasSuffix("es") && !name.hasSuffix("ees") { name = String(name.dropLast(2)) } else if name.hasSuffix("s") { name = String(name.dropLast()) }
            return .kills(name)
        }
        if t.contains("jump") || t.contains("boost") || t.contains("dash") || t.contains("kill") { return .slayer }
        return .generic
    }

    // MARK: Planning

    func questInterval() -> TimeInterval { explore != nil ? 75 : questIdle ? 600 : 150 }

    func planQuests() throws {
        let cats: [CheatID] = [.questTemp, .questEvent, .questNormal].filter(on.contains)
        let all = try scanQuests()
        let todo = all.filter { cats.contains($0.cat) && !$0.done }
        for c in cats {
            let n = todo.filter { $0.cat == c }.count
            log.note(c, n == 0 ? "All done — watching for new quests" : "\(n) open")
        }
        questIdle = todo.isEmpty
        guard let q = todo.min(by: { cost($0) < cost($1) }) else {
            questMode = nil; forced = []; questRage = false; explore = nil
            log.add("Quests: none open (\(all.count) read)"); return
        }
        log.note(q.cat, "→ \(q.label)" + (q.have.map { " (\(short($0))/\(short(q.need ?? 0)))" } ?? ""))
        log.add("Quest target: \(q.text)")
        questRage = q.kind == .rage
        switch q.kind {
        case .coins: questMode = .coins; forced = []
        case .slayer, .rage: questMode = .slayer; forced = []
        case .kills(let e): questMode = .slayer; forced = []; if let e { try route(e, q.have) }
        case .bonus: questMode = .mixed; forced = [.bonus]
        case .chest: questMode = .mixed; forced = [.chest]
        case .box: questMode = .mixed; forced = [.ads]
        case .boss: questMode = .slayer; forced = [.boss]
        case .heights: questMode = .mixed; forced = [.heights]
        case .portal:
            questMode = .mixed; forced = []
            let i = (dims.firstIndex { $0.name == curDim } ?? -1) + 1
            _ = try travel(dims[i % dims.count])
        case .generic: questMode = .mixed; forced = []
        }
    }

    private func cost(_ q: Quest) -> Int {
        let base: Int
        switch q.kind {
        case .kills(let e?): base = dimMap[e].map { $0 == curDim ? 1 : 3 } ?? 5
        case .bonus, .chest, .box, .portal: base = 2
        case .boss, .heights: base = 6
        default: base = 1
        }
        return base * 10 + [CheatID.questTemp, .questEvent, .questNormal].firstIndex(of: q.cat)!
    }

    /// Goes to the enemy's known dimension, or learns it by watching quest progress per dimension.
    private func route(_ enemy: String, _ have: Double?) throws {
        if let dn = dimMap[enemy] {
            explore = nil
            if dn != curDim, let d = dims.first(where: { $0.name == dn }) { _ = try travel(d) }
            return
        }
        guard var ex = explore, ex.enemy == enemy else { explore = Explore(enemy: enemy, have: have ?? 0, since: Date(), tried: []); return }
        if let h = have, h > ex.have {
            if let c = curDim { var m = dimMap; m[enemy] = c; dimMap = m; log.add("Learned: \(enemy) → \(c)") }
            explore = nil; return
        }
        if Date().timeIntervalSince(ex.since) > 140 {
            if let c = curDim { ex.tried.insert(c) }
            if let next = dims.first(where: { !ex.tried.contains($0.name) && $0.name != curDim }), try travel(next) {
                ex.since = Date(); ex.have = have ?? 0
            }
            if ex.tried.count >= dims.count { ex.tried = [] }
            explore = ex
        }
    }

    // MARK: Portal

    func portalReady(_ f: Frame) -> Bool {
        guard f.is(A(1180, 166), 0x830399) || f.is(A(1180, 166), 0x290130) else { return false }
        return f.find(A(1154, 144), A(1210, 155), 0xFFFFFF, 9) == nil   // timer text hidden = ready
    }

    func travel(_ d: Dim) throws -> Bool {
        guard portalReady(try fresh()) else { log.note(.questNormal, "Waiting for portal → \(d.name)"); return false }
        try click(A(1180, 150)); try wait(400)
        try scrollTop(A(867, 300), probe: A(875, 250))
        for _ in 0..<30 {
            let f = try fresh()
            if let b = f.text(R(430, 200, 900, 560)).first(where: { b in d.keys.contains(where: b.has) }) { try click(CGPoint(x: A(770, 0).x, y: b.mid.y)); return try arrived(d) }
            if let p = f.find(A(470, 230), A(470, 540), d.color, 10) { try click(CGPoint(x: p.x + 300, y: p.y)); return try arrived(d) }
            if !f.is(A(875, 536), 0xD6D6D6) { break }
            try scroll(-1, at: A(867, 300)); try wait(150)
        }
        try click(A(600, 600))
        log.add("Portal: \(d.name) not found in list")
        return false
    }

    private func arrived(_ d: Dim) throws -> Bool {
        try wait(900)
        try tapText(["yes", "confirm", "travel"], in: R(300, 200, 980, 650))
        curDim = d.name
        log.add("Portal → \(d.name)")
        try wait(9000)
        return true
    }
}

/// 1200000 → "1.2M"
func short(_ v: Double) -> String {
    let u: [(Double, String)] = [(1e15, "Qa"), (1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")]
    guard let (d, s) = u.first(where: { v >= $0.0 }) else { return String(Int(v)) }
    let x = v / d
    return (x >= 100 || x == x.rounded() ? String(Int(x)) : String(format: "%.1f", x)) + s
}

struct Explore { let enemy: String; var have: Double; var since: Date; var tried: Set<String> }

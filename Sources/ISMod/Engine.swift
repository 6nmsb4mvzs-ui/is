import AppKit

struct Abort: Error {}

final class Flag {
    private let l = NSLock(); private var v: Bool
    init(_ v: Bool) { self.v = v }
    var value: Bool { get { l.lock(); defer { l.unlock() }; return v } set { l.lock(); v = newValue; l.unlock() } }
}

/// Reference-space rect from Windows-script corner coordinates.
func R(_ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int) -> CGRect {
    let a = A(x1, y1), b = A(x2, y2)
    return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
}

enum RunMode: String { case coins, slayer, mixed }

/// Single worker thread: reacts to game events, runs due UI tasks one at a time, drives the runner.
final class Engine {
    static let shared = Engine()
    let game = Game()
    let cap = Capture()
    let log = Log.shared
    lazy var input: Input = { let i = Input(game); i.isFront = { [unowned self] in self.front.value }; return i }()
    let menuOpen = Flag(false), front = Flag(false), tourRequest = Flag(false)
    var touring = false

    var on: Set<CheatID> = []          // enabled + quest-forced, refreshed every tick
    var opt = Options()
    var forced: Set<CheatID> = []      // minigames a quest needs
    var questMode: RunMode?            // runner mode a quest wants
    var questRage = false
    var questIdle = false
    var explore: Explore?
    private var last: [String: Date] = [:]
    private var lastAction = Date.distantPast
    private var task: CheatID?
    var due: [CheatID: Date] = [:]
    var burstUntil = Date.distantPast, burstArrows = false, burstBoost = false
    var boosts = 0, jumps = 0, spins = 0
    var activity: NSObjectProtocol?
    private var runStart: Date?
    private var nextEvents = Date()
    private var nextSlow = Date(), nextAds = Date(), lastJump = Date.distantPast, nextBoost = Date(), nextRage = Date()
    var questsOn: Bool { !on.isDisjoint(with: [.questTemp, .questNormal, .questEvent]) }

    func start() {
        let t = Thread { [unowned self] in self.loop() }
        t.name = "ISMod.engine"; t.qualityOfService = .userInteractive; t.start()
    }

    private func loop() {
        var lastLocate = Date.distantPast, perms = true
        while true {
            autoreleasepool {
                let s = Store.shared.snapshot()
                Frame.tol = s.opt.tolerance; opt = s.opt
                if tourRequest.value {
                    tourRequest.value = false; releaseKeys()
                    let d = calibrationTour(into: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/ISMod Tour"))
                    DispatchQueue.main.async { NSWorkspace.shared.activateFileViewerSelecting([d]) }
                    return
                }
                if s.on.isEmpty || s.paused {
                    stayAwake(false); runStart = nil
                    log.set(s.paused ? "Paused" : "Idle — enable a cheat"); msleep(300); return
                }
                stayAwake(true)
                if runStart == nil { runStart = Date() }
                if s.opt.stopHours > 0, Date().timeIntervalSince(runStart!) > Double(s.opt.stopHours) * 3600 {
                    log.add("Auto-paused after \(s.opt.stopHours) h"); runStart = nil
                    DispatchQueue.main.async { Store.shared.paused = true }; return
                }
                if Date().timeIntervalSince(lastLocate) > 2 {
                    lastLocate = Date()
                    let ok = game.locate(); log.game(ok)
                    if ok { cap.ensure(game) }
                    perms = AXIsProcessTrusted()
                }
                guard perms else { log.set("Needs Accessibility permission (Settings tab)"); msleep(700); return }
                guard game.found else { log.set("Waiting for Idle Slayer window…"); msleep(700); return }
                guard cap.running, let f = cap.frame(game) else {
                    log.set(cap.error.map { "Capture: \($0)" } ?? "Starting capture…"); msleep(400); return
                }
                if s.on.isDisjoint(with: [.questTemp, .questNormal, .questEvent]) { forced = []; questMode = nil; questRage = false }
                on = s.on.union(forced)
                log.set(front.value ? "Running · \(s.on.count) active" : "Running (keys only — game in background)")
                do { try tick(f) } catch { releaseKeys() }
            }
            msleep(30)
        }
    }

    /// True at most once per `secs` for a given key (stops stuck triggers from looping).
    func every(_ key: String, _ secs: TimeInterval) -> Bool {
        let now = Date()
        if let t = last[key], now.timeIntervalSince(t) < secs { return false }
        last[key] = now; return true
    }

    private func tick(_ f: Frame) throws {
        let now = Date(), free = front.value && !menuOpen.value
        let mouse = free && f.time > lastAction   // never react to a frame captured before our own last click
        // Fast reactive checks (ported pixel triggers); clicks only when the mouse is free
        let megahorde = f.is(A(385, 280), 0x140C1C)
        if on.contains(.tempCraft), mouse, megahorde, f.find(A(625, 143), A(629, 214), 0xA86D0A) != nil, every("tempCraft", 60) { try run(.tempCraft) { try tempCraft() } }
        if on.contains(.rage), megahorde, every("horde", 8) { try run(.rage) { try rageHorde() } }
        if on.contains(.events), megahorde { burst(10, arrows: true, "megahorde") }
        if on.contains(.events), now >= nextEvents { nextEvents = now + 1; eventScan(f) }
        if on.contains(.lounge), mouse, every("lounge", 2) { try run(.lounge) { try loungeSpin(f) } }
        if on.contains(.rage), f.find(A(625, 143), A(629, 214), 0xA86D0A) != nil, every("soul", 1.5) { input.tap(.r) }
        if mouse {
            if on.contains(.ads), f.is(A(650, 36), 0xCA9700), every("box", 3) { log.add(String(format: "Silver box collected (frame %.0f ms old)", now.timeIntervalSince(f.time) * 1000)); f.dump("silverbox"); try click(A(644, 49)) }
            if questsOn, f.is(A(1130, 610), 0xCBCB4C), every("claim", 90) { try run(nil) { try claimQuests() } }
            if on.contains(.minions), f.is(A(99, 113), 0xFFFF7A), every("minionPing", 180) { due[.minions] = .distantPast }
            if on.contains(.chest), f.is(A(187, 296), 0xFFBB31), f.is(A(187, 303), 0xF68F37), every("chest", 15) { try run(.chest) { try chestHunt() } }
        }
        if mouse, now >= nextSlow {
            nextSlow = now + 5
            if f.is(A(680, 593), 0xAF0000) { try click(A(780, 600)) }
            if on.contains(.bonus), f.is(A(660, 254), 0xFFE737), f.is(A(638, 236), 0xFFBB31) { try run(.bonus) { try bonusStage() } }
            if on.contains(.boss), f.is(A(639, 224), 0xFF878A), f.is(A(634, 224), 0xF263BD), f.is(A(644, 224), 0xFFF38F), every("boss", 30) {
                try run(.boss) { if f.is(A(30, 690), 0x0B0303) { log.add("Knight boss: skipped (unsupported)") } else { try bossVictor() } }
            }
            if on.contains(.heights), f.is(A(671, 213), 0xC2F4F9), f.find(A(640, 240), A(634, 640), 0xFFCC66) != nil, every("heights", 30) { try run(.heights) { try heights() } }
        }
        if on.contains(.ads), mouse, now >= nextAds { nextAds = now + 6; try run(.ads) { try adsScan(f) } }

        // One due UI task per tick, only while the mouse is free
        if free {
            let shop = TimeInterval(max(1, opt.shopMins) * 60)
            let jobs: [(CheatID, TimeInterval, () throws -> Void)] = [
                (.minions, 600, self.minions), (.ascend, 240, self.ascend), (.gear, shop, self.gear),
                (.upgrades, shop, self.upgrades), (.craft, 900, self.craft), (.portals, 60, self.portalCycle),
            ]
            for (id, every, body) in jobs where on.contains(id) && now >= due[id, default: .distantPast] {
                due[id] = now + every; try run(id, body); return
            }
            if questsOn, now >= due[.questNormal, default: .distantPast] {
                due[.questNormal] = now + questInterval(); try run(nil) { try planQuests() }; return
            }
        }
        runner(f)
    }

    // MARK: Runner (jump / boost / rage)

    private func runner(_ f: Frame) {
        let c = on.contains(.farmCoins), s = on.contains(.farmSlayer)
        var mode: RunMode? = c && s ? .mixed : c ? .coins : s ? .slayer : nil
        if questsOn { mode = questMode ?? mode ?? .mixed }
        let now = Date(), grind = on.contains(.grind), burst = now < burstUntil
        if mode == nil, grind || burst { mode = .slayer }
        guard let m = mode else { return }
        if now >= nextBoost {                                                        // dash whenever off cooldown
            input.tap(.right); boosts += 1
            nextBoost = now + (burst && burstBoost ? 0.1 : grind ? 0.25 : 0.28)      // Frenzy: spam for "Boosted Boost"
        }
        var gap: TimeInterval = m == .slayer ? 0.15 : m == .mixed ? 0.4 : 1.0       // slayer: constant shooting
        if grind || (burst && burstArrows) { gap = 0.12 }                            // jump + mid-air arrows nonstop
        let since = now.timeIntervalSince(lastJump)
        if since >= gap || (m != .slayer && since >= 0.25 && coinsAbove(f)) { input.tap(.up); jumps += 1; lastJump = now }
        grindNote()
        if questRage, now >= nextRage { input.tap(.r); nextRage = now + 5 }
    }

    /// Gold pixels in the air ahead of the player and few on the ground lane → jump for them.
    private func coinsAbove(_ f: Frame) -> Bool {
        let gold: (UInt32) -> Bool = { c in
            let r = Int(c >> 16 & 255), g = Int(c >> 8 & 255), b = Int(c & 255)
            return r > 200 && g > 150 && g < 235 && b < 90 && r - g < 90
        }
        let air = f.count(CGRect(x: 170, y: 110, width: 330, height: 260), step: 6, gold)
        return air >= 3 && f.count(CGRect(x: 170, y: 380, width: 330, height: 85), step: 6, gold) < 3
    }

    // MARK: Helpers for tasks

    func releaseKeys() { for k in [Key.up, .right, .a, .d] { input.key(k, false) } }

    /// Runs a long task; turning its cheat off (or pausing) aborts it cleanly.
    func run(_ id: CheatID?, _ body: () throws -> Void) throws {
        let prev = task; task = id ?? task
        defer { task = prev; releaseKeys() }
        do { try body() } catch is Abort { if Store.shared.snapshot().paused { throw Abort() } }
    }

    func check() throws {
        let s = Store.shared.snapshot()
        if s.paused || (s.on.isEmpty && !touring) { throw Abort() }
        if let t = task, !s.on.contains(t), !forced.contains(t) { throw Abort() }
    }

    func wait(_ ms: Int) throws {
        let end = Date().addingTimeInterval(Double(ms) / 1000)
        while true {
            try check()
            let left = Int(end.timeIntervalSinceNow * 1000)
            if left <= 0 { return }
            msleep(min(20, left))
        }
    }

    /// Blocks while the menu covers the game or another app is in front.
    func mouseReady() throws { while menuOpen.value || !front.value { try check(); msleep(60) } }
    func click(_ p: CGPoint, _ n: Int = 1) throws { try mouseReady(); input.click(p, times: n); lastAction = Date() }
    func scroll(_ lines: Int32, at p: CGPoint) throws { try mouseReady(); input.scroll(lines, at: p); lastAction = Date() }

    func fresh() throws -> Frame {
        try check()
        guard let f = cap.frame(game, after: Date()) else { throw Abort() }
        return f
    }
    func read(_ r: CGRect, fast: Bool = false) throws -> [TextBox] { try fresh().text(r, fast: fast) }

    /// Clicks the first OCR box containing any of `words`; returns whether it clicked.
    @discardableResult func tapText(_ words: [String], in r: CGRect, avoid: [String] = []) throws -> Bool {
        guard let b = try read(r).first(where: { b in words.contains(where: b.has) && !avoid.contains(where: b.has) }) else { return false }
        try click(b.mid); return true
    }

    /// Polls fresh frames until `test` passes (true) or timeout (false).
    func until(_ ms: Int, _ test: (Frame) -> Bool) throws -> Bool {
        let end = Date().addingTimeInterval(Double(ms) / 1000)
        repeat { if test(try fresh()) { return true } } while Date() < end
        return false
    }
    func untilPos(_ ms: Int, _ test: (Frame) -> CGPoint?) throws -> CGPoint? {
        let end = Date().addingTimeInterval(Double(ms) / 1000)
        repeat { if let p = test(try fresh()) { return p } } while Date() < end
        return nil
    }

    /// Hold a key `press` ms, then wait `post` ms (Windows script's cSend).
    func hold(_ press: Int, _ post: Int = 0, _ k: Key = .up) throws {
        input.key(k, true); try wait(press); input.key(k, false); try wait(post)
    }
}

/// Parses game numbers like "1,234", "1.5K", "3.2e15", "12 Qa".
func parseNum(_ s: String) -> Double? {
    let units: [String: Double] = ["k": 1e3, "m": 1e6, "b": 1e9, "t": 1e12, "qa": 1e15, "qi": 1e18, "sx": 1e21, "sp": 1e24, "oc": 1e27, "no": 1e30, "dc": 1e33]
    let t = s.lowercased().replacingOccurrences(of: ",", with: "")
    guard let r = t.range(of: #"\d+(\.\d+)?(e[+]?\d+)?\s*(qa|qi|sx|sp|oc|no|dc|k|m|b|t)?\b"#, options: .regularExpression) else { return nil }
    let m = String(t[r]).replacingOccurrences(of: " ", with: "")
    let num = m.prefix { "0123456789.e+".contains($0) }
    guard let v = Double(num) else { return nil }
    return v * (units[String(m.dropFirst(num.count))] ?? 1)
}

import Foundation

/// Macros for long grinds (achievement counters, events, portals, lounge, Megahorde crafting).
extension Engine {
    // MARK: Event Reactor — banner OCR → burst modes in the runner

    func eventScan(_ f: Frame) {
        let t = f.text(R(300, 60, 980, 320), fast: true).map(\.s).joined(separator: " ")
        guard !t.isEmpty else { return }
        if t.contains("horde") { burst(12, arrows: true, "horde") }
        if t.contains("frenzy") { burst(15, boost: true, "frenzy") }
        if t.contains("coin"), ["rain", "rush", "pattern", "shower"].contains(where: t.contains) { burst(8, arrows: true, "coin event") }
    }

    func burst(_ secs: TimeInterval, arrows: Bool = false, boost: Bool = false, _ name: String) {
        burstUntil = Date().addingTimeInterval(secs); burstArrows = arrows; burstBoost = boost
        if every("ev-\(name)", 20) { log.add("Event: \(name)"); log.note(.events, "Last: \(name)") }
    }

    // MARK: Lounge Auto-Spin

    func loungeSpin(_ f: Frame) throws {
        let boxes = f.text(), all = boxes.map(\.s).joined(separator: " ")   // accurate OCR: fast mode misses button labels
        guard ["slayer machine", "roulette", "chips", "lounge"].contains(where: all.contains) else { log.note(.lounge, "Open the Slayer Machine or Roulette"); return }
        if ["not enough", "no chips", "0 chips"].contains(where: all.contains) { log.note(.lounge, "Out of chips · \(spins) spins"); return }
        guard let b = boxes.first(where: { b in ["spin", "play", "roll"].contains(where: b.has) && b.s.count <= 12
            && !["buy", "$", "€", "£", "auto"].contains(where: b.has) && isButton(f, b) }) else { return }
        try click(b.mid)
        spins += 1; log.note(.lounge, "\(spins) spins this session")
        try wait(1800)
    }

    // MARK: Portal Cycle

    func portalCycle() throws {
        guard portalReady(try fresh()) else { log.note(.portals, "Portal cooling down"); return }
        let i = (dims.firstIndex { $0.name == curDim } ?? -1) + 1
        let d = dims[i % dims.count]
        if try travel(d) {
            let n = UserDefaults.standard.integer(forKey: "portalPasses") + 1
            UserDefaults.standard.set(n, forKey: "portalPasses")
            log.note(.portals, "\(n) passes · now \(d.name)")
        }
    }

    // MARK: Megahorde crafts (ported BuyTempItem)

    func tempCraft() throws {
        for (name, color) in [("Rage Pill", UInt32(0x871646)), ("Soul Bonus", 0x7D55D8)] {
            try click(A(160, 100)); try wait(150)          // open menu
            try click(A(260, 690)); try wait(200)          // temporary items tab
            if let p = try fresh().find(A(43, 330), A(625, 630), color) {
                try click(p); try wait(200); try click(A(420, 156)); log.add("Crafted \(name)")
            } else { log.add("\(name): not enough materials") }
            try click(A(440, 690)); try wait(120)          // close
        }
    }

    // MARK: Long sessions

    /// Keeps the Mac (and display, so the game keeps rendering) awake and prevents App Nap while running.
    func stayAwake(_ yes: Bool) {
        if yes, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: opt.keepAwake ? [.userInitiated, .idleDisplaySleepDisabled, .latencyCritical] : [.userInitiated, .latencyCritical],
                                                             reason: "Automating Idle Slayer")
        } else if !yes, let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    func grindNote() {
        guard on.contains(.grind), every("grindNote", 3) else { return }
        log.note(.grind, "\(short(Double(boosts))) boosts · \(short(Double(jumps))) jumps/arrows")
    }
}

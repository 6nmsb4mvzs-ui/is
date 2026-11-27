import Foundation

/// Faithful ports of the Windows script's minigame solvers (timings unchanged).
extension Engine {
    func slider() throws {
        let f = try fresh()
        let drags: [(CGPoint, CGPoint, CGPoint, CGPoint)] = [
            (A(441, 560), A(443, 560), A(840, 560), A(450, 560)), (A(441, 620), A(443, 620), A(840, 620), A(450, 620)),
            (A(847, 560), A(850, 560), A(450, 560), A(840, 560)), (A(847, 620), A(850, 620), A(450, 620), A(840, 620)),
        ]
        for (a, b, from, to) in drags where f.find(a, b, 0x007E00) != nil { try mouseReady(); input.drag(from, to); return }
    }

    private func white(_ x1: Int, _ y1: Int, _ x2: Int, _ y2: Int, _ ms: Int = 15000) throws -> Bool {
        try until(ms) { $0.find(A(x1, y1), A(x2, y2), 0xFFFFFF) != nil }
    }
    private func seq(_ s: [(Int, Int)]) throws { for (p, w) in s { try hold(p, w) } }
    private func taps(_ n: Int) throws { for _ in 0..<n { input.tap(.up); try wait(500) } }

    // MARK: Chest hunt

    private enum Chest { case reward, mimic, x2, end }
    private enum CState { case noMimic, oneMimic, twoMimics, openSaver, normal }

    func chestHunt() throws {
        log.add("Chest hunt started")
        try wait(2000)
        var saver: (Int, Int)?
        let f = try fresh()
        outer: for r in 0..<3 { for c in 0..<10 {
            let x = 185 + c * 95, y = 325 + r * 95
            if f.find(A(x, y - 1), A(x + 5, y), 0xFFEB04) != nil { saver = (x, y); break outer }
        } }
        try chestGrid(saver)
        var perfect = false, n = 0
        while true {
            try wait(50); n += 1
            let g = try fresh()
            if g.is(A(550, 694), 0xAF0000) { break }
            if g.is(A(457, 439), 0xF68F37) { perfect = true; try click(A(457, 439)) }
            if n > 200 { log.add("Chest hunt: blocked, retrying grid"); try chestGrid(saver); n = 0 }
        }
        log.add(perfect ? "Perfect chest hunt completed" : "Chest hunt completed")
        try click(A(643, 693))
    }

    private func chestGrid(_ saver: (Int, Int)?) throws {
        var count = 0, state = CState.noMimic
        for r in 0..<3 { for c in 0..<10 {
            let x = 185 + c * 95, y = 325 + r * 95
            if let s = saver, s == (x, y) { continue }
            try click(A(x + 33, y - 23)); try wait(550)
            let g = try fresh()
            var res = Chest.reward
            if g.is(A(550, 694), 0xAF0000) { return }
            if g.is(A(500, 210), 0x00FF00) { try wait(1000); res = .x2 } else if g.is(A(434, 211), 0xFF0000) { try wait(1500); res = .mimic }
            state = next(count, state, res)
            if state == .openSaver {
                if let s = saver { try click(A(s.0 + 33, s.1 - 23)); try wait(550) }
                state = .normal
            }
            count += 1
        } }
    }

    private func next(_ n: Int, _ s: CState, _ c: Chest) -> CState {
        if s == .normal { return .normal }
        if c == .x2 { return .openSaver }                 // always take the saver after a 2x chest
        if opt.perfectChest, c == .reward, (s == .noMimic && n == 13) || (s == .oneMimic && n == 15) || (s == .twoMimics && n == 21) { return .openSaver }
        if n == 0 { return c == .mimic ? .oneMimic : .noMimic }
        if n == 1 {
            if !opt.perfectChest { return .openSaver }
            if c == .mimic { return s == .noMimic ? .oneMimic : s == .oneMimic ? .twoMimics : s }
        }
        return s
    }

    // MARK: Bonus stage

    func bonusStage() throws {
        log.add("Bonus stage started")
        try wait(200)
        let bs3 = try fresh().find(A(160, 498), A(200, 498), 0x16171F) != nil
        for _ in 0..<60 { try slider(); try wait(500); if !(try fresh().is(A(775, 448), 0xFFFFFF)) { break } }
        if opt.skipBonus {
            for _ in 0..<900 { try wait(200); if try bsFail() { return } }
            return
        }
        try wait(3900)
        let sb = try fresh().is(A(454, 91), 0xE1E0E2)
        log.add("Bonus stage \(bs3 ? 3 : 2)\(sb ? " (Spirit Boost)" : "")")
        if bs3 { try bonus3(sb) } else { try bonus2(sb) }
    }

    private func bsFail() throws -> Bool {
        guard try fresh().is(A(716, 600), 0xAF0000) else { return false }
        try click(A(716, 600)); log.add("Bonus stage ended"); return true
    }

    private func bonus2(_ sb: Bool) throws {
        let s2: [(Int, Int)] = [(156, 719), (47, 687), (360, 1390), (485, 344), (406, 749), (78, 600), (94, 900), (109, 954), (31, 672), (515, 1344), (484, 297), (406, 749), (78, 600), (94, 900), (109, 954), (31, 672), (515, 1344), (469, 219), (297, 750), (156, 500), (110, 3000), (360, 2984), (531, 2313)]
        let s1: [(Int, Int)] = sb
            ? [(94, 1640), (47, 2072), (187, 688), (31, 672), (31, 1700), (94, 1640), (47, 2072), (187, 688), (31, 672), (31, 1700), (94, 5000)]
            : [(94, 1640), (32, 1218), (94, 600), (109, 1828), (63, 640), (47, 688), (78, 1906), (141, 1625), (47, 3187), (47, 734), (47, 750), (78, 1203), (110, 5000)]
        let loop3: [(Int, Int)] = sb ? [(109, 1203), (31, 641), (47, 1200), (1, 3100)] : [(109, 1203), (31, 641), (47, 1578), (47, 2437)]
        let s3 = Array(repeating: loop3, count: 3).flatMap { $0 } + [(109, 1203), (31, 641), (47, 5125)]
        let s4: [(Int, Int)] = sb
            ? [(32, 2800), (31, 809), (41, 1200), (100, 900), (641, 500), (31, 850), (41, 770), (641, 400), (31, 850), (41, 870), (641, 300), (31, 850), (41, 790), (641, 400), (31, 850), (41, 840), (641, 300), (31, 850), (41, 840), (641, 300)]
            : [(32, 1375), (641, 690), (41, 1375), (41, 1374), (641, 690), (41, 1373), (41, 2500), (31, 809), (41, 1375), (41, 1374), (641, 690), (41, 1373), (41, 1372), (641, 690), (41, 1371), (41, 0)]

        _ = try until(15000) { $0.is(A(220, 465), 0xCFBCB8) }; try wait(200)
        try seq(s1); if try bsFail() { return }
        try hold(40, sb ? 2500 : 5000); try taps(sb ? 19 : 17); if try bsFail() { return }
        _ = try until(15000) { $0.is(A(780, 513), 0xBB26DF) }
        try seq(s2); if try bsFail() { return }
        try hold(350, 1000); try taps(20); if try bsFail() { return }
        _ = try until(15000) { $0.find(A(151, 465), A(220, 465), 0xCFBCB8) != nil }
        try seq(s3); if try bsFail() { return }
        try hold(900, 200); try taps(20); if try bsFail() { return }
        _ = try until(15000) { $0.find(A(250, 472), A(100, 250), 0x0D2030) != nil }; try wait(200)
        try seq(s4); try taps(23); _ = try bsFail()
        log.add("Bonus stage 2 finished")
    }

    private func bonus3(_ sb: Bool) throws {
        var sec = 0, retried = false
        while sec < 4 {
            let ok: Bool
            switch sec {
            case 0: ok = try bs3a(sb)
            case 1: ok = try bs3b(sb)
            case 2: ok = try bs3c(sb)
            default: ok = try bs3d(sb)
            }
            if ok { log.add("Bonus stage 3 · section \(sec + 1) done"); sec += 1 } else if !retried { retried = true } else { return }
        }
    }

    private func bs3Fail() throws -> Bool {
        let f = try fresh()
        if f.is(A(615, 590), 0x00A400) { try click(A(560, 600)); log.add("Bonus stage 3: second wind"); try wait(1000); return true }
        if f.is(A(1130, 604), 0x989898) || f.find(A(115, 570), A(125, 590), 0x09439B) != nil || f.find(A(115, 570), A(125, 590), 0x099B66) != nil {
            log.add("Bonus stage 3 failed"); return true
        }
        return false
    }

    private func loot3(_ count: Int = 25, early: Bool = true) throws -> Bool {
        if try bs3Fail() { return false }
        for i in 1...count {
            if early && i > 8 { if try until(480, { $0.is(A(1100, 240), 0x8D87A2) || $0.find(A(1100, 240), A(1100, 440), 0x8D87A2) != nil }) { break } } else { try wait(500) }
            try hold(0, 0)
        }
        return !(try bs3Fail())
    }

    private func wall(_ n: Int = 5, _ w: Int = 50) throws { for _ in 0..<n { try hold(30, w) } }

    private func bs3a(_ sb: Bool) throws -> Bool {
        _ = try white(520, 200, 580, 250); try wait(360)
        try seq([(140, 530), (70, 640), (80, 740), (150, 765), (65, 625), (65, 500)])
        _ = try white(540, 335, 555, 360, 700)
        try seq([(150, 750), (200, 200)])
        _ = try white(390, 230, 410, 250, 3500)
        try seq([(130, 545), (70, 620), (80, 400)])
        _ = try white(500, 200, 515, 250, 1500)
        try seq([(150, 755), (65, 625), (65, 500)])
        _ = try white(540, 335, 555, 360, 700)
        try seq([(150, 740), (200, 1490), (110, 580), (65, 640), (80, 740), (150, 765), (130, 560), (70, 650)])
        try wait(800)
        return try loot3(21)
    }

    private func bs3b(_ sb: Bool) throws -> Bool {
        _ = try white(306, 200, 309, 275)
        for _ in 0..<2 {
            try seq([(80, 440), (95, 660), (105, 500)])
            _ = try white(475, 445, 482, 475, 1000)
            try seq([(79, 601), (63, 980), (82, 440), (95, 660), (48, 750)])
            _ = try white(515, 265, 522, 285, 1200)
            try hold(63, 500); try wall(1); try wait(80); try wall(1); try wait(300); try wall(4)
            _ = try white(306, 200, 309, 275, 1000)
        }
        try seq([(80, 440), (95, 660)])
        return try loot3()
    }

    private func bs3c(_ sb: Bool) throws -> Bool {
        var upper = false
        _ = try white(280, 385, 330, 435); try wait(600)
        for _ in 0..<2 {
            if upper { try wall(); upper = false } else {
                try hold(120, 100); _ = try white(205, 395, 215, 410, 780); try hold(95, 225); try wall()
            }
            try wait(2000); try hold(300, 500); try wall()
            _ = try white(205, 395, 215, 410, 900)
            try hold(95, 250); try wall(1, 715); try wall(6)
            if try white(300, 415, 330, 435, sb ? 1000 : 2500) { try wait(2500) } else { upper = true }
            try wait(150)
        }
        return try loot3()
    }

    private func bs3d(_ sb: Bool) throws -> Bool {
        _ = try white(330, 170, 380, 195)
        if sb { for _ in 0..<14 { try hold(110, 1180) }; try hold(300, 300) }
        else { for _ in 0..<5 { try seq([(300, 600), (300, 420), (35, 748), (35, 540), (35, 1160)]) } }
        return try loot3(25, early: false)
    }

    // MARK: Boss fight (Victor)

    func bossVictor() throws {
        log.add("Boss fight: Victor")
        for _ in 0..<60 { try slider(); try wait(500); if !(try fresh().is(A(653, 222), 0xFFF38F)) { break } }
        let shoot = Flag(true)
        let t = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))
        t.schedule(deadline: .now(), repeating: .milliseconds(50))
        t.setEventHandler { [unowned self] in if shoot.value { self.input.tap(.up, hold: 8) } }
        t.resume(); defer { t.cancel() }
        try wait(5000)
        var first = true, every = 2.0, tick = Date()
        let start = Date()
        func burst(_ n: Int) throws { for _ in 0..<n { try wait(10); input.tap(.up, hold: 8) } }
        while true {
            let f = try fresh()
            if !first, f.find(A(1072, 150), A(1072, 488), 0xFFFFFF) != nil { try wait(350); try hold(100); try burst(18) }
            if let p = f.find(A(919, 292), A(919, 452), 0xFFFFFF) {
                shoot.value = false
                if p.y <= A(0, 370).y { try wait(730); if first { shoot.value = true } else { try burst(15) } }
                else { try wait(200); if first { shoot.value = true } else { try hold(100); try burst(18) } }
            }
            guard Date().timeIntervalSince(tick) > every else { continue }
            tick = Date()
            if f.is(A(835, 477), 0xFD3169) { shoot.value = false; try wait(500); try click(A(615, 563)); log.add("Victor defeated"); return }
            if first, f.is(A(272, 130), 0xAE6C37) {
                first = false; every = 10; log.add("Victor stage 2"); shoot.value = true
                _ = try until(30000) { !$0.is(A(272, 130), 0xAE6C37) }
                try wait(4000); shoot.value = false
            }
            if Date().timeIntervalSince(start) > 200 { log.add("Victor: timed out"); return }
        }
    }

    // MARK: Ascending Heights

    func heights() throws {
        log.add("Ascending Heights started")
        for _ in 0..<60 { try slider(); try wait(500); if try fresh().find(A(640, 240), A(634, 640), 0xFFCC66) == nil { break } }
        try wait(3900)
        var last = CGPoint.zero, same = 0, stuck = false, check = Date()
        let start = Date()
        while true {
            if Date().timeIntervalSince(start) > 240 { try hold(3000, 100, .a); try hold(3000, 0, .d); log.add("Ascending Heights: timeout"); return }
            let f = try fresh()
            if Date().timeIntervalSince(check) > 5 {
                check = Date()
                if f.is(A(190, 125), 0xFFAF36) { log.add("Ascending Heights: failed"); return }
                if f.is(A(540, 560), 0x00A400) { try wait(2000); try click(A(560, 570)) }
                if f.find(A(700, 385), A(730, 385), 0x7A444A) != nil { try hold(15000, 0, .d); log.add("Ascending Heights: won"); return }
            }
            guard let pl = f.find(A(375, 260), A(900, 730), 0x633E75), let pf = platform(f, pl, stuck) else { continue }
            if pf == last { same += 1; if same >= 5 { stuck = true } } else { same = 0; stuck = false }
            last = pf
            if pf.x > pl.x { try mouseReady(); input.press(A(1100, 600), ms: 100) }
            else if pf.x + 35 < pl.x - 35 { try mouseReady(); input.press(A(100, 600), ms: 100) }
        }
    }

    private func platform(_ f: Frame, _ p: CGPoint, _ wide: Bool) -> CGPoint? {
        let lo = A(375, 0).x, hi = A(900, 0).x, bottom = A(0, 752).y
        var cur = wide ? nil : f.find(CGPoint(x: max(lo, p.x - 130), y: p.y + 50), CGPoint(x: min(hi, p.x + 130), y: bottom), 0xC0CBDC)
        if cur == nil { cur = f.find(CGPoint(x: lo, y: p.y + 50), CGPoint(x: hi, y: bottom), 0xC0CBDC) }
        var n = 0
        while let c = cur, n < 1000 {
            n += 1
            if !f.is(CGPoint(x: c.x + 6, y: c.y), 0x8B9BB4) { return c }
            if c.y + 2 > bottom { return nil }
            cur = f.find(CGPoint(x: lo, y: c.y + 1), CGPoint(x: hi, y: bottom), 0xC0CBDC)
        }
        return nil
    }
}

import Foundation

enum CheatID: String, CaseIterable, Identifiable {
    case farmCoins, farmSlayer, questTemp, questNormal, questEvent, ascend, minions, gear, upgrades, craft, ads
    case rage, chest, bonus, boss, heights
    case grind, events, portals, lounge, tempCraft
    var id: String { rawValue }

    static let groups: [(String, [CheatID])] = [
        ("Farm", [.farmCoins, .farmSlayer]),
        ("Quests", [.questTemp, .questNormal, .questEvent]),
        ("Progress", [.ascend, .minions, .gear, .upgrades, .craft, .ads]),
        ("Minigames", [.rage, .chest, .bonus, .boss, .heights]),
        ("Grinds", [.grind, .events, .portals, .lounge, .tempCraft]),
    ]

    var meta: (title: String, info: String, icon: String) {
        switch self {
        case .farmCoins:   return ("Autofarm Coins", "Stay in dimension, coins over enemies", "dollarsign.circle.fill")
        case .farmSlayer:  return ("Autofarm Slayer Points", "Stay in dimension, enemies over coins", "flame.fill")
        case .questTemp:   return ("Quests · Temporary", "Route & finish temporary quests", "hourglass")
        case .questNormal: return ("Quests · Normal", "Route & finish persistent quests", "scroll.fill")
        case .questEvent:  return ("Quests · Event", "Route & finish event quests", "sparkles")
        case .ascend:      return ("Auto Ascend", "Ascend at recommended SP gain", "arrow.up.circle.fill")
        case .minions:     return ("Auto Minions", "Claim & start idle minions, best first", "person.3.fill")
        case .gear:        return ("Auto Equipment", "Buy best cost/output gear", "shield.lefthalf.filled")
        case .upgrades:    return ("Auto Upgrades", "Buy every affordable upgrade", "arrow.up.square.fill")
        case .craft:       return ("Auto Perm Craft", "Craft affordable permanent items", "hammer.fill")
        case .ads:         return ("Auto Ads", "Silver boxes, AFK money, bonus ads", "gift.fill")
        case .rage:        return ("Auto Rage", "Rage on Megahorde & Soul Bonus", "bolt.fill")
        case .chest:       return ("Chest Hunt", "Auto-play chest hunt, saver logic", "shippingbox.fill")
        case .bonus:       return ("Bonus Stage", "Auto-play bonus stages 2/3", "star.fill")
        case .boss:        return ("Boss Fight", "Auto-fight Victor", "crown.fill")
        case .heights:     return ("Ascending Heights", "Auto-climb platforms", "arrow.up.forward")
        case .grind:       return ("Achievement Grinder", "Nonstop boosts + arrows for count achievements", "trophy.fill")
        case .events:      return ("Event Reactor", "Horde → arrows, Frenzy → boost spam", "bolt.horizontal.fill")
        case .portals:     return ("Portal Cycle", "Next dimension whenever the portal is ready", "circle.hexagongrid.fill")
        case .lounge:      return ("Lounge Auto-Spin", "Spin Slayer Machine/Roulette until chips run out", "die.face.5.fill")
        case .tempCraft:   return ("Megahorde Crafts", "Rage Pill + Soul Bonus on Soul-Bonus hordes", "flask.fill")
        }
    }
}

struct Options: Codable, Equatable {
    var ascendPct = 25
    var shopMins = 3
    var skipBonus = false
    var perfectChest = false
    var rageSoulOnly = false
    var skipMagnet = true
    var tolerance = 12
    var autoCheck = true
    var keepAwake = true
    var stopHours = 0

    init() {}
    /// Tolerates settings saved by older versions (missing keys keep their defaults).
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), o = Options()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        ascendPct = v(.ascendPct, o.ascendPct); shopMins = v(.shopMins, o.shopMins); skipBonus = v(.skipBonus, o.skipBonus)
        perfectChest = v(.perfectChest, o.perfectChest); rageSoulOnly = v(.rageSoulOnly, o.rageSoulOnly); skipMagnet = v(.skipMagnet, o.skipMagnet)
        tolerance = v(.tolerance, o.tolerance); autoCheck = v(.autoCheck, o.autoCheck); keepAwake = v(.keepAwake, o.keepAwake); stopHours = v(.stopHours, o.stopHours)
    }
}

/// User settings (main thread) mirrored into a lock-protected snapshot for the engine thread.
final class Store: ObservableObject {
    static let shared = Store()
    private let d = UserDefaults.standard
    @Published var on: Set<CheatID> { didSet { d.set(on.map(\.rawValue), forKey: "on"); sync() } }
    @Published var opt: Options { didSet { d.set(try? JSONEncoder().encode(opt), forKey: "opt"); sync() } }
    @Published var paused = false { didSet { sync() } }
    private let lock = NSLock()
    private var snap: (Set<CheatID>, Options, Bool) = ([], Options(), false)

    private init() {
        on = Set((d.stringArray(forKey: "on") ?? []).compactMap(CheatID.init))
        opt = (d.data(forKey: "opt")).flatMap { try? JSONDecoder().decode(Options.self, from: $0) } ?? Options()
        sync()
    }
    private func sync() { lock.lock(); snap = (on, opt, paused); lock.unlock() }
    func snapshot() -> (on: Set<CheatID>, opt: Options, paused: Bool) { lock.lock(); defer { lock.unlock() }; return snap }
    func toggle(_ c: CheatID) { if on.contains(c) { on.remove(c) } else { on.insert(c) } }
    func disable(_ c: CheatID) { DispatchQueue.main.async { self.on.remove(c) } }
}

/// Status + log, written from any thread, published on main.
final class Log: ObservableObject {
    static let shared = Log()
    @Published private(set) var lines: [String] = []
    @Published private(set) var status = "Idle"
    @Published private(set) var notes: [CheatID: String] = [:]
    @Published private(set) var gameFound = false
    private let file: FileHandle?
    private let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f }()

    private init() {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ISMod.log")
        if (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) ?? 0 > 2_000_000 { try? FileManager.default.removeItem(at: url) }
        if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
        file = try? FileHandle(forWritingTo: url); file?.seekToEndOfFile()
    }

    func add(_ s: String) {
        let line = "\(fmt.string(from: Date()))  \(s)"
        file?.write((line + "\n").data(using: .utf8)!)
        DispatchQueue.main.async { self.lines.append(line); if self.lines.count > 300 { self.lines.removeFirst(self.lines.count - 300) } }
    }
    private var lastStatus = ""
    func set(_ s: String) {
        guard s != lastStatus else { return }
        lastStatus = s; add("Status: \(s)")
        DispatchQueue.main.async { self.status = s }
    }
    func note(_ c: CheatID, _ s: String?) { DispatchQueue.main.async { if self.notes[c] != s { self.notes[c] = s } } }
    private var lastGame: Bool?
    func game(_ f: Bool) {
        guard f != lastGame else { return }
        lastGame = f; add(f ? "Game window found" : "Game window not found")
        DispatchQueue.main.async { self.gameFound = f }
    }
    func clear() { lines.removeAll() }
}

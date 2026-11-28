import SwiftUI
import AppKit

// MARK: Idle Slayer palette (sampled from the game's own dialogs)

extension Color { init(_ hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) } }

enum P {
    static let sky = Color(0x060519), sky2 = Color(0x16163A)
    static let panel = Color(0x141416), tile = Color(0x1C1C23), tileHi = Color(0x24242D), well = Color(0x0C0C10)
    static let bevelHi = Color(0x2C2C36), bevelLo = Color(0x0A0A0D)
    static let tan = Color(0xD4A174), copper = Color(0x985F33), maroon = Color(0x713538), rose = Color(0xAB8373)
    static let green = Color(0x00A800), greenEdge = Color(0x007E00), red = Color(0xB40000), redEdge = Color(0x870000)
    static let slate = Color(0x2E2D3A), slateEdge = Color(0x1F1E28), ink = Color(0x140C1C)
    static let gold = Color(0xF8C850), text = Color(0xECE8F2), dim = Color(0x9A94A8)
}

private let pop = Animation.spring(response: 0.26, dampingFraction: 0.68)

struct MenuView: View {
    @ObservedObject private var ui = UIState.shared
    @ObservedObject private var store = Store.shared
    @ObservedObject private var log = Log.shared
    private let tabs = ["CHEATS", "LOG", "SETTINGS"]

    var body: some View {
        VStack(spacing: 0) {
            header
            HStack(spacing: 6) {
                ForEach(tabs.indices, id: \.self) { i in
                    Button { withAnimation(pop) { ui.tab = i } } label: { Outlined(tabs[i], 12).frame(maxWidth: .infinity) }
                        .buttonStyle(PixelButton(tone: ui.tab == i ? .green : .slate, height: 30))
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            ZStack {
                switch ui.tab {
                case 0: CheatsTab().transition(.opacity.combined(with: .offset(x: -10)))
                case 1: LogTab().transition(.opacity)
                default: SettingsTab().transition(.opacity.combined(with: .offset(x: 10)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .padding(6)                                   // room for the frame
        .frame(width: 400, height: 600)
        .background(P.panel)
        .overlay(PixelFrame())
        .scaleEffect(ui.shown ? 1 : 0.92)
        .opacity(ui.shown ? 1 : 0)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Slot(icon: "bolt.shield.fill", on: true, size: 36)
            VStack(alignment: .leading, spacing: 5) {
                Outlined("IS MOD MENU", 16)
                HStack(spacing: 6) {
                    Rectangle().fill(dot).frame(width: 6, height: 6)
                    Text(log.status).font(.system(size: 11, weight: .medium)).foregroundColor(P.dim).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button { withAnimation(pop) { store.paused.toggle() } } label: {
                Image(systemName: store.paused ? "play.fill" : "pause.fill").font(.system(size: 10, weight: .heavy))
            }.buttonStyle(PixelButton(tone: store.paused ? .green : .slate, height: 26, width: 30)).help(store.paused ? "Resume all" : "Pause all")
            Button { Main.delegate.hide() } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .heavy))
            }.buttonStyle(PixelButton(tone: .red, height: 26, width: 30)).help("Hide (M)")
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(NightSky())
        .background(DragArea())
    }

    private var dot: Color {
        if store.paused { return .orange }
        if store.on.isEmpty { return P.dim }
        return log.gameFound ? P.green : P.gold
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text("M").font(.px(8)).foregroundColor(P.text).frame(width: 18, height: 18).background(PixelBlock(tone: .slate))
            Text("TOGGLES MENU").font(.px(8)).foregroundColor(P.dim)
            Spacer()
            if !store.on.isEmpty {
                Text("\(store.on.count) ACTIVE").font(.px(8)).foregroundColor(P.tan)
                Button("ALL OFF") { withAnimation(pop) { store.on = [] } }.buttonStyle(PixelButton(tone: .red, height: 20))
            }
        }
        .padding(.horizontal, 14).frame(height: 38)
        .background(P.well)
        .overlay(Rectangle().fill(P.copper).frame(height: 2), alignment: .top)
    }
}

// MARK: Cheats

private struct CheatsTab: View {
    @ObservedObject private var log = Log.shared
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if !log.gameFound { Hint(text: "Idle Slayer not detected. Open the game windowed (16:9).") }
                ForEach(CheatID.groups.indices, id: \.self) { i in
                    let g = CheatID.groups[i]
                    VStack(alignment: .leading, spacing: 6) {
                        SectionTitle(g.0)
                        ForEach(g.1) { CheatRow(id: $0) }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 14)
        }
    }
}

private struct CheatRow: View {
    let id: CheatID
    @ObservedObject private var store = Store.shared
    @ObservedObject private var log = Log.shared
    @State private var hover = false

    var body: some View {
        let on = store.on.contains(id), m = id.meta, note = on ? log.notes[id] : nil
        HStack(spacing: 10) {
            Slot(icon: m.icon, on: on, size: 32)
            VStack(alignment: .leading, spacing: 4) {
                Text(m.title.uppercased()).font(.px(8)).foregroundColor(on ? P.text : Color(0xC9C4D6)).lineLimit(1)
                Text(note ?? m.info).font(.system(size: 10.5)).foregroundColor(note != nil ? P.gold : P.dim).lineLimit(1)
            }
            Spacer(minLength: 6)
            Toggle8(on: on)
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(Bevel(fill: hover ? P.tileHi : P.tile, border: on ? P.copper : nil))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.1)) { hover = h } }
        .onTapGesture { withAnimation(pop) { store.toggle(id) } }
    }
}

// MARK: Log

private struct LogTab: View {
    @ObservedObject private var log = Log.shared
    var body: some View {
        VStack(spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(log.lines.enumerated()), id: \.offset) { i, l in
                            Text(l).font(.system(size: 10.5, design: .monospaced)).foregroundColor(Color(0xB8B2C8)).textSelection(.enabled).id(i)
                        }
                        if log.lines.isEmpty { Text("Nothing yet — enable a cheat.").font(.system(size: 11)).foregroundColor(P.dim) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                .onChange(of: log.lines.count) { n in withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(n - 1, anchor: .bottom) } }
            }
            .background(Bevel(fill: P.well, border: P.bevelHi))
            HStack {
                Button("OPEN LOG FILE") { NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ISMod.log")) }
                Spacer()
                Button("CLEAR") { log.clear() }
            }
            .buttonStyle(PixelButton(tone: .slate, height: 22))
        }
        .padding(.horizontal, 14).padding(.bottom, 12)
    }
}

// MARK: Settings

private struct SettingsTab: View {
    @ObservedObject private var store = Store.shared
    @ObservedObject private var up = Updater.shared
    @State private var tick = false
    @State private var diag = ""
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                Card(title: "UPDATES", icon: "arrow.triangle.2.circlepath") {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("VERSION \(up.current)").font(.px(8)).foregroundColor(P.text)
                            Text(up.status).font(.system(size: 10.5)).foregroundColor(P.dim).lineLimit(2)
                        }
                        Spacer()
                        Button("CHECK") { up.check() }.buttonStyle(PixelButton(tone: .slate, height: 22)).disabled(up.busy)
                    }
                    if up.available {
                        VStack(alignment: .leading, spacing: 8) {
                            if !up.notes.isEmpty { Text(up.notes).font(.system(size: 10.5)).foregroundColor(P.dim).fixedSize(horizontal: false, vertical: true) }
                            Button(action: up.update) { Outlined(up.busy ? "UPDATING…" : "UPDATE TO \(up.latest ?? "")", 12).frame(maxWidth: .infinity) }
                                .buttonStyle(PixelButton(tone: .green, height: 34)).disabled(up.busy)
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(pop, value: up.available)

                Card(title: "PERMISSIONS", icon: "lock.shield.fill") {
                    PermRow(title: "Accessibility", sub: "send keys & clicks", ok: tick ? Perms.accessibility : Perms.accessibility) { Perms.open("Privacy_Accessibility") }
                    PermRow(title: "Screen Recording", sub: "see the game", ok: tick ? Perms.screen : Perms.screen) { Perms.open("Privacy_ScreenCapture") }
                    HStack { Spacer(); Button("RELAUNCH APP") { Perms.relaunch() }.buttonStyle(PixelButton(tone: .slate, height: 22)) }
                }

                Card(title: "TUNING", icon: "slider.horizontal.3") {
                    StepRow(title: "Ascend at SP gain", value: $store.opt.ascendPct, range: 5...300, step: 5, unit: "%")
                    StepRow(title: "Shop runs every", value: $store.opt.shopMins, range: 1...60, step: 1, unit: "m")
                    StepRow(title: "Color tolerance", value: $store.opt.tolerance, range: 0...40, step: 2, unit: "")
                    StepRow(title: "Auto-pause after", value: $store.opt.stopHours, range: 0...48, step: 1, unit: "h")
                    ToggleRow(title: "Keep Mac awake while running", on: $store.opt.keepAwake)
                    ToggleRow(title: "Idle through bonus stages", on: $store.opt.skipBonus)
                    ToggleRow(title: "Perfect chest hunt strategy", on: $store.opt.perfectChest)
                    ToggleRow(title: "Rage only with Soul Bonus", on: $store.opt.rageSoulOnly)
                    ToggleRow(title: "Never buy Vertical Magnet", on: $store.opt.skipMagnet)
                    ToggleRow(title: "Check for updates automatically", on: $store.opt.autoCheck)
                }

                Card(title: "DIAGNOSTICS", icon: "stethoscope") {
                    Text("Snapshot: saves what the engine sees on this screen. Tour: opens every screen the cheats use and snapshots each (~1 min, hands off the mouse).")
                        .font(.system(size: 10.5)).foregroundColor(P.dim).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Text(diag).font(.system(size: 10.5)).foregroundColor(P.gold).lineLimit(1)
                        Spacer()
                        Button("SNAPSHOT") {
                            diag = "Capturing…"
                            DispatchQueue.global().async {
                                let dir = Diagnostics.run(into: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/ISMod Diagnostics"))
                                DispatchQueue.main.async { diag = "Saved to Desktop"; NSWorkspace.shared.activateFileViewerSelecting([dir]) }
                            }
                        }
                        Button("TOUR") { diag = "Touring…"; Main.delegate.hide(); Engine.shared.tourRequest.value = true }
                    }
                    .buttonStyle(PixelButton(tone: .slate, height: 22))
                }

                Card(title: "GAME SETUP", icon: "gamecontroller.fill") {
                    Text("Windowed 16:9 (1280×720 ideal) · English · Jump = ↑ · Boost = → · custom cursor off · portal dialogue off")
                        .font(.system(size: 10.5)).foregroundColor(P.dim).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Spacer()
                        Button("FORGET DIMENSIONS") {
                            UserDefaults.standard.removeObject(forKey: "dimMap"); UserDefaults.standard.removeObject(forKey: "curDim")
                        }.buttonStyle(PixelButton(tone: .slate, height: 22))
                    }
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 14)
        }
        .onReceive(timer) { _ in tick.toggle() }
    }
}

// MARK: Pixel building blocks

/// Copper double frame with rivets, like the game's dialogs.
private struct PixelFrame: View {
    var body: some View {
        ZStack {
            Rectangle().strokeBorder(P.tan, lineWidth: 3)
            Rectangle().strokeBorder(P.copper, lineWidth: 3).padding(3)
            VStack { HStack { Rivet(); Spacer(); Rivet() }; Spacer(); HStack { Rivet(); Spacer(); Rivet() } }
        }
        .allowsHitTesting(false)
    }
}

private struct Rivet: View {
    var body: some View {
        ZStack {
            Rectangle().fill(P.ink).frame(width: 14, height: 14)
            Rectangle().fill(P.maroon).frame(width: 12, height: 12)
            Rectangle().fill(P.rose).frame(width: 6, height: 6)
        }
    }
}

/// Header backdrop: the game's night sky with a few static stars.
private struct NightSky: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [P.sky, P.sky2]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            var seed: UInt64 = 0x51A7E5
            for _ in 0..<26 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let x = CGFloat(seed >> 33 % 1000) / 1000 * size.width, y = CGFloat(seed >> 13 % 1000) / 1000 * size.height
                let s: CGFloat = seed % 5 == 0 ? 2 : 1
                ctx.fill(Path(CGRect(x: x.rounded(), y: y.rounded(), width: s, height: s)), with: .color(.white.opacity(seed % 3 == 0 ? 0.7 : 0.35)))
            }
        }
        .overlay(Rectangle().fill(P.copper.opacity(0.6)).frame(height: 2), alignment: .bottom)
    }
}

/// White pixel text with the game's dark outline.
struct Outlined: View {
    let s: String, size: CGFloat
    init(_ s: String, _ size: CGFloat) { self.s = s; self.size = size }
    var body: some View {
        let t = Text(s).font(.px(size)).lineLimit(1), o: CGFloat = size >= 12 ? 1.5 : 1
        ZStack {
            ForEach(0..<8) { i in
                let a = Double(i) * .pi / 4
                t.foregroundColor(P.ink).offset(x: CGFloat(cos(a)) * o, y: CGFloat(sin(a)) * o)
            }
            t.foregroundColor(.white)
        }
    }
}

enum Tone { case green, red, slate }

/// Solid game-button block: body colour with darker top/bottom bands and an ink outline.
private struct PixelBlock: View {
    let tone: Tone
    var pressed = false
    var body: some View {
        let (body, edge): (Color, Color) = tone == .green ? (P.green, P.greenEdge) : tone == .red ? (P.red, P.redEdge) : (P.slate, P.slateEdge)
        VStack(spacing: 0) { edge.frame(height: 3); body; edge.frame(height: 3) }
            .brightness(pressed ? -0.08 : 0)
            .overlay(Rectangle().strokeBorder(P.ink, lineWidth: 1))
    }
}

struct PixelButton: ButtonStyle {
    var tone: Tone = .slate
    var height: CGFloat = 24
    var width: CGFloat? = nil
    func makeBody(configuration c: Configuration) -> some View {
        Face(c: c, tone: tone, height: height, width: width)
    }
    private struct Face: View {
        let c: ButtonStyleConfiguration, tone: Tone, height: CGFloat, width: CGFloat?
        @Environment(\.isEnabled) private var enabled
        @State private var hover = false
        var body: some View {
            c.label
                .font(.px(8)).foregroundColor(.white)
                .padding(.horizontal, width == nil ? 10 : 0)
                .frame(width: width, height: height)
                .background(PixelBlock(tone: tone, pressed: c.isPressed))
                .brightness(hover && enabled ? 0.06 : 0)
                .opacity(enabled ? 1 : 0.5)
                .offset(y: c.isPressed ? 1 : 0)
                .animation(.easeOut(duration: 0.08), value: c.isPressed)
                .onHover { hover = $0 }
        }
    }
}

/// Inventory-style slot holding an icon (gold when active).
private struct Slot: View {
    let icon: String, on: Bool, size: CGFloat
    var body: some View {
        ZStack {
            Rectangle().fill(P.well)
            Rectangle().strokeBorder(on ? P.tan : P.bevelHi, lineWidth: 2)
            Image(systemName: icon).font(.system(size: size * 0.42, weight: .bold)).foregroundColor(on ? P.gold : Color(0x6E6A7C))
        }
        .frame(width: size, height: size)
    }
}

/// Small ON/OFF block in the game's button colours.
private struct Toggle8: View {
    let on: Bool
    var body: some View {
        Text(on ? "ON" : "OFF").font(.px(8)).foregroundColor(on ? .white : Color(0x8C879C))
            .frame(width: 42, height: 20)
            .background(PixelBlock(tone: on ? .green : .slate))
            .scaleEffect(on ? 1 : 0.96)
    }
}

/// Flat tile with a 1pt pixel bevel (optional coloured border).
private struct Bevel: View {
    let fill: Color
    var border: Color? = nil
    var body: some View {
        ZStack {
            fill
            VStack(spacing: 0) { P.bevelHi.frame(height: 1); Spacer(); P.bevelLo.frame(height: 1) }
            if let border { Rectangle().strokeBorder(border, lineWidth: 1) }
        }
    }
}

private struct SectionTitle: View {
    let s: String
    init(_ s: String) { self.s = s }
    var body: some View {
        HStack(spacing: 8) {
            Text(s.uppercased()).font(.px(8)).foregroundColor(P.tan)
            Rectangle().fill(P.copper.opacity(0.5)).frame(height: 2)
        }
        .padding(.top, 2)
    }
}

private struct Card<Content: View>: View {
    let title: String, icon: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundColor(P.tan)
                Text(title).font(.px(8)).foregroundColor(P.tan)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Bevel(fill: P.tile, border: P.bevelHi))
    }
}

private struct PermRow: View {
    let title: String, sub: String, ok: Bool, fix: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(ok ? P.green : P.red).frame(width: 8, height: 8).overlay(Rectangle().strokeBorder(P.ink, lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(P.text)
                Text(sub).font(.system(size: 10)).foregroundColor(P.dim)
            }
            Spacer()
            if !ok { Button("GRANT", action: fix).buttonStyle(PixelButton(tone: .green, height: 22)) }
        }
    }
}

private struct StepRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>, step: Int, unit: String
    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12)).foregroundColor(P.text)
            Spacer()
            Button { value = max(range.lowerBound, value - step) } label: { Text("-") }.buttonStyle(PixelButton(tone: .slate, height: 20, width: 22))
            Text(value == 0 && unit == "h" ? "NEVER" : "\(value)\(unit)").font(.px(8)).foregroundColor(P.gold).frame(minWidth: 44)
            Button { value = min(range.upperBound, value + step) } label: { Text("+") }.buttonStyle(PixelButton(tone: .slate, height: 20, width: 22))
        }
    }
}

private struct ToggleRow: View {
    let title: String
    @Binding var on: Bool
    var body: some View {
        HStack { Text(title).font(.system(size: 12)).foregroundColor(P.text); Spacer(); Toggle8(on: on) }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(pop) { on.toggle() } }
    }
}

private struct Hint: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(P.gold)
            Text(text).font(.system(size: 11)).foregroundColor(P.text).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(Bevel(fill: Color(0x2A2214), border: P.gold.opacity(0.6)))
    }
}

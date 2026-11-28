import SwiftUI
import AppKit

private let accent = LinearGradient(colors: [Color(red: 0.52, green: 0.32, blue: 1), Color(red: 1, green: 0.3, blue: 0.55)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing)
private let springy = Animation.spring(response: 0.3, dampingFraction: 0.78)

struct MenuView: View {
    @ObservedObject private var ui = UIState.shared
    @ObservedObject private var store = Store.shared
    @ObservedObject private var log = Log.shared
    @Namespace private var ns
    private let tabs = ["Cheats", "Log", "Settings"]

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar.padding(.horizontal, 14).padding(.bottom, 10)
            Divider().opacity(0.3)
            ZStack {
                switch ui.tab {
                case 0: CheatsTab().transition(.opacity.combined(with: .offset(x: -12)))
                case 1: LogTab().transition(.opacity)
                default: SettingsTab().transition(.opacity.combined(with: .offset(x: 12)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().opacity(0.3)
            footer
        }
        .frame(width: 392, height: 580)
        .background(Blur().overlay(Color.black.opacity(0.28)))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.1)))
        .scaleEffect(ui.shown ? 1 : 0.94, anchor: .top)
        .opacity(ui.shown ? 1 : 0)
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(accent)
                Image(systemName: "bolt.shield.fill").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text("IS Mod Menu").font(.system(size: 14, weight: .bold, design: .rounded))
                HStack(spacing: 5) {
                    Circle().fill(dot).frame(width: 6, height: 6)
                    Text(log.status).font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                }
            }
            Spacer()
            RoundButton(icon: store.paused ? "play.fill" : "pause.fill", hint: store.paused ? "Resume all" : "Pause all") { withAnimation(springy) { store.paused.toggle() } }
            RoundButton(icon: "xmark", hint: "Hide (M)") { Main.delegate.hide() }
        }
        .padding(14)
        .background(DragArea())
    }

    private var dot: Color {
        if store.paused { return .orange }
        if store.on.isEmpty { return .gray }
        return log.gameFound ? .green : .yellow
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(tabs.indices, id: \.self) { i in
                Text(tabs[i])
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(ui.tab == i ? .white : .secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 7)
                    .background { if ui.tab == i { Capsule().fill(accent).matchedGeometryEffect(id: "tab", in: ns) } }
                    .contentShape(Capsule())
                    .onTapGesture { withAnimation(springy) { ui.tab = i } }
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.06)))
    }

    private var footer: some View {
        HStack {
            Label("M toggles this menu", systemImage: "keyboard").font(.system(size: 10.5)).foregroundColor(.secondary)
            Spacer()
            if !store.on.isEmpty {
                Text("\(store.on.count) active").font(.system(size: 10.5, weight: .semibold)).foregroundColor(.secondary)
                Button("All off") { withAnimation(springy) { store.on = [] } }.buttonStyle(.plain).font(.system(size: 10.5, weight: .semibold)).foregroundColor(.pink)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
    }
}

// MARK: Cheats

private struct CheatsTab: View {
    @ObservedObject private var log = Log.shared
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if !log.gameFound {
                    Hint(icon: "exclamationmark.triangle.fill", text: "Idle Slayer window not detected. Open the game windowed (16:9).")
                }
                ForEach(CheatID.groups.indices, id: \.self) { i in
                    let g = CheatID.groups[i]
                    VStack(alignment: .leading, spacing: 6) {
                        Text(g.0.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundColor(.secondary).padding(.leading, 4)
                        ForEach(g.1) { CheatRow(id: $0) }
                    }
                }
            }
            .padding(14)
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
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? AnyShapeStyle(accent) : AnyShapeStyle(Color.white.opacity(0.07)))
                Image(systemName: m.icon).font(.system(size: 13, weight: .semibold)).foregroundColor(on ? .white : .secondary)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(m.title).font(.system(size: 12.5, weight: .semibold))
                Text(note ?? m.info).font(.system(size: 10.5)).foregroundColor(note != nil ? Color(red: 1, green: 0.55, blue: 0.75) : .secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            Switch(on: on)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(hover ? 0.085 : 0.045)))
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
        .onTapGesture { withAnimation(springy) { store.toggle(id) } }
    }
}

private struct Switch: View {
    let on: Bool
    var body: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? AnyShapeStyle(accent) : AnyShapeStyle(Color.white.opacity(0.15))).frame(width: 34, height: 20)
            Circle().fill(Color.white).frame(width: 16, height: 16).padding(2).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
        }
    }
}

// MARK: Log

private struct LogTab: View {
    @ObservedObject private var log = Log.shared
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(log.lines.enumerated()), id: \.offset) { i, l in
                            Text(l).font(.system(size: 10.5, design: .monospaced)).foregroundColor(.secondary).textSelection(.enabled).id(i)
                        }
                        if log.lines.isEmpty { Text("Nothing yet — enable a cheat.").font(.system(size: 11)).foregroundColor(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                }
                .onChange(of: log.lines.count) { n in withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(n - 1, anchor: .bottom) } }
            }
            HStack {
                Button("Open log file") { NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ISMod.log")) }
                Spacer()
                Button("Clear") { log.clear() }
            }
            .buttonStyle(.plain).font(.system(size: 11, weight: .semibold)).foregroundColor(.pink)
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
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
                Card(title: "Updates", icon: "arrow.triangle.2.circlepath") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Version \(up.current)").font(.system(size: 12, weight: .semibold))
                            Text(up.status).font(.system(size: 10.5)).foregroundColor(.secondary).lineLimit(2)
                        }
                        Spacer()
                        Button("Check") { up.check() }.buttonStyle(Ghost()).disabled(up.busy)
                    }
                    if up.available {
                        VStack(alignment: .leading, spacing: 8) {
                            if !up.notes.isEmpty { Text(up.notes).font(.system(size: 10.5)).foregroundColor(.secondary) }
                            Button(action: up.update) {
                                Label(up.busy ? "Updating…" : "Update to \(up.latest ?? "")", systemImage: up.busy ? "hourglass" : "arrow.down.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(Pill()).disabled(up.busy)
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(springy, value: up.available)

                Card(title: "Permissions", icon: "lock.shield.fill") {
                    PermRow(title: "Accessibility", sub: "send keys & clicks", ok: tick ? Perms.accessibility : Perms.accessibility) { Perms.open("Privacy_Accessibility") }
                    PermRow(title: "Screen Recording", sub: "see the game", ok: tick ? Perms.screen : Perms.screen) { Perms.open("Privacy_ScreenCapture") }
                    HStack { Spacer(); Button("Relaunch app") { Perms.relaunch() }.buttonStyle(Ghost()) }
                }

                Card(title: "Tuning", icon: "slider.horizontal.3") {
                    StepRow(title: "Ascend at SP gain", value: $store.opt.ascendPct, range: 5...300, step: 5, unit: "%")
                    StepRow(title: "Shop runs every", value: $store.opt.shopMins, range: 1...60, step: 1, unit: " min")
                    StepRow(title: "Color tolerance", value: $store.opt.tolerance, range: 0...40, step: 2, unit: "")
                    ToggleRow(title: "Idle through bonus stages", on: $store.opt.skipBonus)
                    ToggleRow(title: "Perfect chest hunt strategy", on: $store.opt.perfectChest)
                    ToggleRow(title: "Rage only with Soul Bonus", on: $store.opt.rageSoulOnly)
                    ToggleRow(title: "Never buy Vertical Magnet", on: $store.opt.skipMagnet)
                    ToggleRow(title: "Check for updates automatically", on: $store.opt.autoCheck)
                    ToggleRow(title: "Keep Mac awake while running", on: $store.opt.keepAwake)
                    StepRow(title: "Auto-pause after (0 = never)", value: $store.opt.stopHours, range: 0...48, step: 1, unit: " h")
                }

                Card(title: "Diagnostics", icon: "stethoscope") {
                    Text("Open the game screen to check, then save a snapshot of what the engine sees (pixels, colours, text). Send the folder to get coordinates calibrated.")
                        .font(.system(size: 10.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Text(diag).font(.system(size: 10.5)).foregroundColor(.secondary).lineLimit(1)
                        Spacer()
                        Button("Save snapshot") {
                            diag = "Capturing…"
                            DispatchQueue.global().async {
                                let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/ISMod Diagnostics")
                                let dir = Diagnostics.run(into: base)
                                DispatchQueue.main.async { diag = "Saved to Desktop › ISMod Diagnostics"; NSWorkspace.shared.activateFileViewerSelecting([dir]) }
                            }
                        }.buttonStyle(Ghost())
                    }
                    HStack {
                        Text("Tour: opens every screen the cheats use and snapshots each (~1 min, hands off the mouse).")
                            .font(.system(size: 10.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Calibration tour") {
                            diag = "Touring…"; Main.delegate.hide(); Engine.shared.tourRequest.value = true
                        }.buttonStyle(Ghost())
                    }
                }

                Card(title: "Game setup", icon: "gamecontroller.fill") {
                    Text("Windowed 16:9 (1280×720 ideal) · English · Jump = ↑ · Boost = → · custom cursor off · portal dialogue off")
                        .font(.system(size: 10.5)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Spacer()
                        Button("Forget learned dimensions") {
                            UserDefaults.standard.removeObject(forKey: "dimMap"); UserDefaults.standard.removeObject(forKey: "curDim")
                        }.buttonStyle(Ghost())
                    }
                }
            }
            .padding(14)
        }
        .onReceive(timer) { _ in tick.toggle() }
    }
}

// MARK: Building blocks

private struct Card<Content: View>: View {
    let title: String, icon: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(.system(size: 11, weight: .bold)).foregroundColor(.secondary)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
    }
}

private struct PermRow: View {
    let title: String, sub: String, ok: Bool, fix: () -> Void
    var body: some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundColor(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(sub).font(.system(size: 10)).foregroundColor(.secondary)
            }
            Spacer()
            if !ok { Button("Grant", action: fix).buttonStyle(Ghost()) }
        }
    }
}

private struct StepRow: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>, step: Int, unit: String
    var body: some View {
        HStack {
            Text(title).font(.system(size: 12))
            Spacer()
            RoundButton(icon: "minus", hint: "") { value = max(range.lowerBound, value - step) }
            Text("\(value)\(unit)").font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().frame(minWidth: 52)
            RoundButton(icon: "plus", hint: "") { value = min(range.upperBound, value + step) }
        }
    }
}

private struct ToggleRow: View {
    let title: String
    @Binding var on: Bool
    var body: some View {
        HStack { Text(title).font(.system(size: 12)); Spacer(); Switch(on: on) }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(springy) { on.toggle() } }
    }
}

private struct Hint: View {
    let icon: String, text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundColor(.yellow)
            Text(text).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.yellow.opacity(0.1)))
    }
}

private struct RoundButton: View {
    let icon: String, hint: String, action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(hover ? 0.16 : 0.08)))
        }
        .buttonStyle(Press())
        .help(hint)
        .onHover { hover = $0 }
    }
}

private struct Press: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.9 : 1).animation(.easeOut(duration: 0.1), value: c.isPressed)
    }
}

private struct Pill: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 12, weight: .bold)).foregroundColor(.white).padding(.vertical, 9)
            .background(Capsule().fill(accent)).opacity(c.isPressed ? 0.85 : 1).scaleEffect(c.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.1), value: c.isPressed)
    }
}

private struct Ghost: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(c.isPressed ? 0.18 : 0.1)))
            .scaleEffect(c.isPressed ? 0.95 : 1).animation(.easeOut(duration: 0.1), value: c.isPressed)
    }
}

private struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView(); v.material = .hudWindow; v.blendingMode = .behindWindow; v.state = .active; return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

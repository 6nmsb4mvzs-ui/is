import SwiftUI
import AppKit

@main
enum Main {
    static let delegate = AppDelegate()
    static func main() {
        let args = CommandLine.arguments
        if args.count > 2, args[1] == "--make-iconset" { Icon.writeIconset(args[2]); exit(0) }
        if args.count > 2, args[1] == "--snapshot" { snapshot(args[2]); exit(0) }
        if args.count > 2, args[1] == "--tour" {       // calibration tour from Terminal / Remote Control (pause cheats first)
            let e = Engine.shared; var done = false
            DispatchQueue.global().async {
                if e.game.locate() { e.game.activate() }
                msleep(1000); e.front.value = true
                print(e.calibrationTour(into: URL(fileURLWithPath: args[2])).path); done = true
            }
            while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
            exit(0)
        }
        if args.count > 2, args[1] == "--diagnose" {   // headless diagnostic snapshot (used by tests)
            var done = false
            DispatchQueue.global().async { _ = Diagnostics.run(into: URL(fileURLWithPath: args[2])); done = true }
            while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
            exit(0)
        }
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

/// Renders each menu tab to PNG (used by CI to review the UI).
private func snapshot(_ dir: String) {
    _ = NSApplication.shared
    PixelFont.register()
    UIState.shared.shown = true
    Store.shared.on = [.farmCoins, .questTemp, .ascend, .rage]
    Log.shared.note(.questTemp, "→ kill 120 worms (37/120)")
    Log.shared.add("Quest target: kill 120 worms"); Log.shared.add("Silver box collected")
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    if let t = Icon.image(256).tiffRepresentation, let png = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: "\(dir)/icon.png"))
    }
    for t in 0..<3 {
        UIState.shared.tab = t
        let v = NSHostingView(rootView: MenuView())
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)
        w.contentView = v
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/tab\(t).png"))
    }
}

/// Drives the show/hide animation of the menu.
final class UIState: ObservableObject {
    static let shared = UIState()
    @Published var shown = false
    @Published var tab = 0
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: MenuPanel!
    private var hotkey: HotKey!
    private var keyTap: KeyTap!
    private var term: DispatchSourceSignal?
    private let ui = UIState.shared

    func applicationDidFinishLaunching(_ n: Notification) {
        PixelFont.register()
        NSApp.applicationIconImage = Icon.image(512)
        buildMenuBar()
        panel = MenuPanel()
        hotkey = HotKey { [weak self] in self?.toggle() }
        keyTap = KeyTap { [weak self] in self?.toggle() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in self?.frontChanged() }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in self?.syncOverlap() }
        frontChanged()
        signal(SIGTERM, SIG_IGN)   // installer quits us with SIGTERM → exit cleanly (keys released)
        term = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        term?.setEventHandler { NSApp.terminate(nil) }
        term?.resume()
        Perms.request()
        Engine.shared.start()
        Updater.shared.startAuto()
        if CommandLine.arguments.contains("--update") {   // open -a "IS Mod Menu" --args --update
            Updater.shared.check { if Updater.shared.available { Log.shared.add("Updating to \(Updater.shared.latest ?? "?")"); Updater.shared.update() } }
        }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in   // game may appear/move; permission may arrive
            guard let self else { return }
            self.syncOverlap()
            if !self.keyTap.running, Perms.accessibility, self.keyTap.start() { Log.shared.add("M key ready"); self.frontChanged() }
        }
        show()
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return false }
    func applicationWillTerminate(_ n: Notification) { Engine.shared.releaseKeys() }

    private func frontChanged() {
        let app = NSWorkspace.shared.frontmostApplication
        let game = app?.localizedName?.localizedCaseInsensitiveContains("idle slayer") == true
        Engine.shared.front.value = game
        let arm = game || app?.processIdentifier == getpid()
        keyTap.armed = arm
        hotkey.enabled = arm && !keyTap.running   // Carbon fallback only until Accessibility is granted
    }

    func toggle() { ui.shown ? hide() : show() }

    func show() {
        if !panel.isVisible { panel.place(near: Engine.shared.game) }
        panel.orderFrontRegardless()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) { ui.shown = true }
        syncOverlap()
    }

    func hide() {
        withAnimation(.easeIn(duration: 0.16)) { ui.shown = false }
        // Clicks stay paused until the panel is really gone (a click during the fade would hit the menu)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, !self.ui.shown else { return }
            self.panel.orderOut(nil); self.syncOverlap()
        }
    }

    /// Mouse-driven tasks pause only while the menu actually covers the game.
    private func syncOverlap() {
        let g = Engine.shared.game
        guard panel.isVisible else { Engine.shared.menuOpen.value = false; return }
        guard g.found, let h = NSScreen.screens.first?.frame.height else { Engine.shared.menuOpen.value = true; return }
        let game = NSRect(x: g.frame.minX, y: h - g.frame.maxY, width: g.frame.width, height: g.frame.height)
        Engine.shared.menuOpen.value = panel.frame.intersects(game)
    }

    private func buildMenuBar() {
        let main = NSMenu(), item = NSMenuItem(), sub = NSMenu()
        sub.addItem(withTitle: "Show Mod Menu", action: #selector(showMenu), keyEquivalent: "m")
        sub.addItem(.separator())
        sub.addItem(withTitle: "Quit IS Mod Menu", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = sub; main.addItem(item); NSApp.mainMenu = main
    }
    @objc private func showMenu() { show() }
}

final class MenuPanel: NSPanel {
    convenience init() {
        self.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 600), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        contentView = FirstMouseHost(rootView: MenuView())
        setFrameAutosaveName("ISModPanel")
        setContentSize(NSSize(width: 400, height: 600))   // saved frames from older versions had another size
    }
    override var canBecomeKey: Bool { false }   // keyboard keeps going to the game

    func place(near g: Game) {
        guard UserDefaults.standard.string(forKey: "NSWindow Frame ISModPanel") == nil else { return }
        guard let scr = NSScreen.screens.first else { return }
        if g.found {
            let x = min(g.frame.maxX + 12, scr.visibleFrame.maxX - frame.width)
            setFrameTopLeftPoint(NSPoint(x: x, y: scr.frame.height - g.frame.minY))
        } else { center() }
    }
}

final class FirstMouseHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Lets the borderless panel be dragged from the header.
struct DragArea: NSViewRepresentable {
    final class V: NSView {
        override func mouseDown(with e: NSEvent) { window?.performDrag(with: e) }
        override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    }
    func makeNSView(context: Context) -> V { V() }
    func updateNSView(_ v: V, context: Context) {}
}

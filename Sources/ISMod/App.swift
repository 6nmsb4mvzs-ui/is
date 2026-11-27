import SwiftUI
import AppKit

@main
enum Main {
    static let delegate = AppDelegate()
    static func main() {
        let args = CommandLine.arguments
        if args.count > 2, args[1] == "--make-iconset" { Icon.writeIconset(args[2]); exit(0) }
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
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
    private let ui = UIState.shared

    func applicationDidFinishLaunching(_ n: Notification) {
        Capture.scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        NSApp.applicationIconImage = Icon.image(512)
        buildMenuBar()
        panel = MenuPanel()
        hotkey = HotKey { [weak self] in self?.toggle() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in self?.frontChanged() }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in self?.syncOverlap() }
        frontChanged()
        Perms.request()
        Engine.shared.start()
        Updater.shared.startAuto()
        show()
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { show(); return false }
    func applicationWillTerminate(_ n: Notification) { Engine.shared.releaseKeys() }

    private func frontChanged() {
        let app = NSWorkspace.shared.frontmostApplication
        let game = app?.localizedName?.localizedCaseInsensitiveContains("idle slayer") == true
        Engine.shared.front.value = game
        hotkey.enabled = game || app?.processIdentifier == getpid()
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
        Engine.shared.menuOpen.value = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in if self?.ui.shown == false { self?.panel.orderOut(nil) } }
    }

    /// Mouse-driven tasks pause only while the menu actually covers the game.
    private func syncOverlap() {
        let g = Engine.shared.game
        guard ui.shown else { Engine.shared.menuOpen.value = false; return }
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
        self.init(contentRect: NSRect(x: 0, y: 0, width: 392, height: 580), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        contentView = FirstMouseHost(rootView: MenuView())
        setFrameAutosaveName("ISModPanel")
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

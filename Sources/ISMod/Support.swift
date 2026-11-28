import AppKit
import Carbon

// MARK: Updates from GitHub (VERSION file → rebuild from source via install.sh)

final class Updater: ObservableObject {
    static let shared = Updater()
    static let repo = "6nmsb4mvzs-ui/is"
    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0-dev"
    @Published var latest: String?
    @Published var notes = ""
    @Published var status = "Not checked yet"
    @Published var busy = false
    var available: Bool { latest.map { Updater.newer($0, current) } ?? false }
    private var timer: Timer?

    /// Where updates go. A downloaded app opened in place runs from a read-only "translocated" copy,
    /// so then install into Applications instead.
    static var installPath: String {
        let p = Bundle.main.bundlePath
        guard p.contains("/AppTranslocation/") else { return p }
        return FileManager.default.isWritableFile(atPath: "/Applications") ? "/Applications/IS Mod Menu.app"
            : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/IS Mod Menu.app").path
    }

    static func newer(_ a: String, _ b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }, y = b.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        for i in 0..<max(x.count, y.count) { let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0; if l != r { return l > r } }
        return false
    }

    func startAuto() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if Store.shared.opt.autoCheck { self.check() } }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in if Store.shared.opt.autoCheck { self.check() } }
    }

    /// `then` runs on main after a successful check (used by `--update`).
    func check(then: (() -> Void)? = nil) {
        guard !busy else { return }
        status = "Checking…"
        var req = URLRequest(url: URL(string: "https://raw.githubusercontent.com/\(Updater.repo)/main/VERSION?t=\(Int(Date().timeIntervalSince1970))")!)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: req) { d, r, _ in
            DispatchQueue.main.async {
                guard let d, (r as? HTTPURLResponse)?.statusCode == 200, let s = String(data: d, encoding: .utf8) else { self.status = "Couldn't reach GitHub"; return }
                let lines = s.components(separatedBy: "\n")
                self.latest = lines.first?.trimmingCharacters(in: .whitespaces)
                self.notes = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                self.status = self.available ? "Version \(self.latest!) is available" : "Up to date"
                then?()
            }
        }.resume()
    }

    /// Downloads the repo, then hands off to install.sh, which builds, replaces this app and relaunches it.
    func update() {
        guard !busy else { return }
        busy = true; status = "Downloading…"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ismod-update-\(UUID().uuidString)")
        let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/ISMod-update.log")
        URLSession.shared.downloadTask(with: URL(string: "https://codeload.github.com/\(Updater.repo)/tar.gz/refs/heads/main")!) { tmp, r, _ in
            do {
                guard let tmp, (r as? HTTPURLResponse)?.statusCode == 200 else { throw NSError(domain: "ISMod", code: 2, userInfo: [NSLocalizedDescriptionKey: "Download failed"]) }
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let tgz = dir.appendingPathComponent("src.tgz")
                try FileManager.default.moveItem(at: tmp, to: tgz)
                let tar = Process()
                tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
                tar.arguments = ["-xzf", tgz.path, "-C", dir.path, "--strip-components", "1"]
                try tar.run(); tar.waitUntilExit()
                guard tar.terminationStatus == 0 else { throw NSError(domain: "ISMod", code: 3, userInfo: [NSLocalizedDescriptionKey: "Unpack failed"]) }
                FileManager.default.createFile(atPath: logURL.path, contents: nil)
                // Detached (own process group) so it survives this app quitting mid-install.
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/bash")
                p.arguments = ["-c", "set -m; /bin/bash \"$0\" --update --dest \"$1\" >\"$2\" 2>&1 & disown",
                               dir.appendingPathComponent("install.sh").path, Updater.installPath, logURL.path]
                try p.run()
                self.follow(logURL)
            } catch {
                DispatchQueue.main.async { self.busy = false; self.status = error.localizedDescription }
            }
        }.resume()
    }

    /// Mirrors the installer's latest progress line into the UI.
    private func follow(_ url: URL) {
        DispatchQueue.main.async {
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { t in
                guard self.busy else { t.invalidate(); return }
                guard let s = try? String(contentsOf: url) else { return }
                if let err = s.split(separator: "\n").last(where: { $0.hasPrefix("✖") }) {
                    self.busy = false; self.status = String(err.dropFirst(2)); t.invalidate()
                } else if let last = s.split(separator: "\n").last(where: { $0.hasPrefix("▸") }) {
                    self.status = String(last.dropFirst(2))
                }
            }
        }
    }
}

// MARK: Global "M" hotkey (registered only while the game or this app is in front)

final class HotKey {
    private var ref: EventHotKeyRef?
    private let action: () -> Void
    init(_ action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ud in
            guard let ud else { return OSStatus(eventNotHandledErr) }
            Unmanaged<HotKey>.fromOpaque(ud).takeUnretainedValue().action()
            return OSStatus(noErr)
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }
    var enabled = false {
        didSet {
            guard enabled != oldValue else { return }
            if enabled {
                let st = RegisterEventHotKey(UInt32(kVK_ANSI_M), 0, EventHotKeyID(signature: 0x4953_4D44, id: 1), GetApplicationEventTarget(), 0, &ref)
                if st != noErr { Log.shared.add("Hotkey M could not be registered (\(st))") }
            }
            else if let r = ref { UnregisterEventHotKey(r); ref = nil }
        }
    }
}

/// Primary "M" trigger: a keyboard event tap (needs Accessibility). Unlike Carbon hotkeys it also
/// fires while the game, not this app, is in front (macOS 15+/26 swallow plain-key hotkeys then).
final class KeyTap {
    private var tap: CFMachPort?
    private var swallowUp = false
    private let action: () -> Void
    var armed = false
    var running: Bool { tap != nil }
    init(_ action: @escaping () -> Void) { self.action = action }

    @discardableResult func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, e, ud in
            guard let ud else { return Unmanaged.passUnretained(e) }
            let me = Unmanaged<KeyTap>.fromOpaque(ud).takeUnretainedValue()
            return me.handle(type, e)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = t
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    private func handle(_ type: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            return Unmanaged.passUnretained(e)
        }
        guard e.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_ANSI_M) else { return Unmanaged.passUnretained(e) }
        if type == .keyUp, swallowUp { swallowUp = false; return nil }
        guard type == .keyDown, armed, e.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty else { return Unmanaged.passUnretained(e) }
        swallowUp = true
        if e.getIntegerValueField(.keyboardEventAutorepeat) == 0 { DispatchQueue.main.async(execute: action) }
        return nil
    }
}

// MARK: Permissions

enum Perms {
    static var accessibility: Bool { AXIsProcessTrusted() }
    static var screen: Bool { CGPreflightScreenCaptureAccess() }
    static func request() {
        if !accessibility { _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
        if !screen { _ = CGRequestScreenCaptureAccess() }
    }
    static func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
    static func relaunch() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 1; open \"$0\"", Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }
}

// MARK: Icon (drawn in code; install.sh renders it into AppIcon.icns)

enum Icon {
    /// Game-style tile: copper double frame with rivets, night sky, gold emblem.
    static func image(_ s: CGFloat) -> NSImage {
        func c(_ h: UInt32) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
        return NSImage(size: NSSize(width: s, height: s), flipped: false) { r in
            let box = r.insetBy(dx: s * 0.1, dy: s * 0.1), u = (s * 0.04).rounded()
            c(0x140C1C).setFill(); box.insetBy(dx: -max(1, u / 3), dy: -max(1, u / 3)).fill()
            c(0xD4A174).setFill(); box.fill()
            c(0x985F33).setFill(); box.insetBy(dx: u, dy: u).fill()
            let inner = box.insetBy(dx: 2 * u, dy: 2 * u)
            NSGradient(colors: [c(0x16163A), c(0x060519)])?.draw(in: inner, angle: 90)
            for (x, y) in [(box.minX, box.minY), (box.maxX - 3 * u, box.minY), (box.minX, box.maxY - 3 * u), (box.maxX - 3 * u, box.maxY - 3 * u)] {
                c(0x713538).setFill(); NSRect(x: x, y: y, width: 3 * u, height: 3 * u).fill()
                c(0xAB8373).setFill(); NSRect(x: x + u, y: y + u, width: u, height: u).fill()
            }
            for (name, size, color) in [("shield.fill", 0.38, c(0xF8C850)), ("bolt.fill", 0.2, c(0x140C1C))] {   // gold shield, dark bolt
                let cfg = NSImage.SymbolConfiguration(pointSize: s * size, weight: .heavy).applying(.init(paletteColors: [color]))
                guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) else { continue }
                let sz = sym.size
                sym.draw(in: NSRect(x: (s - sz.width) / 2, y: (s - sz.height) / 2, width: sz.width, height: sz.height))
            }
            return true
        }
    }

    static func writeIconset(_ dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = base * scale
                guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
                image(CGFloat(px)).draw(in: NSRect(x: 0, y: 0, width: px, height: px))
                NSGraphicsContext.restoreGraphicsState()
                let name = "icon_\(base)x\(base)\(scale == 2 ? "@2x" : "").png"
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
    }
}

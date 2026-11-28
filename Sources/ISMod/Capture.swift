import AppKit
import ScreenCaptureKit
import CoreMedia
import Vision

struct TextBox {
    let s: String, r: CGRect               // text (lowercased) + rect in reference space
    var mid: CGPoint { CGPoint(x: r.midX, y: r.midY) }
    func has(_ w: String) -> Bool { s.contains(w) }
}

/// One captured frame, locked for fast pixel reads in reference coordinates.
final class Frame {
    let pb: CVPixelBuffer, time: Date
    private let base: UnsafeRawPointer, bpr: Int, w: Int, h: Int
    private let ox: CGFloat, oy: CGFloat, k: CGFloat, pr: CGFloat
    static var tol = 12

    init?(_ pb: CVPixelBuffer, _ g: Game, _ t: Date) {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        guard let b = CVPixelBufferGetBaseAddress(pb) else { CVPixelBufferUnlockBaseAddress(pb, .readOnly); return nil }
        self.pb = pb; time = t; base = UnsafeRawPointer(b)
        bpr = CVPixelBufferGetBytesPerRow(pb); w = CVPixelBufferGetWidth(pb); h = CVPixelBufferGetHeight(pb)
        ox = g.content.minX - g.frame.minX; oy = g.content.minY - g.frame.minY; k = max(0.1, g.k)
        pr = CGFloat(w) / max(1, g.frame.width)
    }
    deinit { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }

    @inline(__always) private func px(_ x: CGFloat, _ y: CGFloat) -> (Int, Int) {
        (Int((ox + (x + 0.5) * k) * pr), Int((oy + (y + 0.5) * k) * pr))
    }
    @inline(__always) func rgb(_ x: CGFloat, _ y: CGFloat) -> UInt32 {
        let (a, b) = px(x, y)
        guard a >= 0, b >= 0, a < w, b < h else { return 0 }
        let o = base + (b * bpr + a * 4)  // BGRA
        return UInt32(o.load(fromByteOffset: 2, as: UInt8.self)) << 16 | UInt32(o.load(fromByteOffset: 1, as: UInt8.self)) << 8 | UInt32(o.load(as: UInt8.self))
    }
    @inline(__always) static func near(_ a: UInt32, _ b: UInt32, _ t: Int) -> Bool {
        abs(Int(a >> 16 & 255) - Int(b >> 16 & 255)) <= t && abs(Int(a >> 8 & 255) - Int(b >> 8 & 255)) <= t && abs(Int(a & 255) - Int(b & 255)) <= t
    }
    func `is`(_ p: CGPoint, _ c: UInt32, _ t: Int = 0) -> Bool { Frame.near(rgb(p.x, p.y), c, max(t, Frame.tol)) }

    /// AutoIt-style PixelSearch: rows from a.y toward b.y, columns from a.x toward b.x.
    func find(_ a: CGPoint, _ b: CGPoint, _ c: UInt32, _ t: Int = 0) -> CGPoint? {
        let tt = max(t, Frame.tol), sy: CGFloat = a.y <= b.y ? 1 : -1, sx: CGFloat = a.x <= b.x ? 1 : -1
        for y in stride(from: a.y, through: b.y, by: sy) {
            for x in stride(from: a.x, through: b.x, by: sx) where Frame.near(rgb(x, y), c, tt) { return CGPoint(x: x, y: y) }
        }
        return nil
    }
    /// Counts sampled pixels in a rect that satisfy `test`.
    func count(_ r: CGRect, step: CGFloat = 4, _ test: (UInt32) -> Bool) -> Int {
        var n = 0
        for y in stride(from: r.minY, to: r.maxY, by: step) { for x in stride(from: r.minX, to: r.maxX, by: step) where test(rgb(x, y)) { n += 1 } }
        return n
    }

    /// On-device OCR (Vision) of a reference-space region.
    /// The crop is copied out first, so no reference to the capture buffer outlives this call
    /// (held buffers would starve ScreenCaptureKit's pool and freeze capture).
    func text(_ r: CGRect = CGRect(x: 0, y: 0, width: 1280, height: 720), fast: Bool = false) -> [TextBox] {
        autoreleasepool { ocr(r, fast) }
    }

    /// Independent copy of a reference-space region (no link to the capture buffer).
    func image(_ r: CGRect) -> (CGImage, CGRect)? {
        let (x0, y0) = px(r.minX, r.minY), (x1, y1) = px(r.maxX, r.maxY)
        let crop = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0).intersection(CGRect(x: 0, y: 0, width: w, height: h))
        let cw = Int(crop.width), ch = Int(crop.height), cx = Int(crop.minX), cy = Int(crop.minY)
        guard cw > 4, ch > 4 else { return nil }
        var data = Data(count: cw * ch * 4)
        data.withUnsafeMutableBytes { d in for row in 0..<ch { memcpy(d.baseAddress! + row * cw * 4, base + (cy + row) * bpr + cx * 4, cw * 4) } }
        guard let prov = CGDataProvider(data: data as CFData),
              let img = CGImage(width: cw, height: ch, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: cw * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                                provider: prov, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return (img, crop)
    }

    /// Debug aid: with `defaults write com.ismod.menu debugDir <folder>`, saves frames the engine acted on.
    func dump(_ tag: String) {
        guard let dir = UserDefaults.standard.string(forKey: "debugDir"), let (img, _) = image(CGRect(x: 0, y: 0, width: 1280, height: 720)),
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: dir).appendingPathComponent("\(tag)-\(Int(time.timeIntervalSince1970 * 1000)).png") as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
    }

    private func ocr(_ r: CGRect, _ fast: Bool) -> [TextBox] {
        guard let (img, crop) = image(r) else { return [] }
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = fast ? .fast : .accurate
        req.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: img, options: [:]).perform([req])
        return (req.results ?? []).compactMap { o in
            guard let s = o.topCandidates(1).first?.string else { return nil }
            let b = o.boundingBox
            let rx = crop.minX + b.minX * crop.width, ry = crop.minY + (1 - b.maxY) * crop.height
            return TextBox(s: s.lowercased(), r: CGRect(x: (rx / pr - ox) / k, y: (ry / pr - oy) / k,
                                                        width: b.width * crop.width / pr / k, height: b.height * crop.height / pr / k))
        }
    }
}

/// Continuous ScreenCaptureKit stream of the game window (GPU-backed, ~30 fps, sRGB).
final class Capture: NSObject, SCStreamOutput, SCStreamDelegate {
    /// Pixels per point of the display showing `r` (1 on regular monitors, 2 on Retina).
    static func scale(for r: CGRect) -> CGFloat {
        var ids = [CGDirectDisplayID](repeating: 0, count: 4), n: UInt32 = 0
        CGGetDisplaysWithRect(r, 4, &ids, &n)
        guard n > 0, let m = CGDisplayCopyDisplayMode(ids[0]), m.width > 0 else { return 2 }
        return max(1, CGFloat(m.pixelWidth) / CGFloat(m.width))
    }
    private let q = DispatchQueue(label: "ismod.capture", qos: .userInteractive)
    private let lock = NSLock()
    private var stream: SCStream?
    private var latest: CVPixelBuffer?, latestTime = Date.distantPast
    private var winID: CGWindowID = 0, size = CGSize.zero, busy = false, live = false
    private(set) var error: String?

    var running: Bool { lock.lock(); defer { lock.unlock() }; return live }

    func ensure(_ g: Game) {
        lock.lock()
        let ok = live && winID == g.windowID && size == g.frame.size
        let start = !ok && !busy
        if start { busy = true }
        lock.unlock()
        guard start else { return }
        let id = g.windowID, sz = g.frame.size
        Task { await restart(id, sz) }
    }

    private func restart(_ id: CGWindowID, _ sz: CGSize) async {
        if let s = stream { try? await s.stopCapture(); stream = nil }
        do {
            let sc = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard let win = sc.windows.first(where: { $0.windowID == id }) else { throw NSError(domain: "ISMod", code: 1, userInfo: [NSLocalizedDescriptionKey: "Game window not capturable"]) }
            let cfg = SCStreamConfiguration()
            let ppp = Capture.scale(for: win.frame)   // native resolution of the screen the game is on
            cfg.width = Int(win.frame.width * ppp); cfg.height = Int(win.frame.height * ppp)
            cfg.scalesToFit = true                   // content always fills the buffer, so mapping stays exact
            cfg.minimumFrameInterval = CMTime(value: 1, timescale: 30)
            cfg.pixelFormat = kCVPixelFormatType_32BGRA
            cfg.colorSpaceName = CGColorSpace.sRGB
            cfg.showsCursor = false
            cfg.queueDepth = 6
            if #available(macOS 14.0, *) { cfg.ignoreShadowsSingleWindow = true }
            let s = SCStream(filter: SCContentFilter(desktopIndependentWindow: win), configuration: cfg, delegate: self)
            try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: q)
            try await s.startCapture()
            stream = s
            mark(true, nil, id, sz)
        } catch {
            mark(false, error.localizedDescription, id, sz)
        }
    }

    private func mark(_ ok: Bool, _ err: String?, _ id: CGWindowID, _ sz: CGSize) {
        lock.lock(); defer { lock.unlock() }
        live = ok; busy = false; error = err
        if ok { winID = id; size = sz }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.lock(); live = false; self.error = error.localizedDescription; lock.unlock()
    }

    func stream(_ s: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sb.isValid,
              let att = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = att.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pb = sb.imageBuffer else { return }
        lock.lock(); latest = pb; latestTime = Date(); lock.unlock()
    }

    /// Latest frame; with `after`, waits (up to `timeout` ms) for a frame captured after that instant.
    func frame(_ g: Game, after: Date? = nil, timeout: Int = 350) -> Frame? {
        let end = Date().addingTimeInterval(Double(timeout) / 1000)
        while true {
            lock.lock(); let pb = latest, t = latestTime; lock.unlock()
            if let pb, after == nil || t > after! || Date() > end { return Frame(pb, g, t) }
            if pb == nil && Date() > end { return nil }
            msleep(8)
        }
    }

    func stop() { lock.lock(); live = false; latest = nil; lock.unlock(); if let s = stream { stream = nil; Task { try? await s.stopCapture() } } }
}

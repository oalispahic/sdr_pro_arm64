import Metal
import QuartzCore
import SwiftUI

/// The spectrum over the waterfall. The trace is drawn on the processor; the waterfall is read by
/// the graphics chip straight from the memory the radio writes it to.
struct Spectrum: NSViewRepresentable {
    @EnvironmentObject var radio: Radio
    var waterfall = true
    func makeNSView(context: Context) -> SpectrumView { SpectrumView(radio, waterfall: waterfall) }
    func updateNSView(_ v: SpectrumView, context: Context) {}
    static func dismantleNSView(_ v: SpectrumView, coordinator: ()) { v.stop() }
}

@MainActor final class SpectrumView: NSView {
    private let radio: Radio
    private let trace = TraceView()
    private var fall: Waterfall?
    private var link: CADisplayLink?
    private var drawn: UInt64 = .max
    private var span: Double, wanted: Double, asked: Double
    private(set) var lo = 0.0, hi = 1.0
    private var pointer: CGPoint?
    private var pressed: CGPoint?, dragging = false, scrolled = 0.0
    private var top: Float = 30

    init(_ radio: Radio, waterfall: Bool) {
        self.radio = radio
        span = radio.r.windowWidth
        wanted = span
        asked = radio.r.span
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = Ink.ink.cg
        addSubview(trace)
        if waterfall, let f = Waterfall(radio.r) {
            fall = f
            addSubview(f)
        }
        setAccessibilityElement(true)
        setAccessibilityLabel("Spectrum")
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    override func viewDidMoveToWindow() {
        stop()
        guard window != nil else { return }
        let l = displayLink(target: self, selector: #selector(frameDue))
        l.add(to: .main, forMode: .common)
        link = l
    }
    func stop() {
        link?.invalidate()
        link = nil
    }

    override func layout() {
        super.layout()
        let h = fall == nil ? bounds.height : max(130, (bounds.height * 0.42).rounded())
        trace.frame = CGRect(x: 0, y: 0, width: bounds.width, height: h)
        fall?.frame = CGRect(x: 0, y: h, width: bounds.width, height: max(1, bounds.height - h))
        drawn = .max
    }

    @objc private func frameDue() {
        guard !radio.finished, bounds.width > 10 else { return }
        let r = radio.r
        if r.span != asked { asked = r.span; wanted = min(asked, r.windowWidth) }  // W and E
        let moving = abs(span - wanted) > wanted * 0.002
        if !moving && r.waterfallWritten == drawn { return }
        span = moving ? span + (wanted - span) * 0.25 : wanted
        drawn = r.waterfallWritten
        if !dragging {  // what is under the pointer stays put while it is being dragged
            let half = r.windowWidth / 2, c = r.windowCentre > 0 ? r.windowCentre : r.freq
            let centre = min(max(r.freq, c - half + span / 2), c + half - span / 2)
            lo = centre - span / 2
            hi = centre + span / 2
        }
        let n = Int(trace.bounds.width * 2)
        var level = [Float](repeating: SDRRadio.nothing, count: n), peak = level
        let peaks = r.peaks
        let ok = r.connected && r.trace(from: lo, to: hi, count: n, level: &level, peaks: &peak)
        if ok {
            let most = max(24, (level.max() ?? 0) + 6)
            top += (most - top) * (most > top ? 0.2 : 0.02)
        }
        trace.scene = .init(lo: lo, hi: hi, top: CGFloat(top), level: ok ? level : [], peak: ok && peaks ? peak : [], freq: r.freq, second: r.dual ? r.dualFreq : nil,
                            passLow: r.passLow, passHigh: r.passHigh, open: r.open, marks: radio.marks, pointer: pointer, compact: fall == nil)
        trace.needsDisplay = true
        fall?.show(lo: lo, hi: hi, top: top)
    }

    // ---- the mouse

    private func hz(_ x: CGFloat) -> Double { lo + (hi - lo) * Double(x / max(1, bounds.width)) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func hitTest(_ p: NSPoint) -> NSView? { super.hitTest(p) == nil ? nil : self }
    override func mouseMoved(with e: NSEvent) { pointer = convert(e.locationInWindow, from: nil); drawn = .max }
    override func mouseExited(with e: NSEvent) { pointer = nil; drawn = .max }
    override func mouseDown(with e: NSEvent) { pressed = convert(e.locationInWindow, from: nil) }
    override func mouseDragged(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        pointer = p
        guard let from = pressed, dragging || abs(p.x - from.x) > 4 else { return }
        dragging = true
        let step = max(radio.r.step, 1), f = (hz(min(max(p.x, 0), bounds.width)) / step).rounded() * step
        if f != radio.r.freq { radio.act { $0.tune(f) } }
        drawn = .max
    }
    override func mouseUp(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if !dragging, pressed != nil { radio.act { $0.tuneNear(self.hz(p.x), reach: 10 * (self.hi - self.lo) / Double(max(1, self.bounds.width))) } }
        dragging = false
        pressed = nil
        drawn = .max
    }
    override func scrollWheel(with e: NSEvent) {
        let d = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 14 : e.scrollingDeltaY
        if e.modifierFlags.contains(.option) || e.modifierFlags.contains(.command) { return zoom(1 + d * 0.08) }
        scrolled += d
        while abs(scrolled) >= 1 {
            let way = scrolled > 0 ? 1 : -1
            scrolled -= Double(way)
            radio.act { $0.step(by: way) }
        }
    }
    override func magnify(with e: NSEvent) { zoom(1 + e.magnification) }
    private func zoom(_ by: Double) {
        wanted = min(max(wanted / max(0.2, by), 6000), radio.r.windowWidth)
        drawn = .max
    }
}

@MainActor final class TraceView: NSView {
    struct Scene {
        var lo = 0.0, hi = 1.0, top: CGFloat = 30, level: [Float] = [], peak: [Float] = [], freq = 0.0, second: Double?
        var passLow = 0.0, passHigh = 0.0, open = false, marks: [SDRMark] = [], pointer: CGPoint?, compact = false
    }
    var scene = Scene()
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    private func text(_ s: String, _ p: CGPoint, _ c: Color, size: CGFloat = 10, weight: NSFont.Weight = .regular, centred: Bool = false, back: Bool = false) {
        let a = NSAttributedString(string: s, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(c)])
        let w = a.size()
        var at = p
        if centred { at.x -= w.width / 2 }
        at.x = min(max(at.x, 3), bounds.width - w.width - 3)
        if back {
            NSColor(Ink.ink.opacity(0.8)).setFill()
            NSBezierPath(roundedRect: CGRect(x: at.x - 4, y: at.y - 2, width: w.width + 8, height: w.height + 4), xRadius: 4, yRadius: 4).fill()
        }
        a.draw(at: at)
    }

    override func draw(_ dirty: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        let s = scene, w = bounds.width, h = bounds.height, foot: CGFloat = 18
        g.setFillColor(Ink.ink.cg)
        g.fill(bounds)
        let floorY = h - foot, head: CGFloat = s.compact ? 6 : 22
        func x(_ f: Double) -> CGFloat { CGFloat((f - s.lo) / (s.hi - s.lo)) * w }
        func y(_ db: CGFloat) -> CGFloat { floorY - min(max((db + 5) / (s.top + 5), 0), 1) * (floorY - head) }

        // Levels and frequencies.
        g.setLineWidth(1)
        g.setStrokeColor(Ink.panel.cg)
        var db: CGFloat = 0
        while db < s.top {
            g.setStrokeColor(Ink.panel.cg)
            g.stroke(CGRect(x: 0, y: y(db).rounded() + 0.5, width: w, height: 0))
            if db > 0 && (!s.compact || Int(db) % 20 == 0) { text("\(Int(db)) dB", CGPoint(x: 4, y: y(db) - 13), Ink.dim.opacity(0.6), size: 9) }
            db += 10
        }
        let raw = (s.hi - s.lo) / Double(max(2, w / 110)), mag = pow(10, floor(log10(raw)))
        let grid = [1, 2, 5, 10].map { $0 * mag }.first { $0 >= raw } ?? raw
        var f = (s.lo / grid).rounded(.up) * grid
        let digits = max(1, min(6, Int((6 - log10(grid)).rounded(.up))))
        while f < s.hi {
            g.setStrokeColor(Ink.panel.cg)  // drawing text changes it
            g.stroke(CGRect(x: x(f).rounded() + 0.5, y: head, width: 0, height: floorY - head))
            text(mhz(f, digits), CGPoint(x: x(f), y: floorY + 3), Ink.dim, centred: true)
            f += grid
        }

        // The slice being heard.
        let a = x(s.passLow), b = max(a + 2, x(s.passHigh))
        g.setFillColor(Ink.amber.opacity(s.open ? 0.2 : 0.1).cg)
        g.fill(CGRect(x: a, y: 0, width: b - a, height: floorY))

        guard !s.level.isEmpty else { return }
        let n = s.level.count
        func line(_ v: [Float], closed: Bool) -> CGPath {
            let p = CGMutablePath()
            var on = false, last: CGFloat = 0
            for i in 0..<n {
                let px = CGFloat(i) / CGFloat(n) * w
                if v[i] <= SDRRadio.nothing {
                    if on && closed { p.addLine(to: CGPoint(x: last, y: floorY)) }
                    on = false
                    continue
                }
                let at = CGPoint(x: px, y: y(CGFloat(v[i])))
                if !on { p.move(to: closed ? CGPoint(x: px, y: floorY) : at) }
                p.addLine(to: at)
                on = true
                last = px
            }
            if on && closed { p.addLine(to: CGPoint(x: last, y: floorY)) }
            return p
        }
        g.saveGState()
        g.addPath(line(s.level, closed: true))
        g.clip()
        let fill = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [Ink.rose.opacity(0.75).cg, Ink.amber.opacity(0.35).cg, Ink.sky.opacity(0.12).cg] as CFArray, locations: [0, 0.45, 1])!
        g.drawLinearGradient(fill, start: CGPoint(x: 0, y: head), end: CGPoint(x: 0, y: floorY), options: [])
        g.restoreGState()
        if !s.peak.isEmpty {
            g.setStrokeColor(Ink.sky.opacity(0.7).cg)
            g.addPath(line(s.peak, closed: false))
            g.strokePath()
        }
        g.setStrokeColor(Ink.amber.cg)
        g.setLineJoin(.round)
        g.addPath(line(s.level, closed: false))
        g.strokePath()

        // Where we listen.
        g.setFillColor(Ink.amber.cg)
        g.fill(CGRect(x: x(s.freq) - 0.5, y: 0, width: 1, height: floorY))
        if let two = s.second {
            g.setFillColor(Ink.sky.cg)
            g.fill(CGRect(x: x(two) - 0.5, y: 0, width: 1, height: floorY))
        }

        // Signals found, and bookmarks. The names give way to each other.
        var taken: [ClosedRange<CGFloat>] = []
        for m in s.marks.sorted(by: { $0.bookmark && !$1.bookmark }) where m.freq > s.lo && m.freq < s.hi {
            let mx = x(m.freq), c = m.bookmark ? Ink.mint : Ink.sky
            g.setFillColor(c.cg)
            g.fill(CGRect(x: mx - 3, y: head - 5, width: 6, height: 3))
            if s.compact { continue }
            let half = CGFloat(m.name.count) * 2.9 + 6, range = (mx - half)...(mx + half)
            if taken.contains(where: { $0.overlaps(range) }) { continue }
            taken.append(range)
            text(m.name, CGPoint(x: mx, y: 3), c, weight: .medium, centred: true)
        }

        if let p = s.pointer {
            g.setFillColor(Ink.text.opacity(0.35).cg)
            g.fill(CGRect(x: p.x, y: 0, width: 1, height: floorY))
            let at = s.lo + (s.hi - s.lo) * Double(p.x / w), i = min(max(Int(p.x / w * CGFloat(n)), 0), n - 1)
            let level = s.level[i] > SDRRadio.nothing ? String(format: "   %.0f dB", s.level[i]) : ""
            text(mhz(at) + " MHz" + level, CGPoint(x: p.x + 60, y: head + 6), Ink.text, size: 11, weight: .medium, centred: true, back: true)
        }
    }
}

@MainActor final class Waterfall: NSView {
    private struct Look {
        var per: Float = 1, scale: Float = 0.03, newest: UInt32 = 0, valid: UInt32 = 0, rows: UInt32 = 0, bins: UInt32 = 0, pad: (UInt32, UInt32) = (0, 0)
        var stops: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) = (.zero, .zero, .zero, .zero, .zero, .zero)
    }
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Look { float per, scale; uint newest, valid, rows, bins, pad0, pad1; float4 stops[6]; };
    vertex float4 corner(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }
    fragment float4 fall(float4 at [[position]], constant Look& l [[buffer(0)]], device const uchar* rows [[buffer(1)]], constant float* start [[buffer(2)]]) {
        const float4 ink = float4(l.stops[0].rgb, 1);
        const uint age = uint(at.y);
        if (age >= l.valid) return ink;
        const uint row = (l.newest + l.rows - age) % l.rows;
        const float a = start[row] + floor(at.x) * l.per;
        if (a < 0 || a + max(l.per, 1.0f) >= float(l.bins)) return ink;
        device const uchar* v = rows + row * l.bins;
        const uint i = uint(a);
        float m = 0;
        if (l.per < 1.5) {
            m = mix(float(v[i]), float(v[i + 1]), a - float(i));
        } else {
            // As for the trace: calm noise, and thin lines kept.
            const uint e = min(l.bins, uint(a + l.per) + 1), group = clamp(uint(l.per / 4), 1u, 16u);
            for (uint g = i; g < e; g += group) {
                float sum = 0;
                const uint to = min(e, g + group);
                for (uint b = g; b < to; ++b) {
                    sum += float(v[b]);
                    if (group > 1) m = max(m, float(v[b]) - 18);
                }
                m = max(m, sum / float(to - g));
            }
        }
        const float p = clamp((m / 2 - 12) * l.scale, 0.0f, 1.0f) * 5;
        const uint k = min(4u, uint(p));
        return float4(mix(l.stops[k].rgb, l.stops[k + 1].rgb, p - float(k)), 1);
    }
    """
    private let radio: SDRRadio
    private let queue: MTLCommandQueue, pipe: MTLRenderPipelineState, rows: MTLBuffer
    private var start: [Float]
    private let metal = CAMetalLayer()
    private var look = Look()

    init?(_ r: SDRRadio) {
        let bytes = r.waterfallBins * r.waterfallRows
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(),
              let mem = d.makeBuffer(bytesNoCopy: UnsafeMutableRawPointer(mutating: r.waterfall), length: bytes, options: .storageModeShared, deallocator: nil)
        else { return nil }
        let p = MTLRenderPipelineDescriptor()
        do {
            let lib = try d.makeLibrary(source: Waterfall.shader, options: nil)
            p.vertexFunction = lib.makeFunction(name: "corner")
            p.fragmentFunction = lib.makeFunction(name: "fall")
            p.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipe = try d.makeRenderPipelineState(descriptor: p)
        } catch {
            NSLog("waterfall: \(error)")
            return nil
        }
        radio = r
        queue = q
        rows = mem
        start = Array(repeating: -1e9, count: r.waterfallRows)
        super.init(frame: .zero)
        metal.device = d
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.framebufferOnly = true
        metal.isOpaque = true
        layer = metal
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(lo: Double, hi: Double, top: Float) {
        let scale = window?.backingScaleFactor ?? 2, size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        guard size.width > 1, size.height > 1 else { return }
        if size != metal.drawableSize { metal.contentsScale = scale; metal.drawableSize = size }
        let pass = MTLRenderPassDescriptor()
        guard let to = metal.nextDrawable() else { return }
        pass.colorAttachments[0].texture = to.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let c = queue.makeCommandBuffer(), let e = c.makeRenderCommandEncoder(descriptor: pass) else { return }
        let n = radio.waterfallRows, bin = radio.windowWidth / Double(radio.waterfallBins), centres = radio.waterfallCentres
        for i in 0..<n { start[i] = centres[i] > 0 ? Float((lo - centres[i] + radio.windowWidth / 2) / bin) : -1e9 }
        let written = radio.waterfallWritten
        look.per = Float((hi - lo) / bin / Double(size.width))
        look.scale = 1 / max(20, top)
        look.newest = UInt32((written &+ UInt64(n) &- 1) % UInt64(n))
        look.valid = UInt32(min(written, UInt64(n - 1)))
        look.rows = UInt32(n)
        look.bins = UInt32(radio.waterfallBins)
        radio.paletteStops.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
            let v = p.bindMemory(to: Float.self)
            withUnsafeMutableBytes(of: &look.stops) { q in
                let s = q.bindMemory(to: SIMD4<Float>.self)
                for i in 0..<6 { s[i] = SIMD4(v[i * 3], v[i * 3 + 1], v[i * 3 + 2], 1) }
            }
        }
        e.setRenderPipelineState(pipe)
        e.setFragmentBytes(&look, length: MemoryLayout<Look>.stride, index: 0)
        e.setFragmentBuffer(rows, offset: 0, index: 1)
        // 4 KB is the most that can go along directly.
        e.setFragmentBytes(start, length: n * 4, index: 2)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        c.present(to)
        c.commit()
    }
}

import SwiftUI

// ---- the map: who is where, where I am, and finding a source (follows draw_map and what it calls)

func doubles(_ d: Data) -> [Double] { d.withUnsafeBytes { Array($0.bindMemory(to: Double.self)) } }

struct MapScreen: View {
    @EnvironmentObject var radio: Radio
    @StateObject private var hand = MapHand()
    var body: some View {
        let r = radio.r
        if !r.mapReady { Nothing(title: "The map is missing", note: "It should be inside the app. Install SDR Pro again to get it back.") } else {
            HStack(spacing: 0) {
                MapCanvas(hand: hand)
                    .overlay(alignment: .bottomTrailing) {
                        VStack(spacing: 6) {
                            MapButton(icon: "plus", name: "Closer (E)") { hand.view?.zoom(by: 1 / 1.6) }
                            MapButton(icon: "minus", name: "Further away (W)") { hand.view?.zoom(by: 1.6) }
                            if r.mapPage != 2 { MapButton(icon: "arrow.up.left.and.arrow.down.right", name: "Show all of it") { hand.view?.fit() } }
                        }
                        .padding(12)
                    }
                Side(width: 330) {
                    switch r.mapPage {
                    case 1: Station()
                    case 2: Where()
                    case 3: TurnRound()
                    case 4: Source()
                    default: Everybody()
                    }
                }
            }
        }
    }
}

@MainActor final class MapHand: ObservableObject { weak var view: MapView? }

private struct MapButton: View {
    let icon: String, name: String, run: () -> Void
    var body: some View {
        Button(action: run) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text).frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(Ink.raised)).overlay(RoundedRectangle(cornerRadius: 8).stroke(Ink.line)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}

private func title(_ s: String, _ ink: Color = Ink.text) -> some View { Text(s).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true) }
private func plain(_ s: String, _ ink: Color = Ink.dim) -> some View { Text(s).font(.system(size: 12)).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true) }

private struct Everybody: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, all = radio.stations
        Picker("", selection: Binding(get: { r.mapEverywhere }, set: { if $0 != r.mapEverywhere { radio.key("a") } })) {
            Text("Every frequency").tag(true)
            Text(mhz(r.freq)).tag(false)
        }
        .pickerStyle(.segmented).labelsHidden().help("A")
        HStack { Act("My places", key: "P") { radio.key("p") }; Act("Find the source", key: "S") { radio.key("s") } }
        if all.isEmpty {
            Card { VStack(alignment: .leading, spacing: 6) { title("Nobody on the map yet"); plain(r.mapHint) } }
        } else {
            VStack(spacing: 2) {
                ForEach(all, id: \.ident) { s in
                    HStack(spacing: 10) {
                        Circle().fill(Color(hex: s.rgb).opacity(s.placed ? 1 : 0)).overlay(Circle().stroke(Color(hex: s.rgb), lineWidth: 1.5)).frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1)
                            Text(s.note).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text(s.tail).font(.system(size: 11)).foregroundStyle(s.live ? Ink.amber : Ink.dim).lineLimit(1)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 7).fill(s.picked ? Ink.raised : Ink.panel)).contentShape(Rectangle())
                    .gesture(TapGesture(count: 2).onEnded { radio.act { $0.pickedStation = s.ident }; radio.press(.enter) })
                    .simultaneousGesture(TapGesture().onEnded { radio.act { $0.pickedStation = s.ident } })
                }
            }
            if !r.pickedStation.isEmpty { HStack { Act("More about it", key: "Enter", on: true) { radio.press(.enter) }; Act("Tune there", key: "T") { radio.key("t") } } }
            plain("A filled dot sent its place or lives in that town. An empty one sent no place.")
        }
    }
}

private struct Station: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        Act("Back to everybody", key: "Esc") { radio.press(.esc) }
        VStack(alignment: .leading, spacing: 3) { title(r.mapTitle, Ink.of(r.mapInk)); plain(r.mapText, Ink.text) }
        Card { Facts(facts: r.mapFacts) }
        HStack {
            Act(r.mapPickedSource ? "Measure again" : "Its messages", key: "Enter", on: true) { radio.press(.enter) }
            Act("Tune there", key: "T") { radio.key("t") }
        }
        plain("The up and down arrows go to the next one.")
    }
}

private struct Where: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        title(r.mapTitle)
        Card { plain(r.mapText, Ink.text) }
        if r.measuring >= 0 { ProgressView(value: Double(r.measuring)).tint(Ink.amber) }
        plain(r.mapNote)
        Act("Look for a street or town", key: "T") { radio.key("t") }
        HStack { Act("Cancel", key: "Esc") { radio.press(.esc) }; Act("It is here", key: "Enter", on: true) { radio.press(.enter) } }
        if r.whereNew { Act("Leave it without a spot", key: "S") { radio.key("s") } }
        if r.whereTurn { Act("Only the strength", key: "M") { radio.key("m") }; plain("From here you turn round and find the direction. The strength alone is quicker.") }
    }
}

private struct TurnRound: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, level = r.turnLevels.map(\.doubleValue)
        title(r.mapTitle, r.turnFound ? Ink.mint : Ink.text)
        if !r.mapText.isEmpty { plain(r.mapText, Ink.text) }
        Canvas { g, size in
            let m = CGPoint(x: size.width / 2, y: size.height / 2), reach = min(size.width, size.height) / 2 - 24
            func at(_ deg: Double, _ d: Double) -> CGPoint { CGPoint(x: m.x + d * sin(deg * .pi / 180), y: m.y - d * cos(deg * .pi / 180)) }
            for ring in [1.0, 0.66, 0.33] { g.stroke(Path(ellipseIn: CGRect(x: m.x - reach * ring, y: m.y - reach * ring, width: reach * ring * 2, height: reach * ring * 2)), with: .color(Ink.line)) }
            for (i, v) in level.enumerated() {
                let deg = Double(i) * 45, now = i == r.turnWay
                if v >= 0 {
                    var p = Path(); p.move(to: m)
                    p.addArc(center: m, radius: reach * (0.12 + 0.88 * v), startAngle: .degrees(deg - 90 - 20), endAngle: .degrees(deg - 90 + 20), clockwise: false)
                    p.closeSubpath()
                    g.fill(p, with: .color(Ink.sky.opacity(0.35 + 0.5 * v)))
                }
                if now { g.stroke(Path { $0.move(to: m); $0.addLine(to: at(deg, reach)) }, with: .color(Ink.amber), style: .init(lineWidth: 3, lineCap: .round)) }
                g.draw(Text(["N", "NE", "E", "SE", "S", "SW", "W", "NW"][i]).font(.system(size: 12, weight: .semibold)).foregroundStyle(now ? Ink.amber : Ink.dim), at: at(deg, reach + 12))
            }
            if r.turnFound { g.stroke(Path { $0.move(to: m); $0.addLine(to: at(r.turnDegrees, reach)) }, with: .color(Ink.mint), style: .init(lineWidth: 4, lineCap: .round)) }
        }
        .frame(height: 300)
        if r.measuring >= 0 { ProgressView(value: Double(r.measuring)).tint(Ink.amber) }
        plain(r.mapNote)
        HStack {
            Act(r.turnFound ? "Keep it" : r.turnDone ? "OK" : "Measure", key: "Enter", on: true) { radio.press(.enter) }
            if !r.turnDone { Act("Next way", key: "N") { radio.key("n") } }
        }
        if r.turnAny { Act("Start again", key: "S") { radio.key("s") } }
        HStack { Act("Keep the strength", key: "M") { radio.key("m") }; Act("Cancel", key: "Esc") { radio.press(.esc) } }
    }
}

private struct Source: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        Act("Back to everybody", key: "Esc") { radio.press(.esc) }
        title(r.mapTitle, Ink.amber)
        if !r.mapText.isEmpty { plain(r.mapText, Ink.text) }
        Card { Facts(facts: r.mapFacts) }
        plain(r.mapNote)
        Act("Take a direction", key: "Enter", on: true) { radio.press(.enter) }
        HStack { Act("Strength here", key: "M") { radio.key("m") }; Act("Remove the last", key: "D") { radio.key("d") } }
    }
}

struct MapCanvas: NSViewRepresentable {
    @EnvironmentObject var radio: Radio
    let hand: MapHand
    func makeNSView(context: Context) -> MapView { let v = MapView(radio); hand.view = v; return v }
    func updateNSView(_ v: MapView, context: Context) { v.follow() }
}

/// The map itself. It follows what the radio wants shown until it is moved by hand.
@MainActor final class MapView: NSView {
    private struct Look: Equatable { var lat = 0.0, lon = 0.0, per = 1.0 }  // per: km to a point
    private let radio: Radio, map = SDRMap()
    private var look = Look(), free = false, key = "", zoom = 0.0, sized = CGSize.zero
    private var image: CGImage?, imageOf = Look(), imageSize = CGSize.zero, drawing = false, asked = Look()
    private var dragged = false, last = CGPoint.zero, fitted = Look()
    private let started = ProcessInfo.processInfo.systemUptime

    init(_ r: Radio) {
        radio = r
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        setAccessibilityLabel("Map")
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // ---- what is shown

    private var picking: Bool { radio.r.mapPage == 2 }
    private func wanted() -> Look {
        let r = radio.r, w = max(100, bounds.width), h = max(100, bounds.height)
        if picking { return Look(lat: r.mapLat, lon: r.mapLon, per: r.mapAcross / w) }
        return Look(lat: r.mapLat, lon: r.mapLon, per: max(r.mapAcross / (w * 0.86), r.mapDown / (h * 0.8)))
    }
    func follow() {
        guard bounds.width > 10 else { return }
        let r = radio.r, want = wanted()
        if r.mapKey != key { key = r.mapKey; free = false; zoom = r.mapZoom }
        if r.mapZoom != zoom {  // W or E
            if free && r.mapZoom > 0 && fitted.per > 0 { look.per = limit(look.per * want.per / fitted.per) } else { free = false }
            zoom = r.mapZoom
            fitted = want
        }
        if picking || !free {
            // Somebody who moves a little doesn't move the whole map.
            let far = hypot((want.lat - look.lat) * 111.19, (want.lon - look.lon) * 111.19 * cos(want.lat * .pi / 180)) / want.per
            if picking || sized != bounds.size || abs(want.per / look.per - 1) > 0.02 || far > 12 { look = want }
            fitted = want
        }
        sized = bounds.size
        needsDisplay = true
        paint()
    }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); follow() }

    private func limit(_ per: Double) -> Double { { let w = Double(max(100, bounds.width)); return min(9000 / w, max(0.25 / w, per)) }() }
    private func place(_ p: CGPoint) -> (lat: Double, lon: Double) {
        (look.lat - (p.y - bounds.midY) * look.per / 111.19, look.lon + (p.x - bounds.midX) * look.per / 111.19 / cos(look.lat * .pi / 180))
    }
    private func point(_ lat: Double, _ lon: Double) -> CGPoint {
        CGPoint(x: bounds.midX + (lon - look.lon) * cos(look.lat * .pi / 180) * 111.19 / look.per, y: bounds.midY - (lat - look.lat) * 111.19 / look.per)
    }
    private func moved() {
        look.lat = min(84, max(-84, look.lat))
        look.lon = min(180, max(-180, look.lon))
        if picking { radio.act { $0.setWhereLat(look.lat, lon: look.lon, km: look.per * bounds.width) } } else { free = true }
        needsDisplay = true
        paint()
    }
    func zoom(by f: Double, at p: CGPoint? = nil) {
        let at = p ?? CGPoint(x: bounds.midX, y: bounds.midY), before = place(at)
        look.per = limit(look.per * f)
        let after = place(at)
        look.lat += before.lat - after.lat
        look.lon += before.lon - after.lon
        moved()
    }
    func fit() { free = false; look = wanted(); fitted = look; needsDisplay = true; paint() }

    // ---- the drawing of the land, made larger than the window so that there is something to drag in

    private func paint() {
        guard bounds.width > 10, !drawing || abs(log(asked.per / look.per)) > 0.7 else { return }
        if let _ = image, abs(imageOf.per / look.per - 1) < 0.001 {
            let c = point(imageOf.lat, imageOf.lon)
            let spareX = (imageSize.width - bounds.width) / 2 - abs(c.x - bounds.midX), spareY = (imageSize.height - bounds.height) / 2 - abs(c.y - bounds.midY)
            if spareX > bounds.width * 0.1 && spareY > bounds.height * 0.1 { return }
        }
        let l = look, size = CGSize(width: (bounds.width * 1.5).rounded(), height: (bounds.height * 1.5).rounded()), scale = window?.backingScaleFactor ?? 2
        let number = map.wanted + 1, map = map
        map.wanted = number
        asked = l
        drawing = true
        Task { [weak self] in
            let made = await Task.detached(priority: .userInitiated) { map.copyLat(l.lat, lon: l.lon, per: l.per, width: size.width, height: size.height, scale: scale, number: number) }.value
            guard let self, map.wanted == number else { return }
            drawing = false
            if let made { image = made; imageOf = l; imageSize = size; needsDisplay = true; paint() }
        }
    }

    override func draw(_ dirty: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        g.setFillColor(Color(hex: 0x080C18).cg)
        g.fill(bounds)
        if let image {
            let c = point(imageOf.lat, imageOf.lon), k = imageOf.per / look.per, w = imageSize.width * k, h = imageSize.height * k
            g.saveGState()
            g.interpolationQuality = abs(k - 1) < 0.001 ? .low : .medium
            g.translateBy(x: (c.x - w / 2), y: c.y + h / 2)
            g.scaleBy(x: 1, y: -1)
            g.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            g.restoreGState()
        }
        over(g)
    }

    // ---- what is on it

    private var taken: [CGRect] = []
    private func write(_ s: String, _ x: CGFloat, _ y: CGFloat, _ ink: Color, size: CGFloat = 12, centred: Bool = false, force: Bool = false) {
        let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: NSColor(ink)]
        let t = s as NSString, wide = t.size(withAttributes: a)
        let box = CGRect(x: centred ? x - wide.width / 2 : x, y: y - wide.height / 2, width: wide.width, height: wide.height).insetBy(dx: -5, dy: -1)
        if !force && taken.contains(where: { $0.intersects(box) }) { return }
        taken.append(box)
        NSColor(Ink.ink).withAlphaComponent(0.8).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        t.draw(at: CGPoint(x: box.minX + 5, y: box.minY + 1), withAttributes: a)
    }
    private func dot(_ g: CGContext, _ p: CGPoint, _ r: CGFloat, _ c: Color) { g.setFillColor(c.cg); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
    private func ring(_ g: CGContext, _ p: CGPoint, _ r: CGFloat, _ w: CGFloat, _ c: Color) { g.setStrokeColor(c.cg); g.setLineWidth(w); g.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }

    private func over(_ g: CGContext) {
        let r = radio.r, page = r.mapPage, now = ProcessInfo.processInfo.systemUptime - started
        taken = []
        g.setLineCap(.round)
        g.setLineJoin(.round)
        for s in r.mapShapes {
            let d = doubles(s.points), c = Color(hex: s.rgb), at = stride(from: 0, to: d.count - 1, by: 2).map { point(d[$0], d[$0 + 1]) }
            if at.count == 1 {
                dot(g, at[0], 9, Ink.ink); dot(g, at[0], 7, c)
                if !s.text.isEmpty { write(s.text, at[0].x + 11, at[0].y, c) }
                continue
            }
            g.addLines(between: at)
            if s.fill > 0 { g.closePath(); g.setFillColor(c.opacity(Double(s.fill)).cg); g.fillPath() }
            if s.line > 0 { g.addLines(between: at); if s.fill > 0 { g.closePath() }; g.setStrokeColor(c.cg); g.setLineWidth(CGFloat(s.line)); g.strokePath() }
        }
        if r.mapHome && page != 2 {
            let me = point(r.homeLat, r.homeLon)
            dot(g, me, 12, Ink.mint.opacity(0.22)); dot(g, me, 6, Ink.ink); dot(g, me, 4.5, Ink.mint)
            write("You", me.x, me.y + 19, Ink.mint, size: 11, centred: true)
        }
        if page == 0 || page == 1 {
            let all = radio.stations.filter(\.placed)
            for s in all {
                let t = doubles(s.track)
                guard t.count >= 4 else { continue }
                g.addLines(between: stride(from: 0, to: t.count - 1, by: 2).map { point(t[$0], t[$0 + 1]) })
                g.setStrokeColor(Color(hex: s.rgb).opacity(s.picked ? 0.9 : 0.5).cg)
                g.setLineWidth(s.picked ? 2 : 1.4)
                g.setLineDash(phase: 0, lengths: [1, 4])
                g.strokePath()
                g.setLineDash(phase: 0, lengths: [])
            }
            // The one picked last, so that it is on top, but its name first, so that it has room.
            for s in all.sorted(by: { !$0.picked && $1.picked }) { symbol(g, s, point(s.lat, s.lon), now) }
            for s in all.sorted(by: { ($0.picked ? 2 : $0.live ? 1 : 0) > ($1.picked ? 2 : $1.live ? 1 : 0) }) {
                let p = point(s.lat, s.lon)
                if bounds.contains(p) { write(s.name, p.x + 14, p.y, s.picked ? Ink.text : Color(hex: s.rgb), force: s.picked) }
            }
        }
        if page == 2 {
            let m = CGPoint(x: bounds.midX, y: bounds.midY)
            for (w, c) in [(5.0, Ink.ink), (2.0, Ink.amber)] {
                g.setStrokeColor(c.cg); g.setLineWidth(w)
                for (dx, dy) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] { g.move(to: CGPoint(x: m.x + dx * 8, y: m.y + dy * 8)); g.addLine(to: CGPoint(x: m.x + dx * 26, y: m.y + dy * 26)) }
                g.strokePath()
            }
            dot(g, m, 2.5, Ink.amber)
        }
        scaleBar(g)
    }

    private static let plane: [(Double, Double)] = [(0, -11), (1.8, -4), (11, 3), (11, 5.4), (1.8, 2.6), (1.4, 8), (4.4, 10.4), (4.4, 12), (0, 10.6), (-4.4, 12), (-4.4, 10.4), (-1.4, 8), (-1.8, 2.6), (-11, 5.4), (-11, 3), (-1.8, -4)]
    private func symbol(_ g: CGContext, _ s: SDRStation, _ p: CGPoint, _ now: Double) {
        guard bounds.insetBy(dx: -30, dy: -30).contains(p) else { return }
        let c = Color(hex: s.rgb)
        if s.fresh { let t = now.truncatingRemainder(dividingBy: 1.4) / 1.4; ring(g, p, 8 + 18 * t, 2, c.opacity(1 - t)) }
        if s.picked { ring(g, p, 15, 2, Ink.text) }
        func shape(_ pts: [(Double, Double)], turn: Double) {
            let a = turn * .pi / 180
let c0 = cos(a), s0 = sin(a)
            g.addLines(between: pts.map { q in
                let x: Double = q.0 * c0 - q.1 * s0, y: Double = q.0 * s0 + q.1 * c0
                return CGPoint(x: p.x + CGFloat(x), y: p.y + CGFloat(y))
            })
            g.closePath()
            g.setFillColor(c.cg); g.setStrokeColor(Ink.ink.cg); g.setLineWidth(2.5)
            g.drawPath(using: .fillStroke)
        }
        switch s.symbol {
        case .aircraft: shape(MapView.plane, turn: s.course)
        case .ship: shape([(0, -11), (4.6, -4), (4.6, 9), (-4.6, 9), (-4.6, -4)], turn: s.course)
        case .balloon:
            g.setStrokeColor(c.cg); g.setLineWidth(1.4); g.move(to: CGPoint(x: p.x, y: p.y + 3)); g.addLine(to: CGPoint(x: p.x, y: p.y + 11)); g.strokePath()
            dot(g, CGPoint(x: p.x, y: p.y - 3), 8, Ink.ink); dot(g, CGPoint(x: p.x, y: p.y - 3), 6.5, c); dot(g, CGPoint(x: p.x, y: p.y + 11), 2, c)
        case .landing: ring(g, p, 10, 1.6, c); ring(g, p, 5.5, 1.6, c); dot(g, p, 2, c)
        case .home:  // only the town is known, so it is a patch and not a spot
            dot(g, p, 13, c.opacity(0.22))
            g.setLineDash(phase: 0, lengths: [3, 4]); ring(g, p, 13, 1.5, c); g.setLineDash(phase: 0, lengths: [])
            dot(g, p, 3, c)
        case .source:
            ring(g, p, 8, 2, c); g.setStrokeColor(c.cg); g.setLineWidth(2)
            for (dx, dy) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] { g.move(to: CGPoint(x: p.x + dx * 5, y: p.y + dy * 5)); g.addLine(to: CGPoint(x: p.x + dx * 12, y: p.y + dy * 12)) }
            g.strokePath()
        default: dot(g, p, 8, Ink.ink); dot(g, p, 6, c)
        }
    }
    private func scaleBar(_ g: CGContext) {
        let most = look.per * 140, ten = pow(10, floor(log10(most))), km = [5.0, 2, 1].map { $0 * ten }.first { $0 <= most } ?? ten, w = km / look.per
        let y = bounds.height - 16
        g.setStrokeColor(Ink.text.cg); g.setLineWidth(1.5)
        g.addLines(between: [CGPoint(x: 14, y: y - 5), CGPoint(x: 14, y: y), CGPoint(x: 14 + w, y: y), CGPoint(x: 14 + w, y: y - 5)])
        g.strokePath()
        let credit = "© OpenStreetMap contributors, GeoNames, Natural Earth" as NSString, small: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor(Ink.dim)]
        credit.draw(at: CGPoint(x: bounds.width - 58 - credit.size(withAttributes: small).width, y: bounds.height - 16), withAttributes: small)
        write(km < 1 ? "\(Int((km * 1000).rounded())) m" : "\(Int(km)) km", 14 + w + 6, y - 4, Ink.text, size: 11, force: true)
    }

    // ---- the hand

    override func mouseDown(with e: NSEvent) { last = convert(e.locationInWindow, from: nil); dragged = false }
    override func mouseDragged(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if !dragged && hypot(p.x - last.x, p.y - last.y) < 3 { return }
        dragged = true
        NSCursor.closedHand.set()
        pan(p.x - last.x, p.y - last.y)
        last = p
    }
    private func pan(_ dx: CGFloat, _ dy: CGFloat) {
        look.lat += dy * look.per / 111.19
        look.lon -= dx * look.per / 111.19 / cos(look.lat * .pi / 180)
        moved()
    }
    override func mouseUp(with e: NSEvent) {
        NSCursor.arrow.set()
        if dragged { return }
        let p = convert(e.locationInWindow, from: nil)
        if picking {
            let at = place(p)
            look.lat = at.lat; look.lon = at.lon
            return moved()
        }
        let near = radio.stations.filter(\.placed).map { ($0, hypot(point($0.lat, $0.lon).x - p.x, point($0.lat, $0.lon).y - p.y)) }.filter { $0.1 < 18 }.min { $0.1 < $1.1 }
        guard let near, radio.r.mapPage < 2 else { if e.clickCount == 2 { zoom(by: 0.5, at: p) }; return }
        if e.clickCount == 2 { if radio.r.mapPage == 0 { radio.press(.enter) } } else {
            // Picking one by hand shows it where it is. The map stays.
            let was = free ? look : Look(lat: look.lat, lon: look.lon, per: look.per)
            radio.act { $0.pickedStation = near.0.ident }
            if radio.r.mapPage == 0 { key = radio.r.mapKey; look = was; free = true; needsDisplay = true; paint() }
        }
    }
    override func scrollWheel(with e: NSEvent) {
        // Two fingers move the map, a wheel zooms it, as in Maps.
        if e.hasPreciseScrollingDeltas && !e.modifierFlags.contains(.command) { pan(e.scrollingDeltaX, e.scrollingDeltaY) }
        else { zoom(by: pow(e.hasPreciseScrollingDeltas ? 1.01 : 1.2, -e.scrollingDeltaY), at: convert(e.locationInWindow, from: nil)) }
    }
    override func magnify(with e: NSEvent) { zoom(by: 1 / (1 + e.magnification), at: convert(e.locationInWindow, from: nil)) }
}

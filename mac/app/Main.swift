import SwiftUI

struct Main: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        HStack(spacing: 0) {
            Sidebar()
            VStack(spacing: 0) {
                Header()
                Divider().overlay(Ink.line)
                Screen()
                Footer()
            }
        }
        .background(Ink.ink)
        .ignoresSafeArea()
        .overlay {
            // The keys behind Tab, as the original draws them.
            if r.covered {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    if let image = r.copyOriginal(6) {
                        Image(decorative: image, scale: 1).resizable().interpolation(.medium).aspectRatio(contentMode: .fit).frame(maxWidth: 960)
                            .clipShape(RoundedRectangle(cornerRadius: 10)).padding(40)
                    }
                }
            }
        }
        .overlay(alignment: .top) { if let b = r.banner { Banner(b: b).padding(.top, 14).padding(.leading, 216) } }
        .overlay(alignment: .bottom) {
            if let t = r.toast {
                Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.text)
                    .padding(.horizontal, 16).frame(height: 34)
                    .background(Capsule().fill(Ink.raised)).overlay(Capsule().stroke(Ink.line))
                    .padding(.bottom, 48).allowsHitTesting(false)
            }
        }
        .overlay { if r.entry != .none && !r.covered { Entry() } }
        .overlay { if let b = r.busy { BusyHours(busy: b) } }
        .overlay {
            if r.quitHold > 0 {
                VStack(spacing: 10) {
                    Text("Keep holding Esc to close").foregroundStyle(Ink.text)
                    ProgressView(value: Double(r.quitHold)).tint(Ink.rose).frame(width: 180)
                }
                .padding(20).background(RoundedRectangle(cornerRadius: 12).fill(Ink.raised))
            }
        }
    }
}

struct Sidebar: View {
    @EnvironmentObject var radio: Radio
    struct Place { let view: SDRView, name: String, icon: String, key: String }
    // In the order of the original's sections behind Tab: listen, map, discover, log, learn. Its Friends need
    // the store of the small computer the original is made for, so they are left out.
    static let places: [[Place]] = [
        [.init(view: .explore, name: "Listen", icon: "waveform", key: "Esc"),
         .init(view: .map, name: "Map", icon: "map", key: "G"),
         .init(view: .saved, name: "Bookmarks", icon: "bookmark", key: "L"),
         .init(view: .scan, name: "Scanner", icon: "arrow.triangle.2.circlepath", key: "Tab S"),
         .init(view: .alerts, name: "Alerts", icon: "bell", key: "Tab A"),
         .init(view: .places, name: "Places", icon: "mappin.and.ellipse", key: "Tab P")],
        [.init(view: .discover, name: "Discover", icon: "dot.radiowaves.left.and.right", key: "D"),
         .init(view: .deep, name: "Deep scan", icon: "scope", key: "Tab D"),
         .init(view: .bands, name: "Bands", icon: "square.stack.3d.up", key: "N"),
         .init(view: .hunt, name: "Finder", icon: "location.viewfinder", key: "Tab F"),
         .init(view: .data, name: "Signal data", icon: "waveform.path.ecg", key: "Tab W"),
         .init(view: .sky, name: "Weather pictures", icon: "cloud.sun", key: "")],
        [.init(view: .log, name: "Log", icon: "waveform.badge.mic", key: "J"),
         .init(view: .past, name: "Past hours", icon: "clock.arrow.circlepath", key: "Tab T"),
         .init(view: .stats, name: "Busy times", icon: "chart.bar", key: "Tab B")],
        [.init(view: .learn, name: "Learn", icon: "graduationcap", key: "H"),
         .init(view: .options, name: "Options", icon: "slider.horizontal.3", key: "O"),
         .init(view: .help, name: "Keys", icon: "keyboard", key: "")],
    ]
    var body: some View {
        let r = radio.r
        VStack(alignment: .leading, spacing: 2) {
            Text("SDR Pro").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Ink.amber).padding(.leading, 10).padding(.top, 40).padding(.bottom, 4)
            Text(r.place).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1).padding(.leading, 10).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(Sidebar.places.enumerated()), id: \.offset) { i, group in
                        if i > 0 { Divider().overlay(Ink.line).padding(.vertical, 5).padding(.horizontal, 10) }
                        ForEach(group, id: \.name) { p in Row(p: p) }
                    }
                }
            }
            .scrollIndicators(.never)
            Receiver()
        }
        .padding(10).frame(width: 216).background(Ink.panel)
    }

    private struct Row: View {
        @EnvironmentObject var radio: Radio
        let p: Place
        var body: some View {
            let r = radio.r
            let here = r.view == p.view || (p.view == .bands && r.view == .about) || (p.view == .scan && r.view == .lists)
            let n = p.view == .log ? r.unread + r.unheard : 0
            Button { radio.act { $0.view = p.view } } label: {
                HStack(spacing: 9) {
                    Image(systemName: p.icon).frame(width: 18).foregroundStyle(here ? Ink.amber : Ink.dim)
                    Text(p.name).foregroundStyle(here ? Ink.text : Ink.dim)
                    Spacer(minLength: 0)
                    if p.view == .deep && r.deepRunning { ProgressView(value: Double(r.deepProgress)).tint(Ink.amber).frame(width: 40) }
                    else if n > 0 { Tag(text: n > 999 ? "999+" : "\(n)", ink: Ink.mint, filled: true) }
                    else if p.view == .log && r.logging { Tag(text: "LOG", ink: Ink.rose, filled: false) }
                    else if !p.key.isEmpty { KeyCap(p.key) }
                }
                .font(.system(size: 13, weight: here ? .semibold : .regular))
                .lineLimit(1).padding(.horizontal, 10).frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(here ? Ink.raised : .clear))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// draw_banner: somebody or something on the alert list is on the air.
struct Banner: View {
    @EnvironmentObject var radio: Radio
    let b: SDRBanner
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.fill").foregroundStyle(Ink.ink).frame(width: 30, height: 30).background(Circle().fill(Ink.amber))
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text(b.who).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text); if !b.freqText.isEmpty { Text(b.freqText).monospacedDigit().foregroundStyle(Ink.amber) } }
                Text(b.text).font(.system(size: 12)).foregroundStyle(Ink.text).lineLimit(2)
            }
            Spacer(minLength: 8)
            if !b.keys.isEmpty { Act(b.keys, key: "Enter", on: true) { radio.press(.enter) } }
            Act("Close", key: "Esc") { radio.act { $0.closeBanner() } }
        }
        .padding(12).frame(width: 560).background(RoundedRectangle(cornerRadius: 12).fill(Ink.panel)).overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.amber))
    }
}

/// What only matters with a dongle on a computer.
struct Receiver: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Circle().fill(r.connected ? Ink.mint : Ink.rose).frame(width: 8, height: 8)
                Text(r.connected ? r.device : "No receiver").lineLimit(2).foregroundStyle(Ink.text)
            }
            .font(.system(size: 11, weight: .medium))
            if !r.gains.isEmpty {
                Picker("Gain", selection: radio.gain) {
                    Text("Automatic").tag(-1000)
                    ForEach(r.gains.map(\.intValue), id: \.self) { Text(String(format: "%.1f dB", Double($0) / 10)).tag($0) }
                }
                Toggle("Short wave input", isOn: radio.shortWave).help("Below 24 MHz, listen on the chip's second input. Works on the RTL-SDR Blog V3 and dongles modified for it. A Blog V4 does this by itself.")
                Toggle("Power the antenna", isOn: $radio.biasTee).help("Sends 4.5 V up the antenna cable for an amplifier. Only with an antenna or amplifier made for it. Always off when the app starts.")
            }
            if r.lost > 0 { Text("\(r.lost) blocks lost on the way").foregroundStyle(Ink.rose) }
        }
        .font(.system(size: 11)).foregroundStyle(Ink.dim).controlSize(.small).toggleStyle(.switch)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10).background(RoundedRectangle(cornerRadius: 9).fill(Ink.ink))
    }
}

struct Header: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Digits().frame(width: 330, height: 54)
                    Text(r.dual ? "MHz, and \(mhz(r.dualFreq)) MHz" : "MHz").foregroundStyle(r.dual ? Ink.sky : Ink.dim)
                        .font(.system(size: 11, weight: .medium)).padding(.leading, 6)
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        SwiftTag(r.kind)
                        Text(r.station).font(.system(size: 20, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                    }
                    Text(r.info).font(.system(size: 12)).foregroundStyle(Ink.dim).lineLimit(1).help(r.info)
                    HStack(spacing: 5) { ForEach(Array(r.chips.enumerated()), id: \.offset) { _, c in SwiftTag(c) } }.frame(height: 18)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 5)
                Meter(snr: r.snr, open: r.open, squelch: r.squelch).frame(width: 180).padding(.top, 8)
            }
            ViewThatFits(in: .horizontal) { Controls(names: true); Controls(names: false) }
            .controlSize(.small)
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
    }
}

/// What shapes the sound. Without the names of the settings when the window is narrow.
private struct Controls: View {
    @EnvironmentObject var radio: Radio
    let names: Bool
    var body: some View {
        let r = radio.r
        HStack(spacing: names ? 8 : 6) {
            Picker("", selection: radio.value({ $0.mode }, { $0.mode = $1 })) { ForEach(Array(r.modes.enumerated()), id: \.offset) { Text($1).tag($0) } }
                .pickerStyle(.segmented).fixedSize().help("Mode (M)")
            Choice("Filter", names, r.widths, radio.value({ $0.width }, { $0.width = $1 }), "A, \(r.widthText)")
            Choice("Step", names, r.steps, radio.value({ $0.stepIndex }, { $0.stepIndex = $1 }), "S")
            Choice("Squelch", names, r.squelches, radio.value({ $0.squelch }, { $0.squelch = $1 }), "Q")
            Choice("Cleaner", names, r.cleaners, radio.value({ $0.cleaner }, { $0.cleaner = $1 }), "C")
            Spacer(minLength: 0)
            Button { radio.act { $0.muted.toggle() } } label: { Image(systemName: r.muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 20).foregroundStyle(r.muted ? Ink.rose : Ink.dim) }
                .buttonStyle(.plain).help("Mute (Space)").accessibilityLabel("Mute")
            Slider(value: Binding(get: { Double(r.volume) }, set: { v in radio.act { $0.volume = Int(v.rounded()) } }), in: 0...10).frame(width: names ? 120 : 50).tint(Ink.amber).help("Volume (V and B)")
            Act(r.recording ? "Stop" : "Record", on: r.recording, ink: Ink.rose) { radio.act { $0.record() } }
            Act("Bookmark") { radio.act { $0.bookmark() } }.help("Save this frequency (K)")
            Act("Dual", on: r.dual, ink: Ink.sky) { radio.act { $0.toggleDual() } }.help("Two frequencies at once (U U)")
            Act("Log", on: r.logging, ink: Ink.rose) { radio.press(.tab); radio.key("x") }.help("Keep what is said and sent here (Tab X)")
        }
    }
}

private func SwiftTag(_ c: SDRChip) -> Tag { Tag(text: c.text, ink: Ink.of(c.ink), filled: c.filled) }

struct Choice: View {
    let name: String, shown: Bool, options: [String], pick: Binding<Int>, key: String, detail: String
    init(_ name: String, _ shown: Bool, _ options: [String], _ pick: Binding<Int>, _ key: String, detail: String = "") {
        self.name = name
        self.shown = shown
        self.options = options
        self.pick = pick
        self.key = key
        self.detail = detail
    }
    var body: some View {
        Menu {
            Picker(name, selection: pick) { ForEach(Array(options.enumerated()), id: \.offset) { Text($1).tag($0) } }.pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 5) {
                if shown { Text(name).foregroundStyle(Ink.dim) }
                Text(options.indices.contains(pick.wrappedValue) ? (shown || options[pick.wrappedValue] != "Off" ? options[pick.wrappedValue] : "\(name) off") : "").foregroundStyle(Ink.text)
                if !detail.isEmpty { Text(detail).foregroundStyle(Ink.dim) }
            }
            .font(.system(size: 12)).lineLimit(1).fixedSize()
            .padding(.horizontal, 9).frame(height: 28).background(RoundedRectangle(cornerRadius: 7).fill(Ink.raised)).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().help("\(name) (\(key))")
    }
}

struct Meter: View {
    let snr: Float, open: Bool, squelch: Int
    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(open ? "Signal" : "Quiet").font(.system(size: 11)).foregroundStyle(Ink.dim)
                Spacer()
                Text(String(format: "%.0f", snr)).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(snr > 8 ? Ink.amber : Ink.dim)
                Text("dB").font(.system(size: 11)).foregroundStyle(Ink.dim)
            }
            Canvas { g, size in
                let n = 30, w = (size.width + 2) / CGFloat(n)
                for i in 0..<n {
                    let lit = Float(i) * 2 < snr && snr > 0.5
                    let c = i < 8 ? Ink.sky : i < 20 ? Ink.mint : i < 26 ? Ink.amber : Ink.rose
                    g.fill(Path(roundedRect: CGRect(x: CGFloat(i) * w, y: 0, width: w - 2, height: size.height), cornerRadius: 1.5), with: .color(lit ? c : Ink.raised))
                }
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Signal \(Int(snr)) decibels")
    }
}

/// The frequency. Scroll over a digit, or click its upper or lower half, to change that digit.
struct Digits: NSViewRepresentable {
    @EnvironmentObject var radio: Radio
    func makeNSView(context: Context) -> DigitsView { DigitsView(radio) }
    func updateNSView(_ v: DigitsView, context: Context) { v.freq = radio.r.freq }
}

@MainActor final class DigitsView: NSView {
    private let radio: Radio
    var freq = 0.0 { didSet { if freq != oldValue { needsDisplay = true } } }
    private var over: Int? { didSet { if over != oldValue { needsDisplay = true } } }
    private var scrolled = 0.0
    private let font = NSFont.monospacedDigitSystemFont(ofSize: 46, weight: .light)
    init(_ r: Radio) {
        radio = r
        super.init(frame: .zero)
        toolTip = "Scroll over a digit to change it, or type a frequency"
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Each digit's place and what one step of it is worth in Hz.
    private func places() -> [(ch: String, x: CGFloat, w: CGFloat, worth: Double?)] {
        let wide = ("0" as NSString).size(withAttributes: [.font: font]).width, dot = wide * 0.45
        let s = String(format: "%010d", Int(freq.rounded()))
        var out: [(String, CGFloat, CGFloat, Double?)] = [], x: CGFloat = 4, leading = true
        for (i, c) in s.enumerated() {
            if i == 4 || i == 7 { out.append((i == 4 ? "." : "", x, dot, nil)); x += dot }
            if c != "0" || i == 3 { leading = false }
            if leading { continue }
            out.append((String(c), x, wide, pow(10, Double(9 - i))))
            x += wide
        }
        return out
    }
    override func draw(_ dirty: NSRect) {
        for (i, p) in places().enumerated() {
            let small = p.worth.map { $0 < 1000 } ?? false
            let c = over == i ? Ink.amber : small ? Ink.dim : Ink.text
            (p.ch as NSString).draw(at: CGPoint(x: p.x, y: -1), withAttributes: [.font: font, .foregroundColor: NSColor(c)])
            if over == i {
                NSColor(Ink.amber).setFill()
                CGRect(x: p.x + 3, y: bounds.height - 2, width: p.w - 6, height: 2).fill()
            }
        }
    }
    private func at(_ e: NSEvent) -> Int? {
        let x = convert(e.locationInWindow, from: nil).x
        return places().firstIndex { $0.worth != nil && x >= $0.x && x < $0.x + $0.w }
    }
    private func turn(_ i: Int, _ way: Double) {
        guard let worth = places()[i].worth else { return }
        let f = freq + way * worth
        if f >= radio.r.reachLow && f <= radio.r.reachHigh { radio.act { $0.tune(f) } }
    }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseMoved(with e: NSEvent) { over = at(e) }
    override func mouseExited(with e: NSEvent) { over = nil }
    override func mouseDown(with e: NSEvent) { if let i = at(e) { turn(i, convert(e.locationInWindow, from: nil).y < bounds.midY ? 1 : -1) } }
    override func scrollWheel(with e: NSEvent) {
        guard let i = at(e) else { return }
        scrolled += e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / 14 : e.scrollingDeltaY
        while abs(scrolled) >= 1 {
            let way = scrolled > 0 ? 1.0 : -1.0
            scrolled -= way
            turn(i, way)
        }
    }
}

struct Footer: View {
    @EnvironmentObject var radio: Radio
    private var hints: [(String, String)] {
        let r = radio.r
        switch r.view {
        case .explore: return [("← →", "Tune"), ("↑ ↓", "Seek"), ("0-9", "Go to a frequency"), ("Enter", "Identify"), ("Y", "View"), ("W E", "Zoom"), ("G", "Map"), ("H", "Learn"), ("Tab", "Keys")]
        case .discover: return [("↑ ↓", "Pick"), ("Enter", "Listen"), ("← →", "Next band"), ("M", "Watch"), ("S", "Sort"), ("R", "Again"), ("W", "Everything"), ("B", "Busy hours"), ("K", "Bookmark")]
        case .bands, .about: return [("↑ ↓", "Pick"), ("I", "About"), ("Enter", "Sweep"), ("T", "Tune there"), ("W", "Weather pictures")]
        case .saved: return r.history ? [("↑ ↓", "Pick"), ("Enter", "Listen"), ("K", "Save"), ("B", "Busy hours"), ("← →", "Lists")]
            : [("← →", "Lists"), ("T", "Label"), ("A", "Alert"), ("M", r.scanningBookmarks ? "Stop" : "Scan"), ("R", "Name"), ("D D", "Delete"), ("S", "Skip"), ("P", "First"), ("W", "What to scan"), ("G", "Places")]
        case .log:
            if r.playingClip != 0 { return [("Enter", "Stop"), ("Tab C", "Cleaner"), ("V", "Quieter"), ("B", "Louder"), ("Esc", "Back")] }
            switch r.logList {
            case 2: return [("Enter", "Open"), ("← →", "By time"), ("T", "Tune"), ("D D", "Delete"), ("A", "This one"), ("Esc", "Back")]
            case 1: return [("Enter", "Read"), ("T", "Tune"), ("D", "Delete"), ("A", r.logHere ? "All" : "This one"), ("← →", "Recordings"), ("Esc", "Back")]
            default: return [("Enter", "Play"), ("P", "Play new"), ("T", "Tune"), ("D", "Delete"), ("A", r.logHere ? "All" : "This one"), ("← →", "Messages"), ("Esc", "Back")]
            }
        case .data: return [("← →", "Change view")]
        case .hunt: return [("← →", "Tune"), ("Enter", "New best"), ("T", "Beeps or sound"), ("S", "On the map"), ("Esc", "Back")]
        case .sky: return [("← →", "Another satellite"), ("S", "Save")]
        case .options: return [("↑ ↓", "Choose"), ("← →", "Change"), ("Esc", "Back")]
        case .help: return [("← →", "Page"), ("Esc", "Learn")]
        case .map:
            switch r.mapPage {
            case 1: return [("↑ ↓", "Next one"), ("Enter", "Messages"), ("T", "Tune"), ("W E", "Zoom"), ("Esc", "Back")]
            case 2: return [("← → ↑ ↓", "Move"), ("Enter", "It is here"), ("T", "Street or town"), ("W E", "Zoom"), ("Esc", "Cancel")]
            case 3: return [("Enter", "Measure"), ("N", "Next way"), ("S", "Start again"), ("M", "Only the strength"), ("Esc", "Cancel")]
            case 4: return [("Enter", "Direction"), ("M", "Strength here"), ("D", "Remove the last"), ("W E", "Zoom"), ("Esc", "Back")]
            default: return [("↑ ↓", "Pick"), ("Enter", "More"), ("W E", "Zoom"), ("A", "All or this frequency"), ("P", "Places"), ("S", "Find the source"), ("T", "Tune"), ("", "Drag to move, scroll to zoom")]
            }
        case .scan: return [("M", r.scanOn ? "Stop" : "Start"), ("Enter", r.scanStopped ? "Go on" : "Stay"), ("→", "Next"), ("S", "Leave out"), ("W", "What to scan"), ("A", "Alerts"), ("L", "Bookmarks"), ("V B", "Volume")]
        case .lists: return r.listEdited != nil ? [("↑ ↓", "Pick"), ("Enter", "In or out"), ("S", "Scan it"), ("Esc", "Done")] : [("↑ ↓", "Pick"), ("Enter", "Scan it"), ("N", "New"), ("E", "Change"), ("R", "Name"), ("D D", "Delete"), ("Esc", "Back")]
        case .alerts: return [("← →", "Lists"), ("↑ ↓", "Pick"), ("Enter", r.alertsTab == 0 ? "On or off" : r.alertsTab == 1 ? "On my list" : "Go there"), ("N", "New"), ("B", "Sound"), ("Esc", "Back")]
        case .deep:
            switch r.deepPage {
            case 0: return [("↑ ↓", "Pick"), ("← →", "Change"), ("S", "Start"), ("Esc", "Back")]
            case 1: return [("↑ ↓", "Pick"), ("Enter", "Tick"), ("← →", "Bands or bookmarks"), ("Esc", "Done")]
            case 2: return [("Enter", r.deepPaused ? "Go on" : "Wait"), ("R", "Found so far"), ("S S", "Stop"), ("Esc", "In the background")]
            default: return [("↑ ↓", "Pick"), ("← →", "Kinds"), ("Enter", "Listen"), ("K", "Bookmark"), ("S", "Skip"), ("A", "Bookmark all"), ("Esc", "Back")]
            }
        case .past: return [("← →", "Frequency"), ("↑ ↓", "Time"), ("W E", "Shorter or longer"), ("Enter", "Tune there"), ("Esc", "Back"), ("", "Click for a moment, scroll to go back in time")]
        case .stats: return [("← →", "Page"), ("↑ ↓", "Pick"), ("Enter", "Listen there"), ("Esc", "Back")]
        case .places: return [("↑ ↓", "Pick"), ("Enter", "Go there"), ("N", "New"), ("R", "Name"), ("M", "On the map"), ("D D", "Delete"), ("Esc", "Back")]
        default: return [("Tab", "Keys"), ("Esc", "Back"), ("", "This screen is drawn as on the handheld. Its keys are shown at the bottom of it.")]
        }
    }
    var body: some View {
        HStack(spacing: 14) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, h in
                HStack(spacing: 5) { if !h.0.isEmpty { KeyCap(h.0) }; Text(h.1).font(.system(size: 11)).foregroundStyle(Ink.dim) }
            }
            Spacer()
        }
        .lineLimit(1).padding(.horizontal, 16).frame(height: 30).background(Ink.panel)
    }
}

/// Typing a frequency or a name. The keys go to the radio, as everywhere.
struct Entry: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { radio.press(.esc) }
            VStack(alignment: .leading, spacing: 14) {
                Text(r.entryTitle).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                if r.entry == .who {
                    Picker("", selection: Binding(get: { min(1, r.whoKind) }, set: { v in radio.act { $0.whoKind = v } })) { Text("Talkgroup").tag(0); Text("Radio").tag(1) }
                        .pickerStyle(.segmented).labelsHidden().disabled(r.whoKind == 2).help("Tab")
                }
                if ![.pair, .labels, .placeCopy, .placeFar].contains(r.entry) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(r.entryText).foregroundStyle(Ink.amber)
                        Rectangle().fill(Ink.amber).frame(width: 2, height: 28)
                        if r.entryText.isEmpty && r.entry != .frequency { Text(r.entryHint).foregroundStyle(Ink.line) }
                        Spacer()
                        if r.entry == .frequency { Text("MHz").font(.system(size: 14)).foregroundStyle(Ink.dim) }
                    }
                    .font(.system(size: r.entry == .frequency ? 34 : 24, weight: .light)).monospacedDigit()
                    .padding(12).background(RoundedRectangle(cornerRadius: 8).fill(Ink.ink))
                }
                if !r.entryRows.isEmpty { Choices(rows: r.entryRows) }
                if !r.entryNote.isEmpty { Text(r.entryNote).font(.system(size: 12)).foregroundStyle(Ink.dim) }
                if r.entry == .frequency { Text(r.entryHint).font(.system(size: 11)).foregroundStyle(Ink.dim) }
                HStack {
                    Spacer()
                    if r.entry == .labels {
                        Act("New", key: "N") { radio.key("n") }
                        Act("Rename", key: "R") { radio.key("r") }
                        Act("Delete label", key: "D D") { radio.key("d") }
                    }
                    Act(r.entry == .labels ? "Done" : "Cancel", key: "Esc", on: r.entry == .labels) { radio.press(.esc) }
                    if r.entry == .pair { Act("Just this one", key: "1") { radio.key("1") } }
                    if r.entry == .name { Act("Save, then labels", key: "Tab") { radio.press(.tab) } }
                    if ![.labels, .placeCopy, .placeFar].contains(r.entry) { Act(r.entry == .pair ? "Both" : r.entry == .frequency ? "Go" : r.entry == .name ? "Save" : "OK", key: "Enter", on: true) { radio.press(.enter) } }
                }
            }
            .padding(20).frame(width: 480).background(RoundedRectangle(cornerRadius: 14).fill(Ink.panel)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Ink.line))
        }
    }
}

/// Towns that begin with what was typed, labels to tick, or two ways to go on.
private struct Choices: View {
    @EnvironmentObject var radio: Radio
    let rows: [SDRRow]
    var body: some View {
        let r = radio.r, labels = r.entry == .labels, two = r.entry == .placeCopy || r.entry == .placeFar
        ScrollView {
            VStack(spacing: 3) {
                ForEach(rows, id: \.row) { i in
                    Button {
                        if two { return radio.key("\(i.row + 1)") }
                        radio.act { $0.pickedEntryRow = i.row }
                        radio.press(.enter)
                    } label: {
                        HStack(spacing: 10) {
                            if two { KeyCap("\(i.row + 1)") }
                            if labels { Image(systemName: i.ticked < 0 ? "plus" : i.ticked > 0 ? "checkmark.square.fill" : "square").foregroundStyle(i.ticked < 0 ? Ink.amber : Color(hex: i.rgb)).frame(width: 16) }
                            else if i.rgb != 0 { Circle().fill(Color(hex: i.rgb)).frame(width: 7, height: 7) }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(i.name).font(.system(size: 13, weight: .medium)).foregroundStyle(i.faint ? Ink.dim : Ink.text)
                                if !i.note.isEmpty { Text(i.note).font(.system(size: 11)).foregroundStyle(Ink.dim) }
                                if two { Text(i.tail).font(.system(size: 11)).foregroundStyle(Ink.dim) }
                            }
                            Spacer(minLength: 4)
                            if !two { Text(i.tail).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1) }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7).fill(i.row == r.pickedEntryRow || two ? Ink.raised : .clear)).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: min(320, CGFloat(rows.count) * (two ? 48 : 34)))
    }
}

struct BusyHours: View {
    @EnvironmentObject var radio: Radio
    let busy: SDRBusy
    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { radio.act { $0.closeBusy() } }
            VStack(alignment: .leading, spacing: 12) {
                Text(busy.name).font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
                Text(busy.freqText + ", hour by hour").font(.system(size: 12)).foregroundStyle(Ink.dim)
                let most = max(0.05, busy.share.map(\.doubleValue).max() ?? 0)
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0..<24, id: \.self) { h in
                        let seen = busy.looks[h].intValue > 0, share = busy.share[h].doubleValue
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 2).fill(h == busy.hour ? Ink.amber : Ink.sky).frame(height: seen ? max(2, 130 * share / most) : 0).frame(height: 130, alignment: .bottom)
                            Text(h % 6 == 0 ? "\(h)" : " ").font(.system(size: 9)).fixedSize().foregroundStyle(Ink.dim).frame(width: 14)
                        }
                        .help(seen ? String(format: "%02d:00, on the air %.0f%% of the time", h, share * 100) : String(format: "%02d:00, not seen yet", h))
                    }
                }
                Text(busy.summary).font(.system(size: 12)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                HStack { Spacer(); Act("Close", key: "Esc") { radio.act { $0.closeBusy() } } }
            }
            .padding(20).frame(width: 500).background(RoundedRectangle(cornerRadius: 14).fill(Ink.panel)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Ink.line))
        }
    }
}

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
        .overlay(alignment: .bottom) {
            if let t = r.toast {
                Text(t).font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.text)
                    .padding(.horizontal, 16).frame(height: 34)
                    .background(Capsule().fill(Ink.raised)).overlay(Capsule().stroke(Ink.line))
                    .padding(.bottom, 48).allowsHitTesting(false)
            }
        }
        .overlay { if r.entry != .none { Entry() } }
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
    private struct Place { let view: SDRView, name: String, icon: String, key: String }
    private let places: [Place] = [
        .init(view: .explore, name: "Listen", icon: "waveform", key: "Esc"),
        .init(view: .discover, name: "Discover", icon: "dot.radiowaves.left.and.right", key: "D"),
        .init(view: .bands, name: "Bands", icon: "square.stack.3d.up", key: "N"),
        .init(view: .saved, name: "Bookmarks", icon: "bookmark", key: "L"),
        .init(view: .messages, name: "Messages", icon: "text.bubble", key: "J"),
        .init(view: .log, name: "Transmissions", icon: "waveform.badge.mic", key: "X"),
        .init(view: .data, name: "Signal data", icon: "waveform.path.ecg", key: "Y"),
        .init(view: .hunt, name: "Finder", icon: "location.viewfinder", key: "I"),
        .init(view: .sky, name: "Weather pictures", icon: "cloud.sun", key: ""),
        .init(view: .options, name: "Options", icon: "slider.horizontal.3", key: "O"),
        .init(view: .help, name: "Help", icon: "questionmark.circle", key: "H"),
    ]
    var body: some View {
        let r = radio.r
        VStack(alignment: .leading, spacing: 2) {
            Text("SDR Pro").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(Ink.amber).padding(.leading, 10).padding(.top, 40).padding(.bottom, 12)
            ForEach(places, id: \.name) { p in
                let here = r.view == p.view || (p.view == .bands && r.view == .about)
                Button { radio.act { $0.view = p.view } } label: {
                    HStack(spacing: 9) {
                        Image(systemName: p.icon).frame(width: 18).foregroundStyle(here ? Ink.amber : Ink.dim)
                        Text(p.name).foregroundStyle(here ? Ink.text : Ink.dim)
                        Spacer(minLength: 0)
                        let n = p.view == .messages ? r.unread : p.view == .log ? r.unheard : 0
                        if n > 0 { Tag(text: n > 999 ? "999+" : "\(n)", ink: Ink.mint, filled: true) } else if !p.key.isEmpty { KeyCap(p.key) }
                    }
                    .font(.system(size: 13, weight: here ? .semibold : .regular))
                    .lineLimit(1).padding(.horizontal, 10).frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(here ? Ink.raised : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Receiver()
        }
        .padding(10).frame(width: 216).background(Ink.panel)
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
                    Text(r.station).font(.system(size: 20, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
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
        HStack(spacing: 8) {
            Picker("", selection: radio.value({ $0.mode }, { $0.mode = $1 })) { ForEach(Array(r.modes.enumerated()), id: \.offset) { Text($1).tag($0) } }
                .pickerStyle(.segmented).fixedSize().help("Mode (M)")
            Choice("Filter", names, r.widths, radio.value({ $0.width }, { $0.width = $1 }), "A, \(r.widthText)")
            Choice("Step", names, r.steps, radio.value({ $0.stepIndex }, { $0.stepIndex = $1 }), "S")
            Choice("Squelch", names, r.squelches, radio.value({ $0.squelch }, { $0.squelch = $1 }), "Q")
            Choice("Cleaner", names, r.cleaners, radio.value({ $0.cleaner }, { $0.cleaner = $1 }), "C")
            Spacer(minLength: 0)
            Button { radio.act { $0.muted.toggle() } } label: { Image(systemName: r.muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 20).foregroundStyle(r.muted ? Ink.rose : Ink.dim) }
                .buttonStyle(.plain).help("Mute (Space)").accessibilityLabel("Mute")
            Slider(value: Binding(get: { Double(r.volume) }, set: { v in radio.act { $0.volume = Int(v.rounded()) } }), in: 0...10).frame(width: names ? 120 : 70).tint(Ink.amber).help("Volume (V and B)")
            Act(r.recording ? "Stop" : "Record", on: r.recording, ink: Ink.rose) { radio.act { $0.record() } }
            Act("Bookmark") { radio.act { $0.bookmark() } }.help("Save this frequency (K)")
            Act("Dual", on: r.dual, ink: Ink.sky) { radio.act { $0.toggleDual() } }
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
        switch radio.r.view {
        case .explore: return [("← →", "Tune"), ("↑ ↓", "Seek"), ("0-9", "Go to a frequency"), ("Enter", "Identify"), ("W E", "Zoom"), ("P", "Peak hold"), ("T", "Colours"), ("H", "All keys")]
        case .discover: return [("↑ ↓", "Pick"), ("Enter", "Listen"), ("← →", "Next band"), ("M", "Watch"), ("S", "Sort"), ("R", "Again"), ("W", "Everything"), ("B", "Busy hours"), ("K", "Bookmark")]
        case .bands, .about: return [("↑ ↓", "Pick"), ("Enter", "Sweep"), ("T", "Tune there"), ("W", "Weather pictures")]
        case .saved: return radio.r.history ? [("↑ ↓", "Pick"), ("Enter", "Listen"), ("K", "Bookmark"), ("B", "Busy hours"), ("←", "Bookmarks")] : [("↑ ↓", "Pick"), ("Enter", "Listen"), ("M", "Scan"), ("S", "Leave out"), ("P", "Priority"), ("R", "Rename"), ("D D", "Delete"), ("B", "Busy hours"), ("→", "History")]
        case .messages: return [("↑ ↓", "Pick"), ("Enter", "Go there"), ("C", "Clear")]
        case .log: return [("↑ ↓", "Pick"), ("Enter", "Play"), ("A", "Play all new"), ("T", "Tune there"), ("D", "Delete"), ("Z Z", "Empty the log")]
        case .data: return [("← →", "Change view")]
        case .hunt: return [("← →", "Tune"), ("Enter", "New best"), ("T", "Beeps or sound"), ("V B", "Volume")]
        case .sky: return [("← →", "Another satellite"), ("S", "Save")]
        case .options: return [("↑ ↓", "Pick"), ("← →", "Change"), ("Enter", "Do it")]
        case .help: return [("← →", "Page")]
        default: return []
        }
    }
    var body: some View {
        HStack(spacing: 14) {
            ForEach(Array(hints.enumerated()), id: \.offset) { _, h in
                HStack(spacing: 5) { KeyCap(h.0); Text(h.1).font(.system(size: 11)).foregroundStyle(Ink.dim) }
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
            Color.black.opacity(0.45).onTapGesture { radio.press(.esc) }
            VStack(alignment: .leading, spacing: 14) {
                Text(r.entry == .pair ? "Save which?" : r.entry == .name ? "Name this bookmark" : "Go to a frequency").font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                if r.entry != .pair {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(r.entryText).foregroundStyle(Ink.amber)
                        Rectangle().fill(Ink.amber).frame(width: 2, height: 28)
                        Spacer()
                        if r.entry == .frequency { Text("MHz").font(.system(size: 14)).foregroundStyle(Ink.dim) }
                    }
                    .font(.system(size: r.entry == .name ? 24 : 34, weight: .light)).monospacedDigit()
                    .padding(12).background(RoundedRectangle(cornerRadius: 8).fill(Ink.ink))
                }
                Text(r.entryNote).font(.system(size: 12)).foregroundStyle(Ink.dim)
                HStack {
                    Spacer()
                    Act("Cancel", key: "Esc") { radio.press(.esc) }
                    if r.entry == .pair { Act("Just this one", key: "1") { radio.key("1") } }
                    Act(r.entry == .pair ? "Both" : r.entry == .name ? "Save" : "Go", key: "Enter", on: true) { radio.press(.enter) }
                }
            }
            .padding(20).frame(width: 440).background(RoundedRectangle(cornerRadius: 14).fill(Ink.panel)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Ink.line))
        }
    }
}

struct BusyHours: View {
    @EnvironmentObject var radio: Radio
    let busy: SDRBusy
    var body: some View {
        ZStack {
            Color.black.opacity(0.45).onTapGesture { radio.act { $0.closeBusy() } }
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

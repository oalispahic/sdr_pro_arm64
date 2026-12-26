import SwiftUI

// The scanner, what to scan, alerts, the deep scan, the last hours, busy times and places. The radio keeps
// the lists and what is picked in them; a button here does what its key does.

private func note(_ s: String, _ ink: Color = Ink.dim) -> some View { Text(s).font(.system(size: 12)).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true) }
private func big(_ s: String, _ ink: Color = Ink.text) -> some View { Text(s).font(.system(size: 17, weight: .semibold)).foregroundStyle(ink).lineLimit(1) }
private func small(_ s: String) -> some View { Text(s).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.dim) }

/// A list of the radio's rows. What is empty in all of them takes no room.
private struct RowList: View {
    @EnvironmentObject var radio: Radio
    var rows: [SDRRow]? = nil
    let picked: Int, pick: (SDRRadio, Int) -> Void
    var open: ((SDRRow) -> Void)? = nil
    var tick: ((SDRRow) -> Void)? = nil
    var kindWidth: CGFloat = 0, here = "HERE"
    var body: some View {
        let all = rows ?? radio.rows, freqs = all.contains { !$0.freqText.isEmpty }, kinds = kindWidth > 0 && all.contains { !$0.kind.isEmpty }
        Rows(items: all, id: \.row, picked: picked, pick: { i in radio.act { pick($0, i.row) } },
             open: { i in radio.act { pick($0, i.row) }; if let open { open(i) } else { radio.press(.enter) } }) { i in
            HStack(spacing: 12) {
                if i.ticked >= 0 {
                    Button { radio.act { pick($0, i.row) }; if let tick { tick(i) } else { radio.press(.enter) } } label: {
                        Image(systemName: i.ticked > 0 ? "checkmark.square.fill" : "square").font(.system(size: 15)).foregroundStyle(i.ticked > 0 ? Ink.amber : Ink.dim)
                    }
                    .buttonStyle(.plain).accessibilityLabel(i.ticked > 0 ? "On" : "Off")
                }
                if kinds { Text(i.kind).font(.system(size: 12)).monospacedDigit().foregroundStyle(Ink.dim).lineLimit(1).frame(width: kindWidth, alignment: .leading) }
                if freqs { Text(i.freqText).font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(i.muted ? Ink.dim : Ink.amber).frame(width: 90, alignment: .trailing) }
                if i.rgb != 0 { Circle().fill(Color(hex: i.rgb)).frame(width: 8, height: 8) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(i.name).font(.system(size: 13, weight: .medium)).foregroundStyle(i.faint || i.muted ? Ink.dim : Ink.text).lineLimit(1)
                    if !i.note.isEmpty { Text(i.note).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1) }
                }
                if i.bell { Image(systemName: "bell.fill").font(.system(size: 11)).foregroundStyle(Ink.amber).accessibilityLabel("Alert") }
                if i.here { Tag(text: here, ink: Ink.mint, filled: false) }
                Spacer(minLength: 8)
                if i.share >= 0 {
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 3).fill(Ink.raised).overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 3).fill(Ink.sky).frame(width: max(3, g.size.width * CGFloat(min(1, i.share)))) }
                    }
                    .frame(width: 180, height: 7)
                }
                if !i.tail.isEmpty { Text(i.tail).font(.system(size: 12)).monospacedDigit().foregroundStyle(Ink.of(i.tailInk)).lineLimit(1).frame(minWidth: i.share >= 0 ? 60 : 0, alignment: .trailing) }
            }
        }
    }
}

// ---- the scanner (follows draw_scan)

struct Scanner: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Strip()
            Bar {
                Act(r.scanOn ? "Stop scanning" : "Start scanning", key: "M", on: true, ink: r.scanOn ? Ink.rose : Ink.mint) { radio.key("m") }
                if r.scanOn {
                    Act(r.scanStopped ? "Go on" : "Stay here", key: "Enter") { radio.press(.enter) }
                    Act("Next", key: "→") { radio.press(.right) }
                    Act("Leave this one out", key: "S") { radio.key("s") }
                    if r.scanGroup { Act("Leave out the talkgroup", key: "G") { radio.key("g") } }
                }
                Spacer()
                Act("What to scan", key: "W") { radio.key("w") }
                Act("DMR and TETRA: \(r.scanCalls)", key: "T") { radio.key("t") }.help("Which digital calls the scan stops for")
            }
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Text(r.scanOn ? r.scanFreqText : r.scanWhat).font(.system(size: 26, weight: .light)).monospacedDigit().foregroundStyle(Ink.amber)
                        if r.scanOn { Text(r.scanName).font(.system(size: 15, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1) }
                    }
                    HStack(spacing: 6) { Text(r.scanWho).font(.system(size: 15, weight: .semibold)).foregroundStyle(r.scanLive ? Ink.mint : Ink.text); note(r.scanTo) }.lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 6) {
                    Tag(text: r.scanState.uppercased(), ink: r.scanLive ? Ink.mint : r.scanOn ? Ink.amber : Ink.dim, filled: r.scanLive)
                    if r.scanOn { note(r.scanWhat) }
                }
            }
            .padding(16).background(RoundedRectangle(cornerRadius: 10).fill(Ink.panel)).padding(.horizontal, 14).padding(.bottom, 8)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    small("Channels").padding(.leading, 16)
                    if radio.rows.isEmpty { Nothing(title: "Nothing to scan", note: "Save some bookmarks first, with K while listening. Or choose another list under What to scan.") } else {
                        ScrollViewReader { to in
                            ScrollView {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 8)], spacing: 8) { ForEach(radio.rows, id: \.row) { Lamp(i: $0).id($0.row) } }.padding(.horizontal, 14).padding(.bottom, 12)
                            }
                            .onChange(of: radio.rows.first { $0.here }?.row) { _, now in if let now { to.scrollTo(now) } }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Side(width: 340) {
                    small("Heard on this round")
                    if radio.more.isEmpty { note("Each stop is listed here: when, who and for how long.") }
                    ForEach(radio.more, id: \.row) { i in
                        Button { radio.act { $0.listen(to: i) } } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack { Text(i.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.text).lineLimit(1); Spacer(minLength: 4); Text(i.tail).foregroundStyle(Ink.dim) }
                                HStack { Text(i.freqText).foregroundStyle(Ink.amber); Text(i.note).foregroundStyle(Ink.dim).lineLimit(1); Spacer(minLength: 4); Text(i.kind).foregroundStyle(Ink.dim) }
                            }
                            .font(.system(size: 11)).monospacedDigit().padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Ink.panel)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).help("Stop the scan and listen there")
                    }
                }
            }
        }
    }

    /// One channel. Click to stop there.
    private struct Lamp: View {
        @EnvironmentObject var radio: Radio
        let i: SDRRow
        var body: some View {
            let lately = i.tailInk == .mint && !i.muted
            Button { radio.act { $0.listen(to: i) } } label: {
                HStack(spacing: 9) {
                    Circle().fill(i.here ? Ink.amber : lately ? Ink.mint : Ink.line).frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) { Text(i.name).font(.system(size: 12, weight: .medium)).foregroundStyle(i.muted ? Ink.dim : Ink.text).strikethrough(i.muted).lineLimit(1); if i.bell { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(Ink.amber).accessibilityLabel("Priority") } }
                        HStack { Text(i.freqText).foregroundStyle(i.muted ? Ink.dim : Ink.amber); Spacer(minLength: 2); Text(i.tail).foregroundStyle(lately ? Ink.mint : Ink.dim).lineLimit(1) }.font(.system(size: 11)).monospacedDigit()
                    }
                }
                .padding(.horizontal, 10).frame(height: 44).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(i.here ? Ink.raised : Ink.panel)).overlay(RoundedRectangle(cornerRadius: 8).stroke(i.here ? Ink.amber : .clear, lineWidth: 1.5)).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Listen here")
        }
    }
}

// ---- what to scan (follows draw_lists)

struct Lists: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Bar {
                if let name = r.listEdited {
                    big(name)
                    note("Tick what belongs in it")
                    Spacer()
                    Act("Scan it", key: "S", ink: Ink.mint) { radio.key("s") }
                    Act("Done", key: "Esc", on: true) { radio.press(.esc) }
                } else {
                    big("What to scan")
                    Spacer()
                    Act("Scan it", key: "Enter", on: true, ink: Ink.mint) { radio.press(.enter) }
                    if r.listOwn {
                        Act("Change", key: "E") { radio.key("e") }
                        Act("Name", key: "R") { radio.key("r") }
                        Act("Delete", key: "D D") { radio.key("d") }
                    }
                    Act("New list", key: "N") { radio.key("n") }
                    Act("Back", key: "Esc") { radio.press(.esc) }
                }
            }
            RowList(picked: r.pickedList, pick: { $0.pickedList = $1 }, kindWidth: 70, here: "CHOSEN")
        }
    }
}

// ---- alerts (follows draw_alerts)

struct Alerts: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Tabs(names: [("My list", Ink.amber), ("Heard lately", Ink.sky), ("Alerts so far", Ink.rose)], picked: r.alertsTab) { i in radio.act { $0.alertsTab = i } }.padding(.top, 6)
            Bar {
                Act("New", key: "N", on: true) { radio.key("n") }
                Act(r.alertsRing ? "Sound is on" : "Sound is off", key: "B") { radio.key("b") }.help("The sound an alert makes")
                Spacer()
                if !radio.rows.isEmpty {
                    switch r.alertsTab {
                    case 0:
                        Act(r.alertIsBookmark ? "Listen" : "Alert on or off", key: "Enter") { radio.press(.enter) }
                        if !r.alertIsBookmark { Act("Scan stops for it", key: "S") { radio.key("s") }; Act("Name", key: "R") { radio.key("r") } }
                        Act("Delete", key: "D D") { radio.key("d") }
                    case 1: Act("On my list or not", key: "Enter") { radio.press(.enter) }
                    default: Act("Go there", key: "Enter") { radio.press(.enter) }
                    }
                }
            }
            if radio.rows.isEmpty { Nothing(title: r.alertsEmpty, note: r.alertsNote) } else {
                RowList(picked: r.pickedAlert, pick: { $0.pickedAlert = $1 }, kindWidth: 84, here: "ON YOUR LIST")
                note(r.alertsNote).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.bottom, 12)
            }
        }
    }
}

// ---- deep scan (follows draw_deep, draw_deep_where and draw_deep_card)

struct Deep: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        switch radio.r.deepPage {
        case 0: Setup()
        case 1: Bands()
        case 2: Running()
        default: Results()
        }
    }

    private struct Setup: View {
        @EnvironmentObject var radio: Radio
        private func line<C: View>(_ row: Int, _ name: String, _ about: String, @ViewBuilder _ what: () -> C) -> some View {
            Card {
                HStack(alignment: .top, spacing: 16) {
                    Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text).frame(width: 130, alignment: .leading)
                    VStack(alignment: .leading, spacing: 8) { what(); note(about) }
                    Spacer(minLength: 0)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(radio.r.pickedDeep == row ? Ink.amber : .clear, lineWidth: 1.5))
        }
        var body: some View {
            let r = radio.r
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    big("Deep scan")
                    note("It goes over whole bands again and again, tunes to every signal it finds and works out what each one is. Best left alone for an hour or a night.")
                    line(0, "How long", r.deepTimeNote) { Picker("", selection: radio.value({ $0.deepTime }, { $0.deepTime = $1 })) { ForEach(Array(r.deepTimes.enumerated()), id: \.offset) { Text($1).tag($0) } }.labelsHidden().fixedSize() }
                    line(1, "Where", r.deepBookmarks ? "It goes round these and looks for nothing new." : "Choose bands, or your own bookmarks, a label or a scan list.") { Act(r.deepWhere) { radio.act { $0.deepPage = 1 } } }
                    if !r.deepBookmarks {
                        line(2, "Leave out", r.deepKnownNote) {
                            Toggle("What I have saved", isOn: radio.value({ $0.deepKnown }, { $0.deepKnown = $1 })).toggleStyle(.switch).controlSize(.small).foregroundStyle(Ink.text)
                            if r.deepSkips > 0 { HStack { note("\(r.deepSkips) skipped by you"); Act("Forget those") { radio.act { $0.deepForgetSkips() } } } }
                        }
                    }
                    line(r.deepBookmarks ? 2 : 3, "Keep in the log", r.deepKeepNote) { Picker("", selection: radio.value({ $0.deepKeep }, { $0.deepKeep = $1 })) { ForEach(Array(r.deepKeeps.enumerated()), id: \.offset) { Text($1).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize() }
                    HStack { Act("Start", key: "S", on: true, ink: Ink.mint) { radio.key("s") }; if !r.deepAge.isEmpty && !r.deepTabs.isEmpty && r.deepTabs[0].count > 0 { Act("Last results") { radio.act { $0.deepPage = 3 } } } }
                }
                .frame(maxWidth: 760, alignment: .leading).padding(20)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct Bands: View {
        @EnvironmentObject var radio: Radio
        var body: some View {
            let r = radio.r
            VStack(spacing: 0) {
                Bar { big("Where to scan"); note(r.deepWhere); Spacer(); Act("Done", key: "Esc", on: true) { radio.press(.esc) } }
                Tabs(names: [("Bands", Ink.amber), ("My bookmarks", Ink.sky)], picked: r.deepBookmarks ? 1 : 0) { i in radio.act { $0.deepBookmarks = i == 1 } }
                RowList(picked: r.pickedDeep, pick: { $0.pickedDeep = $1 }, kindWidth: 70)
            }
        }
    }

    private struct Running: View {
        @EnvironmentObject var radio: Radio
        var body: some View {
            let r = radio.r
            VStack(alignment: .leading, spacing: 14) {
                HStack { big("Deep scan"); Spacer(); note(r.deepLeft, Ink.text) }
                ProgressView(value: Double(r.deepProgress)).tint(Ink.amber)
                Card {
                    HStack(spacing: 16) {
                        Text(r.deepNowFreq).font(.system(size: 24, weight: .light)).monospacedDigit().foregroundStyle(Ink.amber).frame(minWidth: r.deepPaused ? 0 : 170, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.deepNow).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                            note(r.deepNowNote)
                            if r.deepSweep >= 0 && !r.deepPaused { ProgressView(value: Double(r.deepSweep)).tint(Ink.sky) }
                        }
                        Spacer(minLength: 0)
                        if !r.deepPaused && r.deepSweep < 0 { Meter(snr: r.snr, open: r.open, squelch: r.squelch).frame(width: 160) }
                    }
                }
                HStack(spacing: 10) {
                    Text(r.deepFound).font(.system(size: 14, weight: .medium)).foregroundStyle(Ink.text)
                    if r.deepLogged >= 0 { Tag(text: "\(r.deepLogged) IN THE LOG", ink: Ink.rose, filled: false) }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(r.deepKinds, id: \.name) { k in
                        HStack { Circle().fill(Color(hex: k.rgb)).frame(width: 8, height: 8); Text(k.name).foregroundStyle(Ink.text).lineLimit(1); Spacer(minLength: 4); Text("\(k.count)").monospacedDigit().foregroundStyle(Ink.dim) }
                            .font(.system(size: 13)).padding(.horizontal, 12).frame(height: 34).background(RoundedRectangle(cornerRadius: 8).fill(Ink.panel))
                    }
                }
                HStack {
                    Act("See what was found", key: "R", on: true) { radio.key("r") }
                    Act(r.deepPaused ? "Go on" : "Wait, I want to listen", key: "Enter") { radio.press(.enter) }
                    Act("Stop", key: "S S") { radio.key("s") }
                }
                note("You can use the rest of the app meanwhile. Listening to something else makes the scan wait, as there is one receiver.")
                Spacer(minLength: 0)
            }
            .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private struct Results: View {
        @EnvironmentObject var radio: Radio
        var body: some View {
            let r = radio.r
            VStack(spacing: 0) {
                Bar {
                    big("Deep scan"); note("\(r.deepFound), \(r.deepAge)")
                    Spacer()
                    if r.deepRunning { Act("How it is going", key: "Esc") { radio.press(.esc) } } else { Act("New scan", key: "N", on: true, ink: Ink.mint) { radio.key("n") } }
                }
                Tabs(names: r.deepTabs.map { ("\($0.name) \($0.count)", Color(hex: $0.rgb)) }, picked: r.deepTab) { i in radio.act { $0.deepTab = i } }
                if radio.rows.isEmpty { Nothing(title: r.deepRunning ? "Nothing yet" : "Nothing found", note: r.deepAbout) } else {
                    Bar {
                        Act(r.deepPickedKept ? "Open what was kept" : "Listen", key: "Enter", on: true) { radio.press(.enter) }
                        if r.deepPickedKept { Act("Tune there", key: "T") { radio.key("t") } }
                        Act("Bookmark", key: "K") { radio.key("k") }
                        Act("Skip from now on", key: "S") { radio.key("s") }
                        Spacer()
                        Act("Bookmark all of these", key: "A") { radio.key("a") }
                    }
                    RowList(picked: r.pickedDeep, pick: { $0.pickedDeep = $1 }, kindWidth: 96)
                }
            }
        }
    }
}

/// In place of the listening screen while the deep scan has the receiver.
struct DeepCard: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack { big("The deep scan has the receiver"); Spacer(); note(r.deepLeft, Ink.text) }
                ProgressView(value: Double(r.deepProgress)).tint(Ink.amber)
                HStack { Text(r.deepNowFreq).monospacedDigit().foregroundStyle(Ink.amber); Text(r.deepNow).foregroundStyle(Ink.text).lineLimit(1) }.font(.system(size: 14, weight: .medium))
                note(r.deepFound, Ink.text)
                note("The log, bookmarks, the map and Learn work meanwhile. To listen to something the scan has to wait, as there is one receiver.")
                HStack { Act("Let me listen", key: "Enter", on: true) { radio.press(.enter) }; Act("Show the scan") { radio.act { $0.view = .deep } } }
            }
            .padding(24).background(RoundedRectangle(cornerRadius: 12).fill(Ink.panel)).frame(maxWidth: 620).frame(maxHeight: .infinity)
        }
    }
}

// ---- the last hours (follows draw_past)

struct Past: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Bar {
                big("Past hours")
                Picker("", selection: radio.value({ $0.pastScale }, { $0.pastScale = $1 })) { ForEach(Array(r.pastScales.enumerated()), id: \.offset) { Text($1).tag($0) } }.labelsHidden().fixedSize().help("How far back the picture reaches (W and E)")
                Spacer()
                Act("Earlier") { radio.act { $0.pastMove($0.pastSpan / 2) } }
                Act("Later") { radio.act { $0.pastMove(-$0.pastSpan / 2) } }
                Act("Tune there", key: "Enter", on: true) { radio.press(.enter) }
            }
            if let image = radio.past {
                HStack(spacing: 14) {
                    Text(r.pastText).font(.system(size: 16, weight: .medium)).monospacedDigit().foregroundStyle(Ink.amber)
                    note(r.pastName, Ink.text).lineLimit(1)
                    Spacer()
                    note(r.pastState).monospacedDigit()
                }
                .padding(.horizontal, 16).padding(.bottom, 8)
                PastPicture(image: image)
            } else {
                Nothing(title: "Nothing to look back on yet", note: "While the receiver runs, everything around the frequency it is on is kept here, for hours. Come back in a minute.")
            }
        }
    }
}

/// Time runs down, as in the waterfall. Click for a moment and a frequency, scroll to go back in time.
private struct PastPicture: NSViewRepresentable {
    @EnvironmentObject var radio: Radio
    let image: CGImage
    func makeNSView(context: Context) -> PastView { PastView(radio) }
    func updateNSView(_ v: PastView, context: Context) { v.image = image; v.needsDisplay = true }
}

@MainActor private final class PastView: NSView {
    private let radio: Radio, left: CGFloat = 64, top: CGFloat = 24
    var image: CGImage?
    private var scrolled = 0.0
    init(_ r: Radio) { radio = r; super.init(frame: .zero); setAccessibilityLabel("Waterfall of the last hours") }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private var box: CGRect { CGRect(x: left, y: top, width: max(10, bounds.width - left - 14), height: max(10, bounds.height - top - 10)) }

    override func draw(_ dirty: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext, let image else { return }
        let r = radio.r, b = box, small: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor(Ink.dim)]
        g.saveGState()
        g.interpolationQuality = .none
        g.translateBy(x: b.minX, y: b.maxY)
        g.scaleBy(x: 1, y: -1)
        g.draw(image, in: CGRect(origin: .zero, size: b.size))
        g.restoreGState()
        // Frequencies above, times at the side, at round numbers.
        let span = r.pastHigh - r.pastLow, step = [1e5, 2e5, 5e5].first { CGFloat($0 / span) * b.width > 80 } ?? 1e6
        var f = (r.pastLow / step).rounded(.up) * step
        while f <= r.pastHigh {
            let x = b.minX + CGFloat((f - r.pastLow) / span) * b.width, t = mhz(f, 1) as NSString
            t.draw(at: CGPoint(x: min(bounds.width - 40, max(left, x - t.size(withAttributes: small).width / 2)), y: 5), withAttributes: small)
            g.setFillColor(Ink.line.cg); g.fill(CGRect(x: x, y: top - 4, width: 1, height: 4))
            f += step
        }
        let every = [15, 60, 120, 300, 600, 900, 1800, 3600].first { CGFloat($0) / CGFloat(r.pastSpan) * b.height > 46 } ?? 7200
        let zone = TimeZone.current.secondsFromGMT(for: Date(timeIntervalSince1970: Double(r.pastTop))), form = DateFormatter()
        form.dateFormat = every < 60 ? "HH:mm:ss" : "HH:mm"
        var t = (r.pastTop + zone) / every * every - zone
        while t > r.pastTop - r.pastSpan {
            let y = b.minY + CGFloat(r.pastTop - t) / CGFloat(r.pastSpan) * b.height
            (form.string(from: Date(timeIntervalSince1970: Double(t))) as NSString).draw(at: CGPoint(x: 8, y: min(b.maxY - 14, max(b.minY, y - 7))), withAttributes: small)
            t -= every
        }
        // The moment and the frequency picked.
        let x = b.minX + CGFloat((r.pastFreq - r.pastLow) / span) * b.width, y = b.minY + CGFloat(r.pastTop - r.pastAt) / CGFloat(r.pastSpan) * b.height
        g.setFillColor(Ink.text.opacity(0.75).cg)
        g.fill(CGRect(x: x - 0.5, y: b.minY, width: 1, height: b.height))
        g.fill(CGRect(x: b.minX, y: y - 0.5, width: b.width, height: 1))
        g.setStrokeColor(Ink.amber.cg); g.setLineWidth(2)
        g.strokeEllipse(in: CGRect(x: x - 7, y: y - 7, width: 14, height: 14))
    }
    private func pick(_ e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), b = box
        let u = Double(min(1, max(0, (p.x - b.minX) / b.width))), v = Double(min(1, max(0, (p.y - b.minY) / b.height)))
        radio.act { $0.pastPick($0.pastLow + u * ($0.pastHigh - $0.pastLow), at: $0.pastTop - 1 - Int(v * Double($0.pastSpan))) }
        needsDisplay = true
    }
    override func mouseDown(with e: NSEvent) { pick(e); if e.clickCount == 2 { radio.press(.enter) } }
    override func mouseDragged(with e: NSEvent) { pick(e) }
    override func scrollWheel(with e: NSEvent) {
        scrolled -= e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / box.height : e.scrollingDeltaY / 20
        let s = Int(scrolled * Double(radio.r.pastSpan))
        if s == 0 { return }
        scrolled -= Double(s) / Double(radio.r.pastSpan)
        radio.act { $0.pastMove(s) }
    }
}

// ---- busy times (follows draw_stats)

struct Stats: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Tabs(names: [("Channels", Ink.amber), ("Hours", Ink.sky), ("People", Ink.violet)], picked: r.statsPage) { i in radio.act { $0.statsPage = i } }.padding(.top, 6)
            if r.statsPage == 1 { Hours() } else if radio.rows.isEmpty { Nothing(title: r.statsPage == 2 ? "Nobody counted yet" : "Nothing counted yet", note: r.statsText) } else {
                Bar { note(r.statsPage == 2 ? "Who was heard most" : "How much of the time each one is on the air"); Spacer(); Act("Listen there", key: "Enter", on: true) { radio.press(.enter) } }
                RowList(picked: r.pickedStat, pick: { $0.pickedStat = $1 }, kindWidth: r.statsPage == 2 ? 60 : 0)
                note(r.statsText).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.bottom, 12)
            }
        }
    }

    private struct Hours: View {
        @EnvironmentObject var radio: Radio
        var body: some View {
            let r = radio.r, looks = r.statsLooks.map(\.intValue), share = r.statsHours.map(\.doubleValue), most = max(0.05, share.max() ?? 0)
            VStack(alignment: .leading, spacing: 16) {
                GeometryReader { g in
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(0..<24, id: \.self) { h in
                            VStack(spacing: 6) {
                                Text(looks[h] > 0 && share[h] > 0.005 ? String(format: "%.0f%%", share[h] * 100) : " ").font(.system(size: 10)).monospacedDigit().foregroundStyle(h == r.statsBest ? Ink.amber : Ink.dim).fixedSize()
                                RoundedRectangle(cornerRadius: 3).fill(h == r.statsBest ? Ink.amber : looks[h] > 0 ? Ink.sky : Ink.line).frame(height: looks[h] > 0 ? max(3, (g.size.height - 44) * share[h] / most) : 2)
                                Text("\(h)").font(.system(size: 11)).monospacedDigit().foregroundStyle(Ink.dim).fixedSize()
                            }
                            .frame(maxWidth: .infinity)
                            .help(looks[h] > 0 ? String(format: "%02d:00, on the air %.0f%% of the time", h, share[h] * 100) : String(format: "%02d:00, not looked at yet", h))
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
                note(r.statsText, Ink.text)
                note("The numbers below are the hours of the day. A thin line is an hour that nobody has listened to yet.")
            }
            .padding(20)
        }
    }
}

// ---- places (follows draw_places)

struct Places: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, here = radio.rows.first { $0.row == r.pickedPlace }?.here ?? false
        VStack(spacing: 0) {
            Bar {
                big("Places")
                Spacer()
                if !here { Act("Go there", key: "Enter", on: true) { radio.press(.enter) } }
                Act("Spot on the map", key: "M") { radio.key("m") }
                Act("Name", key: "R") { radio.key("r") }
                Act("Delete", key: "D D") { radio.key("d") }
                Act("New place", key: "N") { radio.key("n") }
            }
            RowList(picked: r.pickedPlace, pick: { $0.pickedPlace = $1 })
            note("Each place has its own bookmarks, history and log, as other towns have other signals. Go to a place when you get there. Its spot is used for distances on the map.")
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.bottom, 14)
        }
    }
}

import SwiftUI

struct Screen: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        Group {
            if !r.connected && ![.bands, .about, .saved, .messages, .log, .options, .help].contains(r.view) {
                Nothing(title: r.status.isEmpty ? "No SDR found" : r.status, note: "Plug in an RTL-SDR dongle and it starts by itself. If another radio app is open, close it first.")
            } else {
                switch r.view {
                case .explore: Listen()
                case .discover: Discover()
                case .bands, .about: Bands()
                case .saved: Saved()
                case .messages: Messages()
                case .log: Transmissions()
                case .data: DataView()
                case .hunt: Finder()
                case .sky: Sky()
                case .options: Options()
                case .help: Help()
                default: Original()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A screen the original has gained and this app has no drawing of yet: shown as the original draws it.
struct Original: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let data = radio.r.smallScreen as CFData
        let image = CGImage(width: 320, height: 170, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 1280, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                            provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        if let image { Image(decorative: image, scale: 1).resizable().interpolation(.none).aspectRatio(contentMode: .fit).padding(20) }
    }
}

/// A list driven by the original's own selection, so the arrow keys and the mouse agree.
struct Rows<Item, ID: Hashable, Row: View>: View {
    let items: [Item], id: KeyPath<Item, ID>, picked: ID?
    let pick: (Item) -> Void, open: (Item) -> Void
    @ViewBuilder let row: (Item) -> Row
    var body: some View {
        ScrollViewReader { to in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(items, id: id) { i in
                        let here = i[keyPath: id] == picked
                        row(i).padding(.horizontal, 12).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 7).fill(here ? Ink.raised : .clear))
                            .overlay(alignment: .leading) { if here { RoundedRectangle(cornerRadius: 1.5).fill(Ink.amber).frame(width: 3).padding(.vertical, 6) } }
                            .contentShape(Rectangle())
                            .gesture(TapGesture(count: 2).onEnded { open(i) })
                            .simultaneousGesture(TapGesture().onEnded { pick(i) })
                    }
                }
                .padding(8)
            }
            .onChange(of: picked) { _, now in if let now { to.scrollTo(now) } }
        }
    }
}

private struct Side<Content: View>: View {
    var width: CGFloat = 320
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12) { content }.padding(12).frame(maxWidth: .infinity, alignment: .leading) }
            .frame(width: width).background(Ink.ink).overlay(alignment: .leading) { Rectangle().fill(Ink.line).frame(width: 1) }
    }
}

private struct Bar<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { HStack(spacing: 8) { content }.padding(.horizontal, 14).padding(.vertical, 9) }
}

private struct Strip: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        if radio.r.connected { Spectrum(waterfall: false).frame(height: 110) }
    }
}

private func heading(_ s: String) -> some View { Text(s).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.dim) }

// ---- listening

struct Listen: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                Spectrum()
                if r.dual {
                    HStack(spacing: 10) { Pane(half: 0); Pane(half: 1) }.frame(height: 150).padding(10)
                }
            }
            .overlay(alignment: .top) {
                if r.seeking || r.calibrating {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(r.calibrating ? "Measuring the receiver on a phone mast" : "Seeking, at \(mhz(r.seekingAt, 2)) MHz").font(.system(size: 12))
                    }
                    .padding(.horizontal, 14).frame(height: 32).background(Capsule().fill(Ink.raised)).padding(.top, 34)
                }
            }
            Side(width: 312) {
                if let i = r.identity { Identity(i: i) } else {
                    Act("What is this signal?", key: "Enter", on: true) { radio.act { $0.identify() } }
                    Card { VStack(alignment: .leading, spacing: 6) { heading("This band"); Text(r.bandNote).font(.system(size: 12)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true) } }
                }
                if !r.channelFacts.isEmpty { Card { VStack(alignment: .leading, spacing: 8) { heading("This channel"); Facts(facts: r.channelFacts) } } }
                let near = radio.marks.filter { !$0.bookmark }
                if !near.isEmpty {
                    Card(padding: 8) {
                        VStack(alignment: .leading, spacing: 0) {
                            heading("Signals in view").padding(6)
                            ForEach(Array(near.prefix(12).enumerated()), id: \.offset) { _, m in
                                Button { radio.act { $0.tune(m.freq) } } label: {
                                    HStack {
                                        Text(mhz(m.freq)).monospacedDigit().foregroundStyle(abs(m.freq - r.freq) < 5e3 ? Ink.amber : Ink.text)
                                        Text(m.name).foregroundStyle(Ink.dim).lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .font(.system(size: 12)).padding(.horizontal, 6).frame(height: 24).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                if !radio.recent.isEmpty {
                    Card {
                        VStack(alignment: .leading, spacing: 8) {
                            heading("Latest messages")
                            ForEach(radio.recent, id: \.row) { m in
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack { Text(m.from).foregroundStyle(Ink.mint); Spacer(); Text(m.when).foregroundStyle(Ink.dim).monospacedDigit() }
                                    Text(m.text).foregroundStyle(Ink.text).lineLimit(2)
                                }
                                .font(.system(size: 11))
                            }
                        }
                    }
                }
            }
        }
    }
}

struct Identity: View {
    @EnvironmentObject var radio: Radio
    let i: SDRIdentity
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top) {
                    Text(i.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if i.listening { ProgressView().controlSize(.small) }
                    Button { radio.act { $0.closeIdentify() } } label: { Image(systemName: "xmark").foregroundStyle(Ink.dim) }.buttonStyle(.plain).accessibilityLabel("Close")
                }
                if !i.sure.isEmpty {
                    HStack(spacing: 6) {
                        Tag(text: i.sure, ink: i.likely ? Ink.mint : Ink.amber, filled: false)
                        if !i.openness.isEmpty { Tag(text: i.openness, ink: i.encrypted ? Ink.rose : Ink.sky, filled: false) }
                    }
                }
                Group {
                    if !i.why.isEmpty { Text(i.why).foregroundStyle(Ink.dim) }
                    if !i.about.isEmpty { Text(i.about).foregroundStyle(Ink.text) }
                }
                .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                if !i.facts.isEmpty { Divider().overlay(Ink.line); Facts(facts: i.facts) }
                if !i.footnote.isEmpty { Text(i.footnote).font(.system(size: 11)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true) }
                if !i.listening && !i.nothing {
                    HStack { Act("Listen in \(i.mode)", key: "Enter", on: true) { radio.act { $0.acceptIdentity() } }; Act("Bookmark", key: "K") { radio.key("k") } }
                }
            }
        }
    }
}

private struct Pane: View {
    @EnvironmentObject var radio: Radio
    let half: Int
    var body: some View {
        let r = radio.r, here = r.focus == half, ink = half == 0 ? Ink.amber : Ink.sky
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(r.paneTitle(half)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.text).lineLimit(1)
                Spacer()
                Text(r.paneState(half)).font(.system(size: 11)).foregroundStyle(Ink.mint)
            }
            Plot(values: floats(r.paneSpectrum(half)), low: -5, high: 40, ink: ink, band: CGFloat(r.paneWidth(half) / 240e3))
            HStack {
                Text(here ? "The keys tune this one" : "Click to tune this one").font(.system(size: 11)).foregroundStyle(Ink.dim)
                Spacer()
                if half == 0 { Text(r.dualState).font(.system(size: 11)).foregroundStyle(Ink.dim) } else { Act("Next partner", key: "G") { radio.act { $0.nextPair() } } }
            }
            .frame(height: 24)
        }
        .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Ink.panel))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(here ? ink : Ink.line))
        .contentShape(Rectangle()).onTapGesture { radio.act { $0.focus(on: half) } }
    }
}

func floats(_ d: Data) -> [Float] { d.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }

/// A filled line. `band`: the middle share of the width to shade.
private struct Plot: View {
    let values: [Float], low: Float, high: Float, ink: Color
    var band: CGFloat = 0, peaks: [Float] = []
    var body: some View {
        Canvas { g, size in
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Ink.ink))
            if band > 0 { g.fill(Path(CGRect(x: size.width * (1 - band) / 2, y: 0, width: size.width * band, height: size.height)), with: .color(ink.opacity(0.16))) }
            func points(_ v: [Float]) -> [CGPoint] {
                let step = size.width / CGFloat(max(1, v.count - 1))
                return v.enumerated().map { i, x in
                    let share: Float = min(max((x - low) / (high - low), 0), 1)
                    return CGPoint(x: CGFloat(i) * step, y: size.height * CGFloat(1 - share))
                }
            }
            if values.count > 1 {
                let p = points(values)
                var line = Path()
                line.addLines(p)
                var area = line
                area.addLine(to: CGPoint(x: size.width, y: size.height))
                area.addLine(to: CGPoint(x: 0, y: size.height))
                g.fill(area, with: .color(ink.opacity(0.18)))
                if peaks.count > 1 {
                    var top = Path()
                    top.addLines(points(peaks))
                    g.stroke(top, with: .color(Ink.sky.opacity(0.6)), lineWidth: 1)
                }
                g.stroke(line, with: .color(ink), lineWidth: 1)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// ---- discover

struct Discover: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, lo = r.sweepLow, hi = r.sweepHigh
        VStack(spacing: 0) {
            SweepBar()
            Plot(values: floats(r.panorama), low: -2, high: 45, ink: Ink.amber, peaks: floats(r.panoramaPeak))
                .overlay { SweepMarks(lo: lo, hi: hi) }
                .frame(height: 170).padding(.horizontal, 14)
            SweepScale(lo: lo, hi: hi)
            if radio.hits.isEmpty {
                Nothing(title: "Nothing found yet", note: r.sweepNote)
            } else {
                Rows(items: radio.hits, id: \.ident, picked: r.pickedHit, pick: { h in radio.act { $0.pickedHit = h.ident } }, open: { h in radio.act { $0.pickedHit = h.ident }; radio.press(.enter) }) { h in
                    HitRow(h: h)
                }
            }
        }
    }
}

private struct SweepBar: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        Bar {
            Menu {
                ForEach(radio.bands.filter(\.reachable), id: \.row) { b in Button("\(b.name)   \(b.range)") { radio.act { $0.sweepBand(b.row) } } }
            } label: {
                HStack(spacing: 6) { Text(r.sweepTitle).font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text); Image(systemName: "chevron.down").font(.system(size: 10)).foregroundStyle(Ink.dim) }.contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            Text(r.sweepState).font(.system(size: 12)).foregroundStyle(Ink.dim)
            Spacer()
            Act(r.watchingHits ? "Stop watching" : "Watch for traffic", key: "M", on: r.watchingHits, ink: Ink.mint) { radio.key("m") }
            Act("Sort: \(r.sortName)", key: "S") { radio.key("s") }
            Act("Sweep again", key: "R") { radio.key("r") }
            Act("Everything", key: "W") { radio.key("w") }
        }
    }
}

private struct SweepScale: View {
    let lo: Double, hi: Double
    var body: some View {
        HStack { Text(mhz(lo, 3)); Spacer(); Text(mhz((lo + hi) / 2, 3)); Spacer(); Text(mhz(hi, 3)) }
            .font(.system(size: 10)).monospacedDigit().foregroundStyle(Ink.dim).padding(.horizontal, 14).padding(.vertical, 4)
    }
}

private struct SweepMarks: View {
    @EnvironmentObject var radio: Radio
    let lo: Double, hi: Double
    var body: some View {
        GeometryReader { box in
            if hi > lo {
                let r = radio.r, scale: Double = Double(box.size.width) / (hi - lo)
                if r.scanning { Rectangle().fill(Ink.mint).frame(width: 2).offset(x: CGFloat((r.sweepAt - lo) * scale)) }
                ForEach(radio.hits, id: \.ident) { h in
                    Circle().fill(h.ident == r.pickedHit ? Ink.text : Ink.sky).frame(width: 7, height: 7).position(x: CGFloat((h.freq - lo) * scale), y: 8)
                        .onTapGesture { radio.act { $0.pickedHit = h.ident } }.help("\(h.freqText) MHz, \(h.label)")
                }
            }
        }
    }
}

private struct HitRow: View {
    let h: SDRHit
    var body: some View {
        HStack(spacing: 12) {
            Text(h.freqText).font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(h.sitting ? Ink.mint : h.live ? Ink.amber : Ink.dim).frame(width: 90, alignment: .trailing)
            Text(h.label).font(.system(size: 13)).foregroundStyle(Ink.text).lineLimit(1)
            if h.isNew { Tag(text: "NEW", ink: Ink.mint, filled: true) }
            if !h.tag.isEmpty { Tag(text: h.tag, ink: h.isVoice ? Ink.mint : Ink.sky, filled: false) }
            Spacer()
            Text(h.share).foregroundStyle(Ink.dim).frame(width: 44, alignment: .trailing).help("How often the sweeps found it")
            Text(h.width).foregroundStyle(Ink.dim).frame(width: 70, alignment: .trailing)
            Text(String(format: "%.0f dB", h.snr)).foregroundStyle(Ink.text).frame(width: 50, alignment: .trailing)
        }
        .font(.system(size: 12)).monospacedDigit()
    }
}

// ---- bands

struct Bands: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, row = r.pickedBand
        HStack(spacing: 0) {
            Rows(items: radio.bands, id: \.row, picked: row, pick: { b in radio.act { $0.pickedBand = b.row } }, open: { b in radio.act { $0.pickedBand = b.row }; radio.press(.enter) }) { b in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.name).font(.system(size: 13, weight: .medium)).foregroundStyle(b.reachable ? Ink.text : Ink.dim)
                        Text(b.group).font(.system(size: 11)).foregroundStyle(Ink.dim)
                    }
                    Spacer()
                    Text(b.range).font(.system(size: 12)).monospacedDigit().foregroundStyle(Ink.dim)
                }
                .opacity(b.reachable ? 1 : 0.55)
            }
            if radio.bands.indices.contains(row) {
                let b = radio.bands[row]
                Side(width: 440) {
                    Text(b.name).font(.system(size: 20, weight: .semibold)).foregroundStyle(Ink.text)
                    Text(b.range).font(.system(size: 13)).foregroundStyle(Ink.amber)
                    HStack {
                        Act("Sweep this band", key: "Enter", on: true) { radio.press(.enter) }
                        if row > 0 { Act("Tune there", key: "T") { radio.key("t") } }
                        Act("Weather pictures", key: "W") { radio.key("w") }
                    }
                    if !b.reachable { Text("This receiver doesn't reach it.").font(.system(size: 12)).foregroundStyle(Ink.rose) }
                    Text(b.note).font(.system(size: 13)).foregroundStyle(Ink.text)
                    if !b.teach.isEmpty { Text(b.teach).font(.system(size: 13)).foregroundStyle(Ink.dim) }
                    if row > 0 {
                        Card {
                            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 6) {
                                ForEach([("Mode", b.mode), ("Channels", b.channels), ("Each is", b.width + " wide"), ("The band is", b.span)], id: \.0) { k, v in
                                    GridRow { Text(k).foregroundStyle(Ink.dim); Text(v).foregroundStyle(Ink.text) }
                                }
                            }
                            .font(.system(size: 12))
                        }
                    }
                    if !b.pairs.isEmpty { Text(b.pairs).font(.system(size: 12)).foregroundStyle(Ink.sky) }
                    if !b.worth.isEmpty { heading("Worth a listen"); Text(b.worth).font(.system(size: 12)).foregroundStyle(Ink.text).textSelection(.enabled) }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}

// ---- bookmarks and history

struct Saved: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, some = !radio.saved.isEmpty
        VStack(spacing: 0) {
            Strip()
            Bar {
                Picker("", selection: radio.value({ $0.history }, { $0.history = $1 })) { Text("Bookmarks").tag(false); Text("History").tag(true) }.pickerStyle(.segmented).fixedSize()
                Spacer()
                if some {
                    Act("Listen", key: "Enter", on: true) { radio.press(.enter) }
                    Act("Busy hours", key: "B") { radio.key("b") }
                    if r.history { Act("Bookmark", key: "K") { radio.key("k") } } else {
                        Act(r.scanningBookmarks ? "Stop scanning" : "Scan them", key: "M", on: r.scanningBookmarks, ink: Ink.mint) { radio.key("m") }
                        Act("Leave out", key: "S") { radio.key("s") }
                        Act("Priority", key: "P") { radio.key("p") }
                        Act("Rename", key: "R") { radio.key("r") }
                        Act("Delete", key: "D D") { radio.key("d") }
                    }
                }
            }
            if !some { Nothing(title: r.history ? "Nothing heard yet" : "No bookmarks yet", note: r.history ? "Every signal a sweep finds is remembered here, with when and how often." : "Press K while listening to keep a frequency.") } else {
                Rows(items: radio.saved, id: \.row, picked: r.pickedSaved, pick: { s in radio.act { $0.pickedSaved = s.row } }, open: { s in radio.act { $0.pickedSaved = s.row }; radio.press(.enter) }) { s in
                    HStack(spacing: 12) {
                        Text(s.freqText).font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(s.sitting ? (s.talking ? Ink.mint : Ink.sky) : Ink.amber).frame(width: 90, alignment: .trailing)
                        Text(s.name).font(.system(size: 13)).foregroundStyle(s.skipped ? Ink.dim : Ink.text).lineLimit(1)
                        if s.priority { Tag(text: "PRIORITY", ink: Ink.amber, filled: false) }
                        if s.skipped { Tag(text: "LEFT OUT", ink: Ink.dim, filled: false) }
                        Spacer()
                        Text(s.detail).font(.system(size: 12)).foregroundStyle(Ink.dim)
                    }
                }
            }
        }
    }
}

// ---- messages

struct Messages: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, row = r.pickedMessage
        if radio.messages.isEmpty { Nothing(title: "No messages yet", note: "Pagers, aircraft, ships, amateur positions, weather sensors, meters, DMR texts and pictures from space show up here when you listen to them. Help lists places to try.") } else {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Bar { Text(radio.messages.count == 1 ? "1 message" : "\(radio.messages.count) messages").font(.system(size: 12)).foregroundStyle(Ink.dim); Spacer(); Act("Go to its frequency", key: "Enter") { radio.press(.enter) }; Act("Clear", key: "C") { radio.key("c") } }
                    Rows(items: radio.messages, id: \.row, picked: row, pick: { m in radio.act { $0.pickedMessage = m.row } }, open: { m in radio.act { $0.pickedMessage = m.row }; radio.press(.enter) }) { m in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack { Text(m.from).foregroundStyle(Ink.mint).fontWeight(.medium); Text(m.kind).foregroundStyle(Ink.dim); Spacer(); Text(m.freqText).foregroundStyle(Ink.dim); Text(m.when).foregroundStyle(Ink.dim) }.font(.system(size: 12)).monospacedDigit()
                            Text(m.text).font(.system(size: 13)).foregroundStyle(Ink.text).lineLimit(1)
                        }
                    }
                }
                if radio.messages.indices.contains(row) {
                    let m = radio.messages[row]
                    Side(width: 400) {
                        Text(m.from).font(.system(size: 18, weight: .semibold)).foregroundStyle(Ink.text)
                        Text("\(m.kind), \(m.freqText) MHz, \(m.when)").font(.system(size: 12)).foregroundStyle(Ink.dim)
                        if m.hasPicture, let p = radio.picture {
                            Image(decorative: p, scale: 1).resizable().aspectRatio(CGFloat(m.aspect > 0 ? m.aspect : 1.25), contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 6))
                            if m.progress < 1 { ProgressView(value: Double(m.progress)).tint(Ink.amber) }
                        }
                        Text(m.text).font(.system(size: 14)).foregroundStyle(Ink.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        if m.hasPicture { Act("Show in Finder") { NSWorkspace.shared.open(radio.folder.appendingPathComponent("pictures")) } }
                    }
                }
            }
        }
    }
}

// ---- transmission log

struct Transmissions: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Strip()
            if radio.clips.isEmpty { Nothing(title: r.logOn ? "Nothing said yet" : "The log is off", note: r.logOn ? "Every voice transmission is kept here, so you can hear what was said while you were away." : "Turn on Transmission log in Options and every voice transmission is kept here.") } else {
                Bar {
                    Text("\(radio.clips.count) kept, \(r.unheard) new").font(.system(size: 12)).foregroundStyle(Ink.dim)
                    if r.playingClip != 0 { ProgressView(value: Double(r.playProgress)).tint(Ink.mint).frame(width: 160) }
                    Spacer()
                    Act(r.playingClip != 0 ? "Stop" : "Play", key: "Enter", on: true, ink: Ink.mint) { radio.press(.enter) }
                    Act("Play all new", key: "A") { radio.key("a") }
                    Act("Tune there", key: "T") { radio.key("t") }
                    Act("Delete", key: "D") { radio.key("d") }
                    Act("Empty", key: "Z Z") { radio.key("z") }
                }
                Rows(items: radio.clips, id: \.ident, picked: r.pickedClip == 0 ? radio.clips.first?.ident : r.pickedClip, pick: { c in radio.act { $0.pickedClip = c.ident } }, open: { c in radio.act { $0.pickedClip = c.ident }; radio.press(.enter) }) { c in
                    HStack(spacing: 12) {
                        Image(systemName: c.playing ? "speaker.wave.2.fill" : c.heard ? "circle" : "circle.fill").font(.system(size: c.playing ? 12 : 8)).foregroundStyle(c.playing || !c.heard ? Ink.mint : Ink.line).frame(width: 18)
                        Text(c.when).foregroundStyle(Ink.dim).frame(width: 90, alignment: .leading)
                        Text(c.freqText).foregroundStyle(Ink.amber).frame(width: 80, alignment: .trailing)
                        Text(c.who).foregroundStyle(Ink.text).lineLimit(1)
                        Spacer()
                        Text(c.extra).foregroundStyle(Ink.dim)
                        Text(c.length).foregroundStyle(Ink.text).frame(width: 44, alignment: .trailing)
                    }
                    .font(.system(size: 13)).monospacedDigit()
                }
            }
        }
    }
}

// ---- the data itself (follows the original's three drawings)

struct DataView: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, w = floats(r.wave), rate = r.symbolRate > 100 ? r.symbolRate : 4800
        VStack(spacing: 0) {
            Strip()
            Bar {
                Picker("", selection: Binding(get: { r.dataView }, set: { v in while r.dataView != v { radio.press(.right) } })) { Text("Signal").tag(0); Text("Eye diagram").tag(1); Text("Symbols").tag(2) }.pickerStyle(.segmented).fixedSize()
                Spacer()
                Text(r.symbolRate > 0 ? String(format: "%.0f symbols a second", r.symbolRate) : "Identify the signal first to learn its symbol rate").font(.system(size: 12)).foregroundStyle(Ink.dim)
            }
            if w.count < 64 { Nothing(title: "Nothing to draw", note: "Tune to a digital signal in NFM and come back.") } else {
                let lo = w.min()!, hi = w.max()!, mid = (lo + hi) / 2, span = max(hi - lo, 1) * 0.62
                Canvas { g, size in
                    func y(_ v: Float) -> CGFloat { min(max(size.height / 2 - CGFloat((v - mid) / span) * size.height / 2, 0), size.height) }
                    g.fill(Path(CGRect(x: 0, y: size.height / 2, width: size.width, height: 1)), with: .color(Ink.line))
                    let period = max(2, 48000 / rate)
                    switch r.dataView {
                    case 0:
                        var p = Path()
                        p.addLines(w.enumerated().map { CGPoint(x: CGFloat($0) / CGFloat(w.count - 1) * size.width, y: y($1)) })
                        g.stroke(p, with: .color(Ink.amber), lineWidth: 1.2)
                    case 1:
                        let fold = max(8, Int(period * 2))
                        var p = Path(), from = 0
                        while from + fold < w.count {
                            p.addLines((0...fold).map { CGPoint(x: CGFloat($0) / CGFloat(fold) * size.width, y: y(w[from + $0])) })
                            from += fold
                        }
                        g.stroke(p, with: .color(Ink.sky.opacity(0.35)), lineWidth: 1.2)
                    default:
                        let n = min(Int(size.width / 12), Int(Float(w.count) / period)), step = size.width / CGFloat(max(n, 1))
                        for i in 0..<n {
                            let u = (w[min(w.count - 1, Int((Float(i) + 0.5) * period))] - mid) / span, level = u > 0.5 ? 3 : u > 0 ? 2 : u > -0.5 ? 1 : 0
                            g.fill(Path(roundedRect: CGRect(x: CGFloat(i) * step, y: size.height * (0.72 - CGFloat(level) * 0.16), width: step - 2, height: size.height * 0.12), cornerRadius: 2), with: .color(level >= 2 ? Ink.mint : Ink.sky))
                        }
                    }
                }
                .padding(14)
                Text([String(format: "%.1f kHz swing, %.0f ms shown", (hi - lo) / 2000, Float(w.count) / 48), "Open gaps mean a clean signal; a blur means noise.", "Two levels is on-off or FSK; four is DMR or similar."][r.dataView % 3])
                    .font(.system(size: 12)).foregroundStyle(Ink.dim).padding(.bottom, 12)
            }
        }
    }
}

// ---- finder (follows draw_hunt)

struct Finder: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, now = r.huntLevel, best = r.huntBest, heard = now >= 3
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(String(format: "%.0f", now)).font(.system(size: 96, weight: .light, design: .rounded)).monospacedDigit().foregroundStyle(heard ? Ink.amber : Ink.dim)
                Text("dB").font(.system(size: 24)).foregroundStyle(Ink.dim)
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Text(!heard ? "Nothing heard" : best - now < 1.5 ? "The strongest yet" : String(format: "%.0f dB under the best", best - now)).font(.system(size: 20, weight: .medium)).foregroundStyle(!heard ? Ink.dim : best - now < 1.5 ? Ink.mint : best - now > 6 ? Ink.rose : Ink.amber)
                    Text(String(format: "Best %.0f dB", best)).font(.system(size: 14)).foregroundStyle(Ink.dim)
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8).fill(Ink.panel)
                    RoundedRectangle(cornerRadius: 8).fill(r.overloaded ? Ink.rose : now > 20 ? Ink.mint : Ink.amber).frame(width: g.size.width * CGFloat(min(max(now / 45, 0), 1)))
                    if best > 0 { Rectangle().fill(Ink.text).frame(width: 3).offset(x: g.size.width * CGFloat(min(best / 45, 1)) - 3) }
                }
            }
            .frame(height: 36)
            Plot(values: { let t = Array(r.huntTrace.map(\.floatValue).reversed()); return Array(repeating: 0, count: max(0, 308 - t.count)) + t }(), low: 0, high: 45, ink: Ink.amber)
                .overlay(alignment: .topLeading) { Text("The last twelve seconds").font(.system(size: 11)).foregroundStyle(Ink.dim).padding(8) }
            Text(r.overloaded ? "Very close: the receiver is overloaded. Take the antenna off and go on." : !heard ? "Nothing heard here yet. Walk on and watch the graph." : now > 30 ? "Strong. If it stops rising, take the antenna off to pin it down." : "Turn slowly with the antenna close to your body: the signal is weakest when your back faces the transmitter.")
                .font(.system(size: 14)).foregroundStyle(r.overloaded ? Ink.rose : Ink.text)
            HStack { Act("New best from here", key: "Enter", on: true) { radio.press(.enter) }; Act(r.huntBeeps ? "Hear the signal" : "Hear beeps", key: "T") { radio.key("t") } }
        }
        .padding(24)
    }
}

// ---- weather pictures

struct Sky: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Strip()
            Bar {
                Text(r.skyTitle).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.text)
                Text(r.skyStatus).font(.system(size: 12)).foregroundStyle(Ink.of(r.skyInk))
                Spacer()
                Act("Another satellite", key: "→") { radio.press(.right) }
                Act("Save", key: "S") { radio.key("s") }
                Act("Show in Finder") { NSWorkspace.shared.open(radio.folder.appendingPathComponent("pictures")) }
            }
            if let p = radio.sky { ScrollView { Image(decorative: p, scale: 1).resizable().aspectRatio(contentMode: .fit) }.defaultScrollAnchor(.bottom) } else {
                Nothing(title: "Pictures from Meteor-M weather satellites", note: "They come over a few times a day, for some ten minutes each. A V-shaped antenna laid flat outdoors works best. Leave this open and the picture draws itself, line by line.")
            }
        }
    }
}

// ---- options and help

struct Options: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 400), spacing: 10)], spacing: 10) {
                Callsigns()
                ForEach(radio.r.options, id: \.row) { o in
                    Card {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(o.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text)
                                Text(o.note).font(.system(size: 11)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            if o.isAction { Act(o.value.isEmpty ? "Do it" : o.value) { radio.act { $0.change(o.row, by: 1) } } } else {
                                HStack(spacing: 4) {
                                    Button { radio.act { $0.change(o.row, by: -1) } } label: { Image(systemName: "chevron.left").frame(width: 22, height: 26).contentShape(Rectangle()) }.accessibilityLabel("Less")
                                    Text(o.value).font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.amber).frame(minWidth: 74)
                                    Button { radio.act { $0.change(o.row, by: 1) } } label: { Image(systemName: "chevron.right").frame(width: 22, height: 26).contentShape(Rectangle()) }.accessibilityLabel("More")
                                }
                                .buttonStyle(.plain).foregroundStyle(Ink.dim)
                            }
                        }
                        .frame(minHeight: 58, alignment: .top)
                    }
                    .overlay { if o.row == radio.r.pickedOption { RoundedRectangle(cornerRadius: 10).stroke(Ink.amber.opacity(0.7)) } }
                }
            }
            .padding(14)
        }
    }
}

private struct Callsigns: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let n = radio.r.callsigns
        Card {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DMR callsigns").font(.system(size: 13, weight: .semibold)).foregroundStyle(Ink.text)
                    Text(!radio.fetchNote.isEmpty ? radio.fetchNote : n > 0 ? "\(n.formatted()) radios known by name. Get the list again now and then: it grows every day." : "Shows who is talking on amateur DMR, from the public list of RadioID.net. About 17 MB.")
                        .font(.system(size: 11)).foregroundStyle(Ink.dim).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if radio.fetching { ProgressView().controlSize(.small) } else { Act(n > 0 ? "Update" : "Get the list") { radio.fetchCallsigns() } }
            }
            .frame(minHeight: 58, alignment: .top)
        }
    }
}

struct Help: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 360), spacing: 10, alignment: .top)], spacing: 10) {
                ForEach(Array(radio.r.helpTitles.enumerated()), id: \.offset) { i, title in
                    Card {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.amber)
                            Facts(facts: radio.r.helpPage(i))
                        }
                        .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("On the Mac").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.amber)
                        ForEach([("Click the spectrum", "Tune to the signal or channel there"), ("Drag", "Tune along with the pointer"), ("Scroll", "Tune by steps"), ("Pinch, or ⌥ scroll", "Zoom"), ("Scroll over a digit", "Change that digit"), ("Double-click a row", "Open it")], id: \.0) { k, v in
                            HStack(alignment: .firstTextBaseline) { Text(k).foregroundStyle(Ink.dim).frame(width: 130, alignment: .leading); Text(v).foregroundStyle(Ink.text) }.font(.system(size: 12))
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
                }
            }
            .padding(14)
        }
    }
}

import SwiftUI

// ---- bookmarks, a list for each label, and history (follows draw_saved)

/// A row of lists to choose from, as the original's tab row.
private struct Tabs: View {
    let names: [(String, Color)], picked: Int, pick: (Int) -> Void
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Array(names.enumerated()), id: \.offset) { i, t in
                    Button { pick(i) } label: {
                        Text(t.0).font(.system(size: 12, weight: i == picked ? .semibold : .regular)).foregroundStyle(i == picked ? Ink.ink : t.1)
                            .padding(.horizontal, 10).frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 12).fill(i == picked ? t.1 : t.1.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
        }
        .scrollIndicators(.never)
    }
}

struct Saved: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, some = !radio.saved.isEmpty
        VStack(spacing: 0) {
            Strip()
            Tabs(names: radio.savedTabs.map { ($0.count < 0 ? $0.name : "\($0.name) \($0.count)", Color(hex: $0.rgb)) }, picked: r.savedTab) { i in radio.act { $0.savedTab = i } }
            Bar {
                Text("\(r.history ? "History" : "Bookmarks") at \(r.place)").font(.system(size: 12)).foregroundStyle(Ink.dim)
                Act("Places", key: "G") { radio.key("g") }
                Spacer()
                if some {
                    Act("Listen", key: "Enter", on: true) { radio.press(.enter) }
                    Act("Busy hours", key: "B") { radio.key("b") }
                    if r.history { Act("Bookmark", key: "K") { radio.key("k") } } else {
                        Act("Label", key: "T") { radio.key("t") }
                        Act("Alert", key: "A") { radio.key("a") }
                        Act(r.scanningBookmarks ? "Stop" : r.labelOpen ? "Scan these" : "Scan", key: "M", on: r.scanningBookmarks, ink: Ink.mint) { radio.key("m") }
                        Act("Skip", key: "S") { radio.key("s") }
                        Act("First", key: "P") { radio.key("p") }
                        Act("Name", key: "R") { radio.key("r") }
                        Act("Delete", key: "D D") { radio.key("d") }
                    }
                }
                if !r.history { Act("What to scan", key: "W") { radio.key("w") } }
            }
            if !some { Nothing(title: r.history ? "Nothing heard yet" : "No bookmarks yet", note: r.savedEmpty) } else {
                Rows(items: radio.saved, id: \.row, picked: r.pickedSaved, pick: { s in radio.act { $0.pickedSaved = s.row } }, open: { s in radio.act { $0.pickedSaved = s.row }; radio.press(.enter) }) { s in
                    HStack(spacing: 12) {
                        Text(s.freqText).font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(s.sitting ? (s.talking ? Ink.mint : Ink.sky) : Ink.amber).frame(width: 90, alignment: .trailing)
                        Text(s.name).font(.system(size: 13)).foregroundStyle(s.skipped ? Ink.dim : Ink.text).lineLimit(1)
                        if !s.labels.isEmpty { Text(s.labels).font(.system(size: 12)).foregroundStyle(Color(hex: s.labelRgb)).lineLimit(1) }
                        if s.alert { Image(systemName: "bell.fill").font(.system(size: 11)).foregroundStyle(Ink.amber).help("Alert: you are told when it comes on the air") }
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

// ---- the log: recordings and messages, kept by frequency (follows draw_log)

struct Log: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        VStack(spacing: 0) {
            Strip()
            Bar {
                Text("Log").font(.system(size: 15, weight: .semibold)).foregroundStyle(Ink.text)
                if r.logHere { Text(r.logFreqText).font(.system(size: 15, weight: .medium)).monospacedDigit().foregroundStyle(Ink.amber) } else { Text("Every frequency").font(.system(size: 12)).foregroundStyle(Ink.dim) }
                Tag(text: r.logState, ink: r.logOn || r.logWriting ? Ink.rose : Ink.dim, filled: r.logOn || r.logWriting)
                Spacer()
                Act(r.logHere ? "Every frequency" : "This one", key: "A") { radio.act { $0.logEverywhere() } }
                Act(r.logOn ? "Turn off" : "Turn on", key: "Tab X") { radio.press(.tab); radio.key("x") }
            }
            if r.logHere && r.logList == 0 && radio.clips.isEmpty && !r.logOn {
                VStack(spacing: 14) {
                    Nothing(title: "Nothing is being saved", note: "Turn it on to keep what is said and sent on \(r.logFreqText). A red LOG mark shows on every screen while it is on.")
                        .frame(maxHeight: 120)
                    HStack { Act("Turn on here", key: "Enter", on: true) { radio.press(.enter) }; Act("For every frequency", key: "A") { radio.key("a") } }
                    if !radio.messages.isEmpty || r.logTabs.count > 1 { Act(r.logTabs.last ?? "Messages", key: "→") { radio.act { $0.logTab = 1 } } }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Tabs(names: r.logTabs.map { ($0, Ink.amber) }, picked: r.logTab) { i in radio.act { $0.logTab = i } }
                switch r.logList {
                case 2: Groups()
                case 1: Notes()
                default: Recordings()
                }
            }
        }
    }
}

private struct Recordings: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        if radio.clips.isEmpty { Nothing(title: "Nobody has talked yet", note: "Each time someone talks it is kept here, to play back. Radio stations, data and encrypted calls are left out.") } else {
            Bar {
                Text("\(radio.clips.count) kept, \(r.unheard) new, \(r.clipsSize)").font(.system(size: 12)).foregroundStyle(Ink.dim)
                if r.playingClip != 0 { ProgressView(value: Double(r.playProgress)).tint(Ink.mint).frame(width: 160) }
                Spacer()
                Act(r.playingClip != 0 ? "Stop" : "Play", key: "Enter", on: true, ink: Ink.mint) { radio.press(.enter) }
                Act("Play new", key: "P") { radio.key("p") }
                Act("Tune there", key: "T") { radio.key("t") }
                Act("Delete", key: "D") { radio.key("d") }
            }
            Rows(items: radio.clips, id: \.row, picked: r.pickedRow, pick: { c in radio.act { $0.pickedRow = c.row } }, open: { c in radio.act { $0.pickedRow = c.row }; radio.press(.enter) }) { c in
                HStack(spacing: 12) {
                    Circle().fill(c.heard ? .clear : Ink.mint).frame(width: 7, height: 7).help(c.heard ? "" : "Not heard yet")
                    Text(c.when).foregroundStyle(Ink.dim).frame(width: 90, alignment: .leading)
                    if !r.logHere { Text(c.freqText).foregroundStyle(Ink.amber).frame(width: 80, alignment: .trailing) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.who).font(.system(size: 13, weight: .medium)).foregroundStyle(c.playing ? Ink.mint : c.heard ? Ink.dim : Ink.text).lineLimit(1)
                        if !c.extra.isEmpty { Text(c.extra).font(.system(size: 11)).foregroundStyle(Ink.dim).lineLimit(1) }
                    }
                    Spacer()
                    Loudness(values: floats(c.shape), played: c.playing ? r.playProgress : 1, ink: c.playing ? Ink.mint : Ink.dim)
                        .frame(width: 120, height: 22)
                    Text(c.length).foregroundStyle(c.playing ? Ink.mint : Ink.dim).frame(width: 44, alignment: .trailing)
                }
                .font(.system(size: 13)).monospacedDigit()
            }
        }
    }
}

/// A recording's loudness along its length, played part in colour.
private struct Loudness: View {
    let values: [Float], played: Float, ink: Color
    var body: some View {
        Canvas { g, size in
            let v = values.isEmpty ? [Float](repeating: 0.2, count: 24) : values, w = size.width / CGFloat(v.count)
            for (i, x) in v.enumerated() {
                let h = max(2, size.height * CGFloat(x))
                g.fill(Path(roundedRect: CGRect(x: CGFloat(i) * w, y: (size.height - h) / 2, width: max(1, w - 2), height: h), cornerRadius: 1),
                       with: .color(Float(i) / Float(v.count) <= played ? ink : Ink.line))
            }
        }
    }
}

private struct Notes: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r, row = r.pickedRow
        if radio.messages.isEmpty {
            Nothing(title: "Nothing decoded yet", note: "Frequencies that carry readable data: 433.92 for weather sensors, 144.800 for APRS, 162.025 for ships, 131.725 in AM for aircraft, 145.800 for space station pictures, pagers around 466, weather balloons near 403.")
        } else {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Bar {
                        Text(radio.messages.count == 1 ? "1 message" : "\(radio.messages.count) messages").font(.system(size: 12)).foregroundStyle(Ink.dim)
                        Spacer()
                        Act("Tune there", key: "T") { radio.key("t") }
                        Act("Delete", key: "D") { radio.key("d") }
                    }
                    Rows(items: radio.messages, id: \.row, picked: row, pick: { m in radio.act { $0.pickedRow = m.row } }, open: { m in radio.act { $0.pickedRow = m.row } }) { m in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(m.from).foregroundStyle(Ink.sky).fontWeight(.medium)
                                Spacer()
                                if !r.logHere { Text(m.freqText).foregroundStyle(Ink.dim) }
                                Text(m.kind).foregroundStyle(Ink.dim)
                                Text(m.when).foregroundStyle(Ink.dim)
                            }
                            .font(.system(size: 12)).monospacedDigit()
                            Text(m.text).font(.system(size: 13)).foregroundStyle(Ink.text).lineLimit(1)
                        }
                    }
                }
                if radio.messages.indices.contains(row) {
                    let m = radio.messages[row]
                    Side(width: 400) {
                        Text(m.from).font(.system(size: 18, weight: .semibold)).foregroundStyle(Ink.amber)
                        Text("\(m.kind), \(m.freqText) MHz, \(m.when)").font(.system(size: 12)).foregroundStyle(Ink.dim)
                        Text(m.state).font(.system(size: 11)).foregroundStyle(Ink.dim)
                        if m.hasPicture, let p = radio.picture {
                            Image(decorative: p, scale: 1).resizable().aspectRatio(CGFloat(m.aspect > 0 ? 1 / m.aspect : 1.25), contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 6))
                            if m.progress < 1 { ProgressView(value: Double(m.progress)).tint(Ink.amber) }
                            HStack {
                                if !m.state.hasPrefix("saved") && m.progress >= 1 { Act("Save picture", key: "S") { radio.act { r in r.press(.enter, character: 0, repeated: false, held: 0); r.type("s") } } }
                                Act("Show in Finder") { NSWorkspace.shared.open(radio.folder.appendingPathComponent("pictures")) }
                            }
                        } else {
                            Text(m.text).font(.system(size: 14)).foregroundStyle(Ink.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

private struct Groups: View {
    @EnvironmentObject var radio: Radio
    var body: some View {
        let r = radio.r
        if radio.groups.isEmpty { Nothing(title: "Nothing kept yet", note: "Every frequency with recordings or messages gets a line here.") } else {
            Bar {
                Text("Each frequency, with the hours of the day it was heard, 0 to 24 h").font(.system(size: 12)).foregroundStyle(Ink.dim)
                Spacer()
                Act("Open", key: "Enter", on: true) { radio.press(.enter) }
                Act("Tune there", key: "T") { radio.key("t") }
                Act("Delete", key: "D D") { radio.key("d") }
            }
            Rows(items: radio.groups, id: \.row, picked: r.pickedRow, pick: { g in radio.act { $0.pickedRow = g.row } }, open: { g in radio.act { $0.pickedRow = g.row }; radio.press(.enter) }) { g in
                HStack(spacing: 12) {
                    Text(g.freqText).font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(Ink.amber).frame(width: 80, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(g.name).font(.system(size: 13)).foregroundStyle(Ink.text).lineLimit(1)
                        Text(g.counts).font(.system(size: 11)).foregroundStyle(Ink.dim)
                    }
                    Spacer()
                    let most = max(1, g.hours.map(\.intValue).max() ?? 1)
                    HStack(alignment: .bottom, spacing: 1) {
                        ForEach(0..<24, id: \.self) { h in
                            let n = g.hours[h].intValue
                            RoundedRectangle(cornerRadius: 1).fill(n > 0 ? Ink.violet : Ink.line).frame(width: 4, height: n > 0 ? CGFloat(3 + n * 17 / most) : 1)
                        }
                    }
                    .frame(height: 22, alignment: .bottom)
                    Tag(text: g.kind, ink: Ink.of(g.ink), filled: true).frame(width: 70, alignment: .trailing)
                }
            }
        }
    }
}


import AppKit
import SwiftUI

/// The one radio, moved on 60 times a second. Views read it directly and are drawn anew when
/// `beat` changes: often enough to look alive, not on every tick.
@MainActor final class Radio: ObservableObject {
    let r: SDRRadio
    let settings: UserDefaults
    @Published private(set) var beat = 0
    @Published var helpPage = 0

    // The long lists are put together only while they are on screen, and not on every beat.
    private(set) var hits: [SDRHit] = [], saved: [SDRSaved] = [], savedTabs: [SDRTab] = [], marks: [SDRMark] = []
    private(set) var stations: [SDRStation] = [], rows: [SDRRow] = [], more: [SDRRow] = []
    private(set) var messages: [SDRMessage] = [], clips: [SDRClip] = [], groups: [SDRGroup] = []
    let bands: [SDRBand]
    private(set) var picture: CGImage?, sky: CGImage?, listening: CGImage?, past: CGImage?
    private var pictureOf: (Int, Float) = (-1, 0), skyLines = -1

    private var timer: Timer?
    private var beaten = 0.0, listed = 0.0, due = false
    private var awake: NSObjectProtocol?, screenOn = false
    private var watching: [NSObjectProtocol] = []
    private var over = false
    let started = Date()
    var folder: URL { URL(fileURLWithPath: r.folder) }

    init(_ launch: Launch) {
        settings = launch.settings
        r = SDRRadio(folder: launch.folder, simulated: launch.simulated, sound: launch.sound, callsigns: Bundle.main.path(forResource: "dmrids", ofType: "txt"))
        bands = r.bands
        if settings.object(forKey: "gain") != nil { r.setGain(settings.integer(forKey: "gain"), automatic: false) }
        r.setDirectSampling(settings.bool(forKey: "direct"))
        // Power up the antenna cable is never switched on by itself: it can harm what is connected now.
        let t = Timer(timeInterval: 1 / 60.0, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.002
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // "Sound with screen off": the original's screen going off is the display sleeping, or the Mac locked.
        let ws = NSWorkspace.shared.notificationCenter, dn = DistributedNotificationCenter.default()
        for (centre, name, on) in [(ws, NSWorkspace.screensDidSleepNotification, true), (ws, NSWorkspace.screensDidWakeNotification, false),
                                   (dn, Notification.Name("com.apple.screenIsLocked"), true), (dn, Notification.Name("com.apple.screenIsUnlocked"), false)] {
            watching.append(centre.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.behind(on) } })
        }
        refresh()
    }

    private func behind(_ on: Bool) {
        if over { return }
        r.behind(on)
        refresh()
    }

    private func tick() {
        if over { return }
        if r.tick() { due = true }
        if r.wantsToQuit { return NSApp.terminate(nil) }
        let now = ProcessInfo.processInfo.systemUptime
        if due && now - beaten > 0.075 { refresh() }
        // While the radio runs the Mac stays awake; with "Stays on" in Options the display too.
        if r.keepAwake != (awake != nil) || (awake != nil && r.keepScreenOn != screenOn) {
            if let a = awake { ProcessInfo.processInfo.endActivity(a); awake = nil }
            if r.keepAwake {
                screenOn = r.keepScreenOn
                awake = ProcessInfo.processInfo.beginActivity(options: screenOn ? [.userInitiated, .idleSystemSleepDisabled, .idleDisplaySleepDisabled] : [.userInitiated, .idleSystemSleepDisabled], reason: "Receiving")
            }
        }
    }

    func refresh(lists: Bool = false) {
        if over { return }
        let now = ProcessInfo.processInfo.systemUptime
        beaten = now
        due = false
        if lists || now - listed > 0.4 {
            listed = now
            marks = r.marks
            switch r.view {
            case .discover: hits = r.hits
            case .map: stations = r.stations
            case .scan: rows = r.scanChannels; more = r.scanStops
            case .lists: rows = r.lists
            case .alerts: rows = r.alerts
            case .deep: rows = r.deepRows
            case .stats: rows = r.stats
            case .places: rows = r.places
            case .past: past = r.pastEmpty ? nil : r.copyPast()
            case .saved: savedTabs = r.savedTabs; saved = r.saved
            case .log:
                switch r.logList {
                case 1: messages = r.messages
                case 2: groups = r.groups
                default: clips = r.clips
                }
            case .sky:
                if r.skyLines != skyLines { skyLines = r.skyLines; sky = r.copySkyPicture() }
            default: break
            }
            if r.view == .log && r.logList == 1 {
                let row = r.pickedRow
                let m = messages.indices.contains(row) && messages[row].hasPicture ? messages[row] : nil
                if let m, pictureOf != (row, m.progress) || picture == nil { picture = r.copyPicture(row); pictureOf = (row, m.progress) }
                if m == nil { picture = nil }
            }
        }
        // The listening screen moves with the sound, so it is drawn on every beat.
        listening = r.view == .explore && !r.waterfallOnly && r.connected && !r.deepOn ? r.copyListening(3) : nil
        beat &+= 1
    }

    /// Does something and shows the result at once.
    func act(_ what: (SDRRadio) -> Void) {
        if over { return }
        what(r)
        refresh(lists: true)
    }
    func key(_ c: String) { act { $0.type(c) } }
    func press(_ k: SDRKey) { act { $0.press(k, character: 0, repeated: false, held: 0) } }
    func value<T>(_ get: @escaping (SDRRadio) -> T, _ set: @escaping (SDRRadio, T) -> Void) -> Binding<T> {
        Binding(get: { get(self.r) }, set: { v in self.act { set($0, v) } })
    }

    var gain: Binding<Int> {  // -1000: automatic
        Binding(get: { self.settings.object(forKey: "gain") == nil ? -1000 : self.settings.integer(forKey: "gain") }, set: { v in
            if v == -1000 { self.settings.removeObject(forKey: "gain") } else { self.settings.set(v, forKey: "gain") }
            self.act { $0.setGain(v, automatic: v == -1000) }
        })
    }
    @Published var biasTee = false { didSet { act { $0.setBiasTee(biasTee) } } }
    var shortWave: Binding<Bool> {
        Binding(get: { self.settings.bool(forKey: "direct") }, set: { v in
            self.settings.set(v, forKey: "direct")
            self.act { $0.setDirectSampling(v) }
        })
    }

    /// The public list of DMR radios, straight from RadioID.net to this person's folder.
    @Published private(set) var fetching = false
    @Published private(set) var fetchNote = ""
    func fetchCallsigns() {
        if fetching { return }
        fetching = true
        fetchNote = ""
        let radio = r
        Task {
            var ok = false
            if let (file, answer) = try? await URLSession.shared.download(from: URL(string: "https://radioid.net/static/user.csv")!), (answer as? HTTPURLResponse)?.statusCode == 200 {
                ok = await Task.detached { radio.useCallsigns(file.path) }.value
                try? FileManager.default.removeItem(at: file)
            }
            fetching = false
            fetchNote = ok ? "" : "It didn't come through. Try again later."
        }
    }

    func finish() {
        if over { return }
        over = true
        timer?.invalidate()
        for w in watching { NSWorkspace.shared.notificationCenter.removeObserver(w); DistributedNotificationCenter.default().removeObserver(w) }
        r.finish()
    }
    var finished: Bool { over }
}

/// How the app was started. The options are for trying it out without a dongle, and for the tests.
struct Launch {
    var simulated = false, sound = true, script: String?, size: CGSize?
    var folder = "", settings = UserDefaults.standard

    init() {
        let a = Array(CommandLine.arguments.dropFirst())
        let env = ProcessInfo.processInfo.environment
        folder = env["SDR_DATA_DIR"] ?? ""
        var i = 0
        func next() -> String { i += 1; return i < a.count ? a[i] : "" }
        while i < a.count {
            switch a[i] {
            case "--sim": simulated = true
            case "--silent": sound = false
            case "--data": folder = next()
            case "--script": script = next()
            case "--size":
                let p = next().split(separator: "x").compactMap { Double($0) }
                if p.count == 2 { size = CGSize(width: p[0], height: p[1]) }
            default: break
            }
            i += 1
        }
        if folder.isEmpty {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            // What a pretend receiver hears stays out of the real bookmarks and history.
            folder = base.appendingPathComponent(simulated ? "SDR Pro (simulated)" : "SDR Pro").path
        }
        if simulated || script != nil { settings = UserDefaults(suiteName: "sdrpro.trial") ?? .standard }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    }
}

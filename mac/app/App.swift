import SwiftUI

@main struct SDRProApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    init() {
        // Otherwise macOS takes our options for files to open, and then shows no window.
        UserDefaults.standard.register(defaults: ["NSTreatUnknownArgumentsAsOpen": "NO"])
    }
    var body: some Scene {
        Window("SDR Pro", id: "main") {
            Main().environmentObject(delegate.radio)
                .frame(minWidth: 1160, minHeight: 700)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1440, height: 900)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) { Button("SDR Pro Help") { delegate.radio.act { $0.view = .help } } }
            CommandMenu("Radio") {
                let radio = delegate.radio
                Button("Identify This Signal") { radio.act { $0.identify() } }.keyboardShortcut("i")
                Button("Save a Bookmark") { radio.act { $0.bookmark() } }.keyboardShortcut("d")
                Button("Start or Stop Recording") { radio.act { $0.record() } }.keyboardShortcut("r")
                Button("Dual Watch On or Off") { radio.act { $0.toggleDual() } }.keyboardShortcut("u")
                Divider()
                Button("Seek Up") { radio.act { $0.seek(1) } }.keyboardShortcut(.upArrow)
                Button("Seek Down") { radio.act { $0.seek(-1) } }.keyboardShortcut(.downArrow)
                Divider()
                Button("Show Recordings and Pictures") { NSWorkspace.shared.open(radio.folder) }
            }
        }
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    let launch = Launch()
    lazy var radio = Radio(launch)
    private var keys: Any?
    private var escape: Date?

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        keys = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [unowned self] e in
            nonisolated(unsafe) let event = e
            return MainActor.assumeIsolated { self.key(event) } ? nil : e
        }
        if let script = launch.script { Task { await Script(radio).run(script, size: launch.size) } }
        else if let size = launch.size { DispatchQueue.main.async { NSApp.windows.first?.setContentSize(size) } }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) {
        radio.finish()
        UserDefaults.standard.synchronize()
        // Everything is saved and the radio is gone. Leave before a view asks it for something once more.
        fflush(stdout)
        _exit(0)
    }

    /// Every key does what it does on the original.
    private func key(_ e: NSEvent) -> Bool {
        if !e.modifierFlags.isDisjoint(with: [.command, .control]) || e.window?.firstResponder is NSTextView || e.window is NSPanel { return false }
        let known: [UInt16: SDRKey] = [126: .up, 125: .down, 123: .left, 124: .right, 36: .enter, 76: .enter, 53: .esc, 51: .backspace, 48: .tab]
        let k = known[e.keyCode]
        if k == .esc && !e.isARepeat && e.type == .keyDown { escape = Date() }
        let held = k == .esc ? Int(-(escape?.timeIntervalSinceNow ?? 0) * 1000) : 0
        if e.type == .keyUp {
            if k == .esc { radio.act { $0.release(.esc, held: held) } }
            return k != nil
        }
        if let k {
            radio.act { $0.press(k, character: 0, repeated: e.isARepeat, held: held) }
            return true
        }
        guard let c = e.characters?.utf16.first, c >= 32, c < 127 else { return false }
        radio.act { $0.press(.char, character: c, repeated: e.isARepeat, held: 0) }
        return true
    }
}

/// Drives the app from the command line, for tests and pictures:
///     --script "wait 3000; key d; type 96.5; enter; shot out.png; quit"
@MainActor struct Script {
    let radio: Radio
    init(_ r: Radio) { radio = r }

    func run(_ text: String, size: CGSize?) async {
        var found: NSWindow?
        for _ in 0..<50 where found == nil {
            try? await Task.sleep(for: .milliseconds(200))
            found = NSApp.windows.first { $0.contentView != nil && !($0 is NSPanel) && $0.isVisible }
        }
        guard let w = found else { print("no window", NSApp.windows.map { "\(type(of: $0)) \($0.isVisible) \($0.frame)" }); fflush(stdout); return NSApp.terminate(nil) }
        w.makeKeyAndOrderFront(nil)
        if let size { w.setContentSize(size) }
        let named: [String: (String, UInt16)] = ["up": ("\u{F700}", 126), "down": ("\u{F701}", 125), "left": ("\u{F702}", 123), "right": ("\u{F703}", 124), "enter": ("\r", 36), "esc": ("\u{1B}", 53), "tab": ("\t", 48)]
        for step in text.split(separator: ";") {
            let p = step.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1).map(String.init)
            guard let what = p.first else { continue }
            let arg = p.count > 1 ? p[1] : ""
            switch what {
            case "wait": try? await Task.sleep(for: .milliseconds(Int(arg) ?? 0))
            case "key", "type":  // as if really pressed
                for c in arg { press(w, String(c), 0) }
                try? await Task.sleep(for: .milliseconds(60))
            case "click", "drag", "scroll":  // in points from the top left; drag: to a second place; scroll: by some lines
                let v = arg.split(separator: " ").compactMap { Double($0) }
                if v.count >= 2 { mouse(w, what, v) }
                try? await Task.sleep(for: .milliseconds(100))
            case "tune": radio.act { $0.tune((Double(arg) ?? 0) * 1e6) }
            case "view": radio.act { $0.view = SDRView(rawValue: Int(arg) ?? 0) ?? .explore }
            case "sweep": radio.act { $0.sweepBand(Int(arg) ?? 0) }
            case "band": radio.act { $0.pickedBand = Int(arg) ?? 0 }
            case "callsigns": radio.fetchCallsigns()
            case "say":
                let r = radio.r
                print("view \(r.rawView) freq \(Int(r.freq)) mode \(r.mode) snr \(Int(r.snr)) open \(r.open) lost \(r.lost) hits \(r.hits.count) messages \(r.messages.count) unread \(r.unread) saved \(r.saved.count) clips \(r.clips.count) covered \(r.covered) rows \(r.waterfallWritten) connected \(r.connected) callsigns \(r.callsigns) station \"\(r.station)\" toast \"\(r.toast ?? "")\"")
                fflush(stdout)
            case "shot":
                radio.refresh(lists: true)
                try? await Task.sleep(for: .milliseconds(200))
                if !shoot(w, arg) { print("shot failed: \(arg)") }
            case "quit": NSApp.terminate(nil)
            default:
                if let k = named[what] { press(w, k.0, k.1) } else { print("unknown step: \(what)") }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func press(_ w: NSWindow, _ c: String, _ code: UInt16) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: code == 0 ? 200 : code) { NSApp.postEvent(e, atStart: false) }
        }
    }

    private func mouse(_ w: NSWindow, _ what: String, _ v: [Double]) {
        let height = w.contentView?.bounds.height ?? 0
        func send(_ type: NSEvent.EventType, _ x: Double, _ y: Double) {
            if let e = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { NSApp.postEvent(e, atStart: false) }
        }
        if what == "scroll" {
            let view = w.contentView?.hitTest(CGPoint(x: v[0], y: height - v[1]))
            if let c = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: Int32(v.count > 2 ? v[2] : 1), wheel2: 0, wheel3: 0), let e = NSEvent(cgEvent: c) { view?.scrollWheel(with: e) }
            return
        }
        send(.leftMouseDown, v[0], v[1])
        if what == "drag", v.count > 3 { for i in 1...8 { send(.leftMouseDragged, v[0] + (v[2] - v[0]) * Double(i) / 8, v[1] + (v[3] - v[1]) * Double(i) / 8) } }
        send(.leftMouseUp, what == "drag" && v.count > 3 ? v[2] : v[0], what == "drag" && v.count > 3 ? v[3] : v[1])
    }

    /// The app's own window only.
    private func shoot(_ w: NSWindow, _ path: String) -> Bool {
        typealias Take = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return false }
        guard let image = unsafeBitCast(f, to: Take.self)(.null, 8, UInt32(w.windowNumber), 1)?.takeRetainedValue() else { return false }
        let rep = NSBitmapImageRep(cgImage: image)
        return (try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))) != nil
    }
}

import SwiftUI

/// The original's colours, on a larger screen.
enum Ink {
    static let ink = Color(hex: 0x0B1020), panel = Color(hex: 0x141B32), raised = Color(hex: 0x1D2748), line = Color(hex: 0x283252)
    static let text = Color(hex: 0xFFF1D6), dim = Color(hex: 0x9AA3C2)
    static let amber = Color(hex: 0xFFB02E), rose = Color(hex: 0xFF5D73), mint = Color(hex: 0x5FE0B0), sky = Color(hex: 0x6FB7FF)
    static let violet = Color(hex: 0xB9A2FF), coral = Color(hex: 0xFF9A7A), teal = Color(hex: 0x4FD0DE)

    static func of(_ ink: SDRInk) -> Color {
        switch ink {
        case .dim: return dim
        case .amber: return amber
        case .rose: return rose
        case .mint: return mint
        case .sky: return sky
        case .violet: return violet
        case .coral: return coral
        case .teal: return teal
        default: return text
        }
    }
}

extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    var cg: CGColor { NSColor(self).cgColor }
}

func mhz(_ hz: Double, _ digits: Int = 4) -> String { String(format: "%.\(digits)f", hz / 1e6) }

func hertz(_ hz: Double) -> String {
    let a = abs(hz)
    if a >= 1e6 { return String(format: "%.4g MHz", hz / 1e6) }
    if a >= 1e3 { return String(format: "%.4g kHz", hz / 1e3) }
    return String(format: "%.0f Hz", hz)
}

/// A key of the original, shown beside what it does.
struct KeyCap: View {
    let key: String
    init(_ key: String) { self.key = key }
    var body: some View {
        Text(key).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(Ink.dim).fixedSize()
            .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 17)
            .background(RoundedRectangle(cornerRadius: 4).fill(Ink.ink)).overlay(RoundedRectangle(cornerRadius: 4).stroke(Ink.line))
            .accessibilityHidden(true)
    }
}

struct Act: View {
    let title: String, key: String?, on: Bool, ink: Color, run: () -> Void
    init(_ title: String, key: String? = nil, on: Bool = false, ink: Color = Ink.amber, run: @escaping () -> Void) {
        self.title = title
        self.key = key
        self.on = on
        self.ink = ink
        self.run = run
    }
    var body: some View {
        Button(action: run) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(on ? Ink.ink : Ink.text).lineLimit(1).fixedSize()
                if let key { KeyCap(key) }
            }
            .padding(.horizontal, 10).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 7).fill(on ? ink : Ink.raised))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 10).fill(Ink.panel))
    }
}

struct Tag: View {
    let text: String, ink: Color, filled: Bool
    var body: some View {
        Text(text).font(.system(size: 10, weight: .bold)).foregroundStyle(filled ? Ink.ink : ink)
            .padding(.horizontal, 7).frame(height: 18)
            .background(RoundedRectangle(cornerRadius: 5).fill(filled ? ink : ink.opacity(0.14)))
            .fixedSize()
    }
}

/// The original's small screen, 320 by 170, as RGBA.
func smallImage(_ data: Data) -> CGImage? {
    guard data.count == 320 * 170 * 4, let provider = CGDataProvider(data: data as CFData) else { return nil }
    return CGImage(width: 320, height: 170, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 1280, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
}

struct Nothing: View {
    let title: String, note: String
    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.text)
            Text(note).font(.system(size: 13)).foregroundStyle(Ink.dim).multilineTextAlignment(.center).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Facts: View {
    let facts: [SDRFact]
    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 5) {
            ForEach(Array(facts.enumerated()), id: \.offset) { _, f in
                GridRow {
                    Text(f.title).foregroundStyle(Ink.dim)
                    Text(f.text).foregroundStyle(Ink.text).textSelection(.enabled).gridColumnAlignment(.leading)
                }
                .font(.system(size: 12))
            }
        }
    }
}

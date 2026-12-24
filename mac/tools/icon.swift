// The app's icon at every size macOS wants, from the project's logo:  icon.swift LOGO.svg OUT.iconset
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let logo = NSImage(contentsOfFile: args[1]) else { fatalError("no logo") }
try? FileManager.default.createDirectory(atPath: args[2], withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current!.imageInterpolation = .high
        // macOS icons keep a margin of about a tenth; the logo has 4 of its own in 100.
        let inset = Double(px) * 0.06
        logo.draw(in: NSRect(x: inset, y: inset, width: Double(px) - 2 * inset, height: Double(px) - 2 * inset))
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(args[2])/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}

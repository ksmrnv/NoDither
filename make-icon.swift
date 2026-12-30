// Build with: xcrun swift make-icon.swift NoDither.iconset
import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(r)/255, green: CGFloat(g)/255, blue: CGFloat(b)/255, alpha: 1)
}

func render(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let scale = CGFloat(pixels) / 1024
    let tiny = pixels <= 32
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let cg = context.cgContext
    cg.scaleBy(x: scale, y: scale)
    cg.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))

    func round(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }
    func shadow(_ p: NSBezierPath, _ offset: CGFloat, _ blur: CGFloat, _ opacity: CGFloat) {
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -offset * scale), blur: blur * scale,
                     color: NSColor.black.withAlphaComponent(opacity).cgColor)
        rgb(12, 24, 80).setFill()
        p.fill()
        cg.restoreGState()
    }

    // Continuous corners, with a transparent margin around the tile.
    let tile = NSBezierPath()
    for i in 0..<384 {
        let t = CGFloat(i) * .pi / 192
        func corner(_ v: CGFloat) -> CGFloat { 512 + 412 * copysign(pow(abs(v), 0.41), v) }
        let point = NSPoint(x: corner(cos(t)), y: corner(sin(t)))
        if i == 0 { tile.move(to: point) } else { tile.line(to: point) }
    }
    tile.close()
    shadow(tile, 12, 24, 0.30)
    NSGradient(colors: [rgb(56, 168, 255), rgb(32, 91, 233), rgb(42, 44, 170), rgb(29, 22, 107)])!
        .draw(in: tile, angle: -72)
    NSColor.white.withAlphaComponent(0.26).setStroke()
    tile.lineWidth = 3
    tile.stroke()

    let monitor = round(208, 344, 608, 420, 58)
    monitor.append(round(480, 266, 64, 106, 20))
    monitor.append(round(376, 238, 272, tiny ? 54 : 44, 22))
    shadow(monitor, 12, 24, 0.35)
    NSGradient(starting: .white, ending: rgb(213, 233, 255))!.draw(in: monitor, angle: -90)
    let inset: CGFloat = tiny ? 54 : 40
    let screen = round(208 + inset, 344 + inset, 608 - 2*inset, 420 - 2*inset, 24)
    NSGradient(starting: rgb(28, 93, 204), ending: rgb(17, 26, 107))!.draw(in: screen, angle: -74)

    // One oscillation tapering into a steady horizontal line.
    let signal = NSBezierPath()
    signal.move(to: NSPoint(x: 308, y: 554))
    for (x, y): (CGFloat, CGFloat) in [(380, 636), (466, 472), (552, 554)] {
        let a = signal.currentPoint
        let dx = (x - a.x) * 0.47
        signal.curve(to: NSPoint(x: x, y: y), controlPoint1: NSPoint(x: a.x + dx, y: a.y),
                     controlPoint2: NSPoint(x: x - dx, y: y))
    }
    signal.line(to: NSPoint(x: 716, y: 554))
    signal.lineWidth = tiny ? 51 : 38
    signal.lineCapStyle = .round
    rgb(86, 255, 212).setStroke()
    signal.stroke()
    return bitmap.representation(using: .png, properties: [:])!
}

// Write the native PNG-based ICNS container as well as an editable iconset.
func chunk(_ type: String, _ payload: Data) -> Data {
    var length = UInt32(payload.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: &length) { Data($0) } + payload
}
var icons = Data()
for (size, standard, retina) in [(16,"icp4","ic11"), (32,"icp5","ic12"), (128,"ic07","ic13"),
                                  (256,"ic08","ic14"), (512,"ic09","ic10")] {
    for (scale, type) in [(1, standard), (2, retina)] {
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        let png = render(size * scale)
        try png.write(to: directory.appendingPathComponent(name))
        icons.append(chunk(type, png))
    }
}
let output = directory.deletingPathExtension().appendingPathExtension("icns")
try chunk("icns", icons).write(to: output)

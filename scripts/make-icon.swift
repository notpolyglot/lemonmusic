// Renders the LemonMusic app icon: a vinyl record whose centre label is a
// lemon slice, with a leaf, on the Lemon collection's Mediterranean-blue tile.
//
// Usage:
//   swift scripts/make-icon.swift <output-dir>            → <output-dir>/AppIcon.iconset
//   swift scripts/make-icon.swift <output-dir> --preview  → also <output-dir>/icon-preview.png (1024px)
import AppKit

let args = CommandLine.arguments
let out = URL(fileURLWithPath: args.count > 1 ? args[1] : "target")
let wantPreview = args.contains("--preview")

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func shadow(_ c: NSColor, blur: CGFloat, y: CGFloat) {
    let s = NSShadow()
    s.shadowColor = c
    s.shadowBlurRadius = blur
    s.shadowOffset = NSSize(width: 0, height: y)
    s.set()
}

/// The shared Lemon tile: Mediterranean-blue gradient with a soft top highlight.
func drawTile() {
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let path = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    shadow(color(0x000000, 0.28), blur: 28, y: -12)
    color(0x2F86D6).setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [color(0x6CC6F5), color(0x2F86D6), color(0x1F63B8)],
               atLocations: [0, 0.55, 1], colorSpace: .sRGB)!.draw(in: path, angle: -90)
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    NSGradient(colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)])!
        .draw(in: NSRect(x: 100, y: 600, width: 824, height: 324), angle: -90)
    NSGraphicsContext.restoreGraphicsState()
}

/// The shared Lemon leaf, centred at `at`, rotated by `deg`.
func drawLeaf(at: NSPoint, deg: CGFloat, scale: CGFloat = 1) {
    NSGraphicsContext.saveGraphicsState()
    let xf = NSAffineTransform()
    xf.translateX(by: at.x, yBy: at.y)
    xf.rotate(byDegrees: deg)
    xf.scale(by: scale)
    xf.concat()
    let leaf = NSBezierPath()
    leaf.move(to: NSPoint(x: -120, y: 0))
    leaf.curve(to: NSPoint(x: 120, y: 0), controlPoint1: NSPoint(x: -60, y: 92), controlPoint2: NSPoint(x: 70, y: 82))
    leaf.curve(to: NSPoint(x: -120, y: 0), controlPoint1: NSPoint(x: 70, y: -82), controlPoint2: NSPoint(x: -60, y: -92))
    leaf.close()
    shadow(color(0x0B3D1A, 0.35), blur: 14, y: -6)
    color(0x3FA34D).setFill()
    leaf.fill()
    NSGradient(colors: [color(0x7DD36B), color(0x2E8B3E)])!.draw(in: leaf, angle: -70)
    let vein = NSBezierPath()
    vein.move(to: NSPoint(x: -105, y: 0))
    vein.curve(to: NSPoint(x: 105, y: 4), controlPoint1: NSPoint(x: -30, y: 10), controlPoint2: NSPoint(x: 40, y: 10))
    vein.lineWidth = 7
    vein.lineCapStyle = .round
    color(0xD9F5C8, 0.75).setStroke()
    vein.stroke()
    NSGraphicsContext.restoreGraphicsState()
}

func drawIcon() {
    drawTile()
    let c = NSPoint(x: 512, y: 500)
    let r: CGFloat = 300

    // Leaf tucked behind the top-right of the record.
    drawLeaf(at: NSPoint(x: c.x + 205, y: c.y + 250), deg: 32)

    // Record.
    let disc = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    NSGraphicsContext.saveGraphicsState()
    shadow(color(0x0B2A5C, 0.45), blur: 30, y: -14)
    color(0x16181D).setFill()
    disc.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [color(0x2A2E36), color(0x101216)])!.draw(in: disc, angle: -60)

    // Grooves.
    for i in 0..<9 {
        let gr = r - 22 - CGFloat(i) * 17
        let groove = NSBezierPath(ovalIn: NSRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2))
        groove.lineWidth = 2.5
        color(0xFFFFFF, i % 2 == 0 ? 0.07 : 0.04).setStroke()
        groove.stroke()
    }

    // Sheen: two soft light wedges across the vinyl.
    NSGraphicsContext.saveGraphicsState()
    disc.addClip()
    for angle in [CGFloat(40), 220] {
        let wedge = NSBezierPath()
        wedge.move(to: c)
        wedge.appendArc(withCenter: c, radius: r, startAngle: angle, endAngle: angle + 28)
        wedge.close()
        NSGradient(colors: [color(0xFFFFFF, 0.0), color(0xFFFFFF, 0.16)])!.draw(in: wedge, relativeCenterPosition: .zero)
    }
    NSGraphicsContext.restoreGraphicsState()

    // Lemon-slice label.
    let lr: CGFloat = 118
    let rind = NSBezierPath(ovalIn: NSRect(x: c.x - lr, y: c.y - lr, width: lr * 2, height: lr * 2))
    NSGradient(colors: [color(0xFFE066), color(0xF5B800)])!.draw(in: rind, angle: -90)
    let pith = NSBezierPath(ovalIn: NSRect(x: c.x - lr + 14, y: c.y - lr + 14, width: (lr - 14) * 2, height: (lr - 14) * 2))
    color(0xFFF8DC).setFill()
    pith.fill()
    let flesh = NSBezierPath(ovalIn: NSRect(x: c.x - lr + 26, y: c.y - lr + 26, width: (lr - 26) * 2, height: (lr - 26) * 2))
    NSGradient(colors: [color(0xFFF2A8), color(0xFFE170)])!.draw(in: flesh, angle: -90)
    color(0xFFFCEB).setStroke()
    for i in 0..<8 {
        let a = CGFloat(i) * .pi / 4
        let seg = NSBezierPath()
        seg.move(to: c)
        seg.line(to: NSPoint(x: c.x + cos(a) * (lr - 28), y: c.y + sin(a) * (lr - 28)))
        seg.lineWidth = 7
        seg.lineCapStyle = .round
        seg.stroke()
    }
    // Spindle hole.
    color(0x16181D).setFill()
    NSBezierPath(ovalIn: NSRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30)).fill()
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    ctx.cgContext.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = out.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
if wantPreview {
    try render(1024).write(to: out.appendingPathComponent("icon-preview.png"))
}
print(iconset.path)

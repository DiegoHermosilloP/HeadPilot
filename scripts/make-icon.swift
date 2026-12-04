// Draws HeadPilot's app icon and writes Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift   (run from the repo root)
//
// Motif: a head seen from above (white circle, pink "nose" showing which way it faces),
// earbuds on either side, and turning arcs, on a deep-blue squircle with a cyan halftone field.
import AppKit

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let ink = 0x0B3D91 as UInt32, cyan = 0x00A3D9 as UInt32, pink = 0xFF5CAE as UInt32, pale = 0xEEF6FF as UInt32

func drawIcon(size: Int) -> CGImage {
    let s = CGFloat(size) / 1024
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: s, y: s)

    // Squircle body on the macOS icon grid (824pt body inside a 1024 canvas).
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color(0x000000, 0.28))
    ctx.addPath(shape); ctx.setFillColor(color(ink)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                          colors: [color(0x1652B8), color(ink)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // Halftone dot field, densest toward the upper right.
    let step: CGFloat = 26
    var y: CGFloat = 100
    while y < 924 {
        var x: CGFloat = 100
        while x < 924 {
            let dx = (x - 760) / 824, dy = (y - 780) / 824
            let r = max(0, 9 - 26 * (dx * dx + dy * dy))
            if r > 0.8 {
                ctx.setFillColor(color(cyan, 0.45))
                ctx.fillEllipse(in: CGRect(x: x - r / 2, y: y - r / 2, width: r, height: r))
            }
            x += step
        }
        y += step
    }

    // Turning arcs on both sides.
    let c = CGPoint(x: 512, y: 488)
    ctx.setLineCap(.round)
    for (radius, alpha, width) in [(262.0, 0.95, 30.0), (334.0, 0.45, 26.0)] as [(CGFloat, CGFloat, CGFloat)] {
        ctx.setStrokeColor(color(pale, alpha))
        ctx.setLineWidth(width)
        for mid in [CGFloat.pi, 0] {
            ctx.addArc(center: c, radius: radius, startAngle: mid - 0.42, endAngle: mid + 0.42, clockwise: false)
            ctx.strokePath()
        }
    }

    // Nose (pink, pointing up = the way the head faces).
    ctx.setFillColor(color(pink))
    let nose = CGMutablePath()
    nose.move(to: CGPoint(x: 512, y: 690))
    nose.addLine(to: CGPoint(x: 458, y: 618))
    nose.addLine(to: CGPoint(x: 566, y: 618))
    nose.closeSubpath()
    ctx.setStrokeColor(color(pink)); ctx.setLineWidth(26); ctx.setLineJoin(.round)
    ctx.addPath(nose); ctx.drawPath(using: .fillStroke)

    // Head.
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillEllipse(in: CGRect(x: c.x - 168, y: c.y - 168, width: 336, height: 336))

    // Earbuds.
    ctx.setFillColor(color(cyan))
    for x in [c.x - 168, c.x + 168] {
        ctx.fillEllipse(in: CGRect(x: x - 40, y: c.y - 40, width: 80, height: 80))
    }
    ctx.setStrokeColor(color(0xFFFFFF)); ctx.setLineWidth(12)
    for x in [c.x - 168, c.x + 168] {
        ctx.strokeEllipse(in: CGRect(x: x - 40, y: c.y - 40, width: 80, height: 80))
    }
    ctx.restoreGState()
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

for base in [16, 32, 128, 256, 512] {
    writePNG(drawIcon(size: base), to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    writePNG(drawIcon(size: base * 2), to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
writePNG(drawIcon(size: 1024), to: root.appendingPathComponent("Resources/AppIcon-1024.png"))

let out = root.appendingPathComponent("Resources/AppIcon.icns")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try! p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "Wrote \(out.path)" : "iconutil failed")

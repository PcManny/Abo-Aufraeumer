// Zeichnet das App-Symbol (1024×1024 PNG): schräger Umschlag, davor ein Besen, der fegt.
// Aufruf: swift Icon/make_icon.swift Icon/AppIcon.png
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
func shadow(_ y: CGFloat = -10, blur: CGFloat = 24, alpha: CGFloat = 0.28) {
    ctx.setShadow(offset: CGSize(width: 0, height: y), blur: blur, color: NSColor.black.withAlphaComponent(alpha).cgColor)
}

// --- Hintergrund-Kachel (macOS-Raster) ---
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
ctx.saveGState(); shadow(-12, blur: 28, alpha: 0.35); NSColor.white.setFill(); shape.fill(); ctx.restoreGState()
shape.addClip()
NSGradient(colors: [rgb(1.00, 0.62, 0.10), rgb(0.98, 0.24, 0.47), rgb(0.58, 0.27, 0.95), rgb(0.16, 0.50, 0.98)])!
    .draw(in: tile, angle: -50)
NSGradient(colors: [NSColor.white.withAlphaComponent(0.25), NSColor.white.withAlphaComponent(0)])!
    .draw(in: CGRect(x: 100, y: 560, width: 824, height: 364), angle: -90)

func symbol(_ name: String, _ pointSize: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> NSImage {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    return NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
}
func draw(_ img: NSImage, center: CGPoint, rotate degrees: CGFloat = 0, withShadow: Bool = true) {
    ctx.saveGState()
    ctx.translateBy(x: center.x, y: center.y)
    ctx.rotate(by: degrees * .pi / 180)
    if withShadow { shadow() }
    img.draw(in: CGRect(x: -img.size.width / 2, y: -img.size.height / 2, width: img.size.width, height: img.size.height))
    ctx.restoreGState()
}

// --- Schräger Umschlag, wird gerade „weggefegt“ ---
draw(symbol("envelope.fill", 330, .regular, .white), center: CGPoint(x: 420, y: 600), rotate: 14)

// --- Fege-Schwung und Staubwölkchen ---
ctx.saveGState()
ctx.setLineCap(.round)
for (i, alpha) in [0.55, 0.38, 0.22].enumerated() {
    let p = NSBezierPath()
    let y = CGFloat(300 + i * 38)
    p.move(to: CGPoint(x: 210, y: y + 40))
    p.curve(to: CGPoint(x: 470, y: y - 10), controlPoint1: CGPoint(x: 280, y: y - 20), controlPoint2: CGPoint(x: 390, y: y - 25))
    p.lineWidth = CGFloat(20 - i * 4)
    NSColor.white.withAlphaComponent(alpha).setStroke()
    p.stroke()
}
for (x, y, r) in [(205.0, 440.0, 20.0), (250.0, 485.0, 13.0), (180.0, 390.0, 11.0)] {
    NSColor.white.withAlphaComponent(0.6).setFill()
    NSBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)).fill()
}
ctx.restoreGState()

// --- Besen (selbst gezeichnet), schräg nach rechts oben gelehnt ---
ctx.saveGState()
ctx.translateBy(x: 575, y: 400)          // Ansatz der Borsten
ctx.rotate(by: -32 * .pi / 180)          // Stiel kippt nach rechts
shadow(-12, blur: 26, alpha: 0.32)

// Stiel
let handle = NSBezierPath(roundedRect: CGRect(x: -20, y: 0, width: 40, height: 470), xRadius: 20, yRadius: 20)
NSGradient(colors: [rgb(0.72, 0.45, 0.22), rgb(0.93, 0.68, 0.40), rgb(0.70, 0.43, 0.20)])!.draw(in: handle, angle: 0)
ctx.setShadow(offset: .zero, blur: 0, color: nil)

// Borsten (Trapez mit gerundeter Unterkante)
let bristles = NSBezierPath()
bristles.move(to: CGPoint(x: -68, y: -20))
bristles.line(to: CGPoint(x: 68, y: -20))
bristles.curve(to: CGPoint(x: 150, y: -255), controlPoint1: CGPoint(x: 105, y: -90), controlPoint2: CGPoint(x: 140, y: -180))
bristles.curve(to: CGPoint(x: -150, y: -255), controlPoint1: CGPoint(x: 60, y: -285), controlPoint2: CGPoint(x: -60, y: -285))
bristles.curve(to: CGPoint(x: -68, y: -20), controlPoint1: CGPoint(x: -140, y: -180), controlPoint2: CGPoint(x: -105, y: -90))
bristles.close()
ctx.saveGState(); shadow(-8, blur: 18, alpha: 0.3)
NSGradient(colors: [rgb(1.00, 0.86, 0.35), rgb(0.98, 0.72, 0.18)])!.draw(in: bristles, angle: -90)
ctx.restoreGState()
// Borsten-Striche
ctx.saveGState()
bristles.addClip()
rgb(0.80, 0.52, 0.08, 0.55).setStroke()
for i in -5...5 {
    let x = CGFloat(i) * 26
    let l = NSBezierPath()
    l.move(to: CGPoint(x: x * 0.45, y: -30))
    l.line(to: CGPoint(x: x * 1.15, y: -290))
    l.lineWidth = 6
    l.stroke()
}
ctx.restoreGState()

// Bindung (rotes Band mit Naht)
let band = NSBezierPath(roundedRect: CGRect(x: -80, y: -42, width: 160, height: 58), xRadius: 16, yRadius: 16)
NSGradient(colors: [rgb(0.90, 0.16, 0.22), rgb(0.70, 0.08, 0.15)])!.draw(in: band, angle: -90)
rgb(1, 1, 1, 0.55).setStroke()
let seam = NSBezierPath(); seam.move(to: CGPoint(x: -64, y: -13)); seam.line(to: CGPoint(x: 64, y: -13))
seam.lineWidth = 5; seam.setLineDash([12, 9], count: 2, phase: 0); seam.stroke()
ctx.restoreGState()

// --- Funkeln: „sauber“ ---
draw(symbol("sparkles", 150, .bold, rgb(1, 0.92, 0.30)), center: CGPoint(x: 250, y: 790))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Geschrieben: \(out)")

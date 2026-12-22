// Draws Tuck's icon. Usage: draw <output.png> <pixel size>
import AppKit
let out = CommandLine.arguments[1], px = Int(CommandLine.arguments[2])!
let small = px <= 32
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)   // origin bottom-left, 1024 units
func rgb(_ h: Int, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [CGFloat(h >> 16 & 255) / 255, CGFloat(h >> 8 & 255) / 255, CGFloat(h & 255) / 255, a])! }
func gradient(_ s: [(Int, CGFloat, CGFloat)]) -> CGGradient { CGGradient(colorsSpace: cs, colors: s.map { rgb($0.0, $0.1) } as CFArray, locations: s.map(\.2))! }
/// Continuous-corner shape, like macOS app icons.
func smooth(_ r: CGRect, _ rad: CGFloat) -> CGPath {
    let p = CGMutablePath(), k = rad * 1.28, h = rad * 0.36
    p.move(to: CGPoint(x: r.minX + k, y: r.minY))
    p.addLine(to: CGPoint(x: r.maxX - k, y: r.minY)); p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + k), control1: CGPoint(x: r.maxX - h, y: r.minY), control2: CGPoint(x: r.maxX, y: r.minY + h))
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - k)); p.addCurve(to: CGPoint(x: r.maxX - k, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.maxY - h), control2: CGPoint(x: r.maxX - h, y: r.maxY))
    p.addLine(to: CGPoint(x: r.minX + k, y: r.maxY)); p.addCurve(to: CGPoint(x: r.minX, y: r.maxY - k), control1: CGPoint(x: r.minX + h, y: r.maxY), control2: CGPoint(x: r.minX, y: r.maxY - h))
    p.addLine(to: CGPoint(x: r.minX, y: r.minY + k)); p.addCurve(to: CGPoint(x: r.minX + k, y: r.minY), control1: CGPoint(x: r.minX, y: r.minY + h), control2: CGPoint(x: r.minX + h, y: r.minY))
    p.closeSubpath(); return p
}
func clipped(_ p: CGPath, _ f: () -> Void) { c.saveGState(); c.addPath(p); c.clip(); f(); c.restoreGState() }
func fill(_ p: CGPath, _ col: CGColor) { c.addPath(p); c.setFillColor(col); c.fillPath() }

let tile = CGRect(x: 100, y: 100, width: 824, height: 824), shape = smooth(tile, 185)
c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(px) / 1024), blur: 24 * CGFloat(px) / 1024, color: rgb(0, 0.35)); fill(shape, rgb(0x1B1140)); c.restoreGState()

clipped(shape) {
    // Night-sky backdrop with a glow behind the window.
    c.drawLinearGradient(gradient([(0x7B4DFF, 1, 0), (0x3A1FA8, 1, 0.55), (0x1A0F4D, 1, 1)]), start: CGPoint(x: 300, y: 924), end: CGPoint(x: 700, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.drawRadialGradient(gradient([(0xFF7AC6, 0.95, 0), (0xFF6FD0, 0.6, 0.55), (0xB45CFF, 0, 1)]), startCenter: CGPoint(x: 512, y: 560), startRadius: 0, endCenter: CGPoint(x: 512, y: 560), endRadius: 480, options: [])

    // The window, slightly tilted, sliding down into the pocket.
    c.saveGState()
    c.translateBy(x: 512, y: 540); c.rotate(by: 0.09); c.translateBy(x: -512, y: -540)
    let win = CGRect(x: 262, y: 260, width: 500, height: 520), wp = smooth(win, 58)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -18 * CGFloat(px) / 1024), blur: 50 * CGFloat(px) / 1024, color: rgb(0x12083A, 0.7)); fill(wp, rgb(0xFFFFFF)); c.restoreGState()
    clipped(wp) {
        c.drawLinearGradient(gradient([(0xFFFFFF, 1, 0), (0xDCD6FF, 1, 1)]), start: CGPoint(x: 0, y: 780), end: CGPoint(x: 0, y: 380), options: [])
        c.setFillColor(rgb(0xC9C0F5, 0.55)); c.fill(CGRect(x: 262, y: 660, width: 500, height: 120))
    }
    let r: CGFloat = small ? 44 : 31, y: CGFloat = 720
    let dots: [(CGFloat, Int, Int)] = small ? [(338, 0xFF4B45, 0xE0241F)] : [(330, 0xFF6A63, 0xF0322B), (416, 0xA79BE0, 0x8E81CF), (502, 0xA79BE0, 0x8E81CF)]
    for (i, d) in dots.enumerated() {
        let dot = CGRect(x: d.0 - r, y: y - r, width: 2 * r, height: 2 * r)
        c.saveGState(); if i == 0 { c.setShadow(offset: .zero, blur: 34 * CGFloat(px) / 1024, color: rgb(0xFF3B30, 0.95)) }; fill(CGPath(ellipseIn: dot, transform: nil), rgb(d.1)); c.restoreGState()
        clipped(CGPath(ellipseIn: dot, transform: nil)) { c.drawLinearGradient(gradient([(d.1, 1, 0), (d.2, 1, 1)]), start: CGPoint(x: 0, y: y + r), end: CGPoint(x: 0, y: y - r), options: []) }
    }
    if !small { for (w, yy) in [(340, 590), (250, 530)] as [(CGFloat, CGFloat)] { fill(CGPath(roundedRect: CGRect(x: 322, y: yy, width: w, height: 28), cornerWidth: 14, cornerHeight: 14, transform: nil), rgb(0xA99DE6, 0.75)) } }
    c.restoreGState()

    // The pocket in front.
    func pocketEdge(_ dy: CGFloat, _ p: CGMutablePath) { p.move(to: CGPoint(x: 60, y: 500 + dy)); p.addCurve(to: CGPoint(x: 964, y: 500 + dy), control1: CGPoint(x: 330, y: 395 + dy), control2: CGPoint(x: 694, y: 395 + dy)) }
    let pocket = CGMutablePath(); pocketEdge(0, pocket); pocket.addLine(to: CGPoint(x: 964, y: 60)); pocket.addLine(to: CGPoint(x: 60, y: 60)); pocket.closeSubpath()
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: 14 * CGFloat(px) / 1024), blur: 44 * CGFloat(px) / 1024, color: rgb(0x0B0430, 0.75)); fill(pocket, rgb(0x4A2BD0)); c.restoreGState()
    clipped(pocket) { c.drawLinearGradient(gradient([(0x8A63FF, 1, 0), (0x5433DB, 1, 0.45), (0x2C168A, 1, 1)]), start: CGPoint(x: 0, y: 500), end: CGPoint(x: 0, y: 100), options: []) }
    let lip = CGMutablePath(); pocketEdge(-5, lip); c.addPath(lip); c.setStrokeColor(rgb(0xD9CBFF, 0.9)); c.setLineWidth(small ? 24 : 10); c.strokePath()
    if !small { let st = CGMutablePath(); pocketEdge(-52, st); c.addPath(st); c.setStrokeColor(rgb(0xD3C4FF, 0.65)); c.setLineWidth(9); c.setLineCap(.round); c.setLineDash(phase: 0, lengths: [30, 24]); c.strokePath() }
}
let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))

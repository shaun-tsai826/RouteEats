// 產生 App 圖示：swift scripts/make-icon.swift <輸出的 .iconset 目錄>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = size * 0.09
    let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.22, yRadius: rect.width * 0.22)
    NSGradient(starting: NSColor(red: 1.0, green: 0.55, blue: 0.2, alpha: 1),
               ending: NSColor(red: 0.9, green: 0.25, blue: 0.2, alpha: 1))!.draw(in: path, angle: -90)

    // 一條彎曲的路線
    let road = NSBezierPath()
    road.move(to: NSPoint(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.18))
    road.curve(to: NSPoint(x: rect.maxX - rect.width * 0.12, y: rect.maxY - rect.height * 0.2),
               controlPoint1: NSPoint(x: rect.midX + rect.width * 0.35, y: rect.minY + rect.height * 0.1),
               controlPoint2: NSPoint(x: rect.midX - rect.width * 0.35, y: rect.maxY - rect.height * 0.1))
    road.lineWidth = size * 0.035
    road.lineCapStyle = .round
    NSColor.white.withAlphaComponent(0.55).setStroke()
    road.setLineDash([size * 0.06, size * 0.045], count: 2, phase: 0)
    road.stroke()

    if let symbol = NSImage(systemSymbolName: "fork.knife", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size * 0.4, weight: .bold)) {
        let tinted = NSImage(size: symbol.size, flipped: false) { r in
            symbol.draw(in: r)
            NSColor.white.set()
            r.fill(using: .sourceAtop)
            return true
        }
        let s = tinted.size
        tinted.draw(in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}

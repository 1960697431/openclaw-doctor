#!/usr/bin/env swift

import AppKit

// OpenClaw Doctor App Icon Generator
// Generates a macOS .icns icon with dark background and green medical cross

let iconsetPath = "/tmp/AppIcon.iconset"
let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try! fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

// Required sizes for macOS iconset
let specs: [(name: String, size: Int)] = [
    ("icon_16x16",      16),
    ("icon_16x16@2x",   32),
    ("icon_32x32",      32),
    ("icon_32x32@2x",   64),
    ("icon_128x128",    128),
    ("icon_128x128@2x", 256),
    ("icon_256x256",    256),
    ("icon_256x256@2x", 512),
    ("icon_512x512",    512),
    ("icon_512x512@2x", 1024),
]

for spec in specs {
    let s = CGFloat(spec.size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else { continue }

    // ── Background: macOS squircle (continuous corner radius)
    let bgRect = CGRect(x: 0, y: 0, width: s, height: s)
    let cornerRadius = s * 0.22 // macOS Big Sur style
    let bgPath = NSBezierPath(roundedRect: bgRect.insetBy(dx: s * 0.02, dy: s * 0.02),
                              xRadius: cornerRadius, yRadius: cornerRadius)

    // Dark gradient background
    let bgColorTop = NSColor(red: 0.14, green: 0.15, blue: 0.19, alpha: 1.0)
    let bgColorBot = NSColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0)
    let gradient = NSGradient(starting: bgColorBot, ending: bgColorTop)!
    gradient.draw(in: bgPath, angle: 90)

    // Subtle border
    NSColor(white: 1.0, alpha: 0.08).setStroke()
    bgPath.lineWidth = max(1, s * 0.01)
    bgPath.stroke()

    // ── Green medical cross (plus sign)
    let green = NSColor(red: 0.20, green: 0.90, blue: 0.60, alpha: 1.0)
    let lineW = s * 0.11
    let armLen = s * 0.20
    let cx = s / 2
    let cy = s / 2

    ctx.setStrokeColor(green.cgColor)
    ctx.setLineWidth(lineW)
    ctx.setLineCap(.round)

    // Vertical bar
    ctx.move(to: CGPoint(x: cx, y: cy - armLen))
    ctx.addLine(to: CGPoint(x: cx, y: cy + armLen))
    ctx.strokePath()

    // Horizontal bar
    ctx.move(to: CGPoint(x: cx - armLen, y: cy))
    ctx.addLine(to: CGPoint(x: cx + armLen, y: cy))
    ctx.strokePath()

    // ── Subtle glow behind cross
    let glowColor = NSColor(red: 0.20, green: 0.90, blue: 0.60, alpha: 0.15)
    let glowRect = CGRect(x: cx - armLen * 1.5, y: cy - armLen * 1.5,
                          width: armLen * 3, height: armLen * 3)
    let glowPath = NSBezierPath(ovalIn: glowRect)
    glowColor.setFill()
    glowPath.fill()

    // ── Heartbeat / ECG line across the bottom
    let ecgY = s * 0.72
    let ecgGreen = NSColor(red: 0.20, green: 0.90, blue: 0.60, alpha: 0.5)
    ctx.setStrokeColor(ecgGreen.cgColor)
    ctx.setLineWidth(max(1, s * 0.015))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    let ecgLeft = s * 0.18
    let ecgRight = s * 0.82
    let ecgMid = (ecgLeft + ecgRight) / 2

    ctx.move(to: CGPoint(x: ecgLeft, y: ecgY))
    ctx.addLine(to: CGPoint(x: ecgMid - s * 0.12, y: ecgY))
    ctx.addLine(to: CGPoint(x: ecgMid - s * 0.06, y: ecgY + s * 0.06))
    ctx.addLine(to: CGPoint(x: ecgMid, y: ecgY - s * 0.10))
    ctx.addLine(to: CGPoint(x: ecgMid + s * 0.06, y: ecgY + s * 0.04))
    ctx.addLine(to: CGPoint(x: ecgMid + s * 0.12, y: ecgY))
    ctx.addLine(to: CGPoint(x: ecgRight, y: ecgY))
    ctx.strokePath()

    image.unlockFocus()

    // Save as PNG
    if let tiff = image.tiffRepresentation,
       let bitmap = NSBitmapImageRep(data: tiff),
       let pngData = bitmap.representation(using: .png, properties: [:]) {
        let filePath = "\(iconsetPath)/\(spec.name).png"
        try! pngData.write(to: URL(fileURLWithPath: filePath))
    }
}

print("Iconset generated at \(iconsetPath)")
print("Run: iconutil -c icns \(iconsetPath)")

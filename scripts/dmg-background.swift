// Draws the DMG window background at 1x and 2x.
// swift scripts/dmg-background.swift <out-folder>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let W = 660.0, H = 400.0
let appX = 170.0, appsX = 490.0, iconY = 180.0   // must match the icon positions in release.sh

func rgb(_ hex: UInt32, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, alpha: a)
}

func draw(scale: Double) -> CGImage {
    let w = Int(W * scale), h = Int(H * scale)
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: scale, y: scale)
    c.translateBy(x: 0, y: H); c.scaleBy(x: 1, y: -1)   // y down, like Finder

    c.setFillColor(rgb(0xeeedf3)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                          colors: [rgb(0xffffff), rgb(0xeeedf3)] as CFArray, locations: [0, 1])!
    c.drawRadialGradient(glow, startCenter: CGPoint(x: W / 2, y: iconY), startRadius: 0,
                         endCenter: CGPoint(x: W / 2, y: iconY), endRadius: 380, options: [])

    // A faint golden-angle spiral behind everything.
    for i in 1...900 {
        let t = Double(i) * 137.508 * .pi / 180, r = 13.5 * Double(i).squareRoot()
        let x = W / 2 + r * cos(t), y = iconY + r * sin(t), d = 0.6 + Double(i) / 900 * 1.6
        c.setFillColor(rgb(0x1b2347, 0.07))
        c.fillEllipse(in: CGRect(x: x - d, y: y - d, width: d * 2, height: d * 2))
    }

    // Dotted arrow from the app to Applications: dots grow and shift cyan to pink.
    let x0 = appX + 84, x1 = appsX - 84, n = 9
    for i in 0..<n {
        let u = Double(i) / Double(n - 1), x = x0 + (x1 - x0) * u, d = 2.2 + u * 2.6
        c.setFillColor(CGColor(srgbRed: 0.23 + 0.61 * u, green: 0.53 - 0.14 * u, blue: 0.78 - 0.17 * u, alpha: 1))
        c.fillEllipse(in: CGRect(x: x - d, y: iconY - d, width: d * 2, height: d * 2))
    }
    c.setStrokeColor(rgb(0xd6649b)); c.setLineWidth(2.4); c.setLineCap(.round); c.setLineJoin(.round)
    c.move(to: CGPoint(x: x1 + 9, y: iconY - 8)); c.addLine(to: CGPoint(x: x1 + 19, y: iconY)); c.addLine(to: CGPoint(x: x1 + 9, y: iconY + 8))
    c.strokePath()
    return c.makeImage()!
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
for (scale, name) in [(1.0, "bg.png"), (2.0, "bg@2x.png")] {
    let dest = CGImageDestinationCreateWithURL(out.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, draw(scale: scale), [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary)
    CGImageDestinationFinalize(dest)
}

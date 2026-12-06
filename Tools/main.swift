// Renders sample avatars from the app's own render code, and reports how much
// of each drawing falls outside a circle crop.
// Build: swiftc -O -swift-version 6 App/Render/*.swift Tools/main.swift -o build/make-icon
// Render: build/make-icon <out.png> <style id> <palette id> <complexity 0-100> <seed> [size] [fit|nofit]
// Check:  build/make-icon --check [fit|nofit]   (every style, 40 seeds, 3 complexities)
// Sheet:  build/make-icon --sheet out.png [seed] [palette] [complexity] [cell] [scale%]
import CoreGraphics
import Foundation

/// Share of drawn (non-background) pixels that lie outside the inscribed circle.
func outsideShare(_ out: RenderOutput, bg: RGB) -> Double {
    let img = out.image, S = img.width
    let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: S, height: S))
    let p = ctx.data!.bindMemory(to: UInt8.self, capacity: S * S * 4)
    var drawn = 0, outside = 0
    let c = Double(S) / 2
    for y in 0..<S { for x in 0..<S {
        let o = (y * S + x) * 4
        let d = abs(Int(p[o]) - Int(bg.r)) + abs(Int(p[o + 1]) - Int(bg.g)) + abs(Int(p[o + 2]) - Int(bg.b))
        guard d > 24 else { continue }
        drawn += 1
        if hypot(Double(x) + 0.5 - c, Double(y) + 0.5 - c) > c { outside += 1 }
    } }
    return drawn == 0 ? 0 : Double(outside) / Double(drawn)
}

let a = CommandLine.arguments
if a.count >= 2 && a[1] == "--check" {
    let fit = a.count < 3 || a[2] == "fit"
    for style in Style.allCases {
        var worst = 0.0, spilled = 0, total = 0
        for i in 0..<40 { for k in [0.0, 55, 100] {
            let seed = "user\(i)"
            let job = RenderJob(style: style, seed: seed, palette: .mono, complexity: k, size: 256, fitCircle: fit)
            let share = outsideShare(Renderer.render(job, encodePNG: false), bg: PaletteID.mono.palette(seed: seed).bg)
            worst = max(worst, share); total += 1
            if share > 0.001 { spilled += 1 }
        } }
        print(String(format: "%-18@ %@  spills in %3d of %d   worst %.2f%% of drawing outside",
                     style.name as NSString, style.isPattern ? "pattern" : "shape  ", spilled, total, worst * 100))
    }
    exit(0)
}
if a.count >= 3 && a[1] == "--sheet" {
    // --sheet out.png [seed] [palette] [complexity] [size] [scale%]
    let seed = a.count > 3 ? a[3] : "hello", pal = a.count > 4 ? PaletteID(rawValue: a[4]) ?? .auto : .auto
    let k = a.count > 5 ? Double(a[5]) ?? 55 : 55, cell = a.count > 6 ? Int(a[6]) ?? 320 : 320
    let sc = a.count > 7 ? (Double(a[7]) ?? 100) / 100 : 1
    let styles = Style.allCases, cols = 7, rows = (styles.count + cols - 1) / cols
    let sheet = CGContext(data: nil, width: cols * cell, height: rows * cell, bitsPerComponent: 8, bytesPerRow: cols * cell * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (i, style) in styles.enumerated() {
        let t = Date()
        let out = Renderer.render(RenderJob(style: style, seed: seed, palette: pal, complexity: k, size: cell, fitCircle: true, scale: sc), encodePNG: false)
        print(String(format: "%-18@ %6.0f ms  %@", style.name as NSString, Date().timeIntervalSince(t) * 1000, out.formula))
        sheet.draw(out.image, in: CGRect(x: (i % cols) * cell, y: (rows - 1 - i / cols) * cell, width: cell, height: cell))
    }
    try! Renderer.pngData(sheet.makeImage()!)!.write(to: URL(fileURLWithPath: a[2]))
    exit(0)
}
guard a.count >= 6, let style = Style(rawValue: a[2]), let pal = PaletteID(rawValue: a[3]), let k = Double(a[4]) else {
    print("usage: make-icon out.png style palette complexity seed [size] [fit|nofit]  |  make-icon --check [fit|nofit]"); exit(1)
}
let size = a.count > 6 ? Int(a[6]) ?? 1024 : 1024
let fit = a.count > 7 ? a[7] == "fit" : true
let t = Date()
let out = Renderer.render(RenderJob(style: style, seed: a[5], palette: pal, complexity: k, size: size, fitCircle: fit))
try! out.png!.write(to: URL(fileURLWithPath: a[1]))
print(String(format: "%@  %.0f ms  %@", style.name, Date().timeIntervalSince(t) * 1000, out.formula))

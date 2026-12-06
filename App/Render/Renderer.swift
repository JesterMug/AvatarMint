import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct RenderJob: Sendable, Equatable {
    var style: Style
    var seed: String
    var palette: PaletteID
    /// 0…100
    var complexity: Double
    var size: Int
    /// Scale shape styles to fit the inscribed circle. Patterns are unaffected.
    var fitCircle: Bool = true
    /// Size of the drawing relative to the image, 0.4…1.5.
    var scale: Double = 1
}

/// CGImage is immutable once made, so handing it across threads is safe.
struct RenderOutput: @unchecked Sendable {
    let job: RenderJob
    let image: CGImage
    let formula: String
    let png: Data?
}

enum Renderer {
    /// Pure and synchronous: call it off the main thread.
    static func render(_ job: RenderJob, encodePNG: Bool = true) -> RenderOutput {
        let S = job.size
        let seed = job.seed.isEmpty ? " " : job.seed
        let palette = job.palette.palette(seed: seed)
        let inner = max(16, Int((Double(S) * job.scale).rounded()))

        let ctx = context(inner)
        // Match the web canvas: origin top-left, y down.
        ctx.translateBy(x: 0, y: CGFloat(inner))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setShouldAntialias(true)
        ctx.setFillColor(palette.bg.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: inner, height: inner))

        let formula = job.style.draw(in: ctx, size: inner, rng: Rng(seed: seed, salt: job.style.id),
                                     palette: palette, complexity: job.complexity / 100, fitCircle: job.fitCircle)
        var image = ctx.makeImage()!

        if inner != S {
            let out = context(S)
            out.setFillColor(palette.bg.cgColor)
            out.fill(CGRect(x: 0, y: 0, width: S, height: S))
            out.interpolationQuality = .high
            let o = CGFloat(S - inner) / 2
            out.draw(image, in: CGRect(x: o, y: o, width: CGFloat(inner), height: CGFloat(inner)))
            image = out.makeImage()!
        }
        return RenderOutput(job: job, image: image, formula: formula, png: encodePNG ? pngData(image) : nil)
    }

    private static func context(_ n: Int) -> CGContext {
        CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

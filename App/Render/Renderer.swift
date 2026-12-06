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
        let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // Match the web canvas: origin top-left, y down.
        ctx.translateBy(x: 0, y: CGFloat(S))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setShouldAntialias(true)

        let seed = job.seed.isEmpty ? " " : job.seed
        let palette = job.palette.palette(seed: seed)
        ctx.setFillColor(palette.bg.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: S, height: S))

        let formula = job.style.draw(in: ctx, size: S, rng: Rng(seed: seed, salt: job.style.id),
                                     palette: palette, complexity: job.complexity / 100, fitCircle: job.fitCircle)
        let image = ctx.makeImage()!
        return RenderOutput(job: job, image: image, formula: formula, png: encodePNG ? pngData(image) : nil)
    }

    static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

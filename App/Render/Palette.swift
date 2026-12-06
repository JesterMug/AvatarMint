import CoreGraphics
import Foundation

struct RGB: Hashable, Sendable {
    var r: UInt8
    var g: UInt8
    var b: UInt8

    init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// "#rrggbb"
    init(_ hex: String) {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0
        self.init(r: UInt8((v >> 16) & 255), g: UInt8((v >> 8) & 255), b: UInt8(v & 255))
    }

    /// Hue in degrees, saturation and lightness in percent.
    init(h: Double, s: Double, l: Double) {
        let h = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let s = s / 100, l = l / 100
        func f(_ n: Double) -> UInt8 {
            let k = (n + h / 30).truncatingRemainder(dividingBy: 12)
            let a = s * min(l, 1 - l)
            let v = l - a * max(-1, min(k - 3, 9 - k, 1))
            return UInt8(clamping: Int((v * 255).rounded()))
        }
        self.init(r: f(0), g: f(8), b: f(4))
    }

    subscript(_ i: Int) -> UInt8 { i == 0 ? r : (i == 1 ? g : b) }

    var cgColor: CGColor {
        CGColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    func mixed(with o: RGB, _ t: Double) -> RGB {
        func m(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8(clamping: Int((Double(a) + (Double(b) - Double(a)) * t).rounded())) }
        return RGB(r: m(r, o.r), g: m(g, o.g), b: m(b, o.b))
    }
}

struct Palette: Sendable {
    var bg: RGB
    var cols: [RGB]
}

enum PaletteID: String, CaseIterable, Identifiable, Sendable {
    case auto, riso, ink, night, ember, moss, candy, mono

    var id: String { rawValue }

    var name: String {
        switch self {
        case .auto: "From seed"
        case .riso: "Riso"
        case .ink: "Ink"
        case .night: "Night"
        case .ember: "Ember"
        case .moss: "Moss"
        case .candy: "Candy"
        case .mono: "Mono"
        }
    }

    func palette(seed: String) -> Palette {
        func p(_ bg: String, _ cols: [String]) -> Palette { Palette(bg: RGB(bg), cols: cols.map(RGB.init)) }
        switch self {
        case .auto:
            let r = Rng(seed: seed, salt: "pal")
            let h = r.next() * 360
            let dark = r.next() < 0.55
            return Palette(
                bg: dark ? RGB(h: h + 20, s: 35, l: 9) : RGB(h: h + 20, s: 40, l: 96),
                cols: [RGB(h: h, s: 85, l: dark ? 62 : 48),
                       RGB(h: h + 150, s: 75, l: dark ? 66 : 45),
                       RGB(h: h + 205, s: 70, l: dark ? 58 : 38),
                       RGB(h: h + 40, s: 90, l: dark ? 72 : 55)])
        case .riso: return p("#fffdf7", ["#ff48b0", "#0078bf", "#ffe800", "#00a95c"])
        case .ink: return p("#f4f1ea", ["#111111", "#e63946", "#1d3557", "#457b9d"])
        case .night: return p("#0b1020", ["#7bdff2", "#b2f7ef", "#f7d6e0", "#f2b5d4"])
        case .ember: return p("#1c0f1e", ["#ff6b6b", "#ffd166", "#f78c6b", "#ef476f"])
        case .moss: return p("#0f1f17", ["#a3c9a8", "#ddd8c4", "#69a297", "#e9c46a"])
        case .candy: return p("#fff0f5", ["#ff8fab", "#5a9cff", "#ffb703", "#9b5de5"])
        case .mono: return p("#ffffff", ["#000000", "#3a3a3a", "#7a7a7a", "#b0b0b0"])
        }
    }
}

/// A 256-step colour ramp through the given stops, as packed RGB bytes.
func colourRamp(_ stops: [RGB]) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: 768)
    for i in 0..<256 {
        let t = Double(i) / 255 * Double(stops.count - 1)
        let j = min(stops.count - 2, Int(t))
        let f = t - Double(j)
        for q in 0..<3 {
            let a = Double(stops[j][q]), b = Double(stops[j + 1][q])
            out[i * 3 + q] = UInt8(clamping: Int((a + (b - a) * f).rounded()))
        }
    }
    return out
}

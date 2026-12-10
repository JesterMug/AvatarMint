import Foundation

/// String hash and seeded random numbers. Bit-for-bit the same as the web
/// version (cyrb53-style hash feeding mulberry32), so a username gives the
/// same picture in the browser and in the app.
enum SeedHash {
    static func of(_ s: String) -> UInt32 {
        var a: UInt32 = 0xdeadbeef
        var b: UInt32 = 0x41c6ce57
        for scalar in s.unicodeScalars {
            let c = scalar.value
            a = (a ^ c) &* 2654435761
            b = (b ^ c) &* 1597334677
        }
        return ((a ^ (a >> 16)) &* 2246822507) ^ ((b ^ (b >> 13)) &* 3266489909)
    }
}

/// A deterministic stream of numbers in [0, 1). Used on one thread only.
final class Rng {
    private var h: UInt32

    init(seed: String, salt: String) {
        h = SeedHash.of(seed + "|" + salt)
    }

    func next() -> Double {
        h = h &+ 0x6D2B79F5
        var t = (h ^ (h >> 15)) &* (1 | h)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4294967296
    }

    func pick<T>(_ items: [T]) -> T {
        items[min(items.count - 1, Int(next() * Double(items.count)))]
    }
}

func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }

/// Sine and cosine from basic arithmetic only (fdlibm's reduction and kernels), for the
/// Strange attractor. System maths libraries differ in the last bit, and the attractor
/// feeds its output back in thousands of times, so the app and the web page would drift
/// apart. Plain multiplies and adds give bit-identical results in both.
enum PortableTrig {
    static func sin(_ x: Double) -> Double {
        let (q, r) = reduce(x)
        switch q {
        case 0: return ks(r)
        case 1: return kc(r)
        case 2: return -ks(r)
        default: return -kc(r)
        }
    }

    static func cos(_ x: Double) -> Double {
        let (q, r) = reduce(x)
        switch q {
        case 0: return kc(r)
        case 1: return -ks(r)
        case 2: return -kc(r)
        default: return ks(r)
        }
    }

    private static func reduce(_ x: Double) -> (Int, Double) {
        let k = (x * 0.636619772367581343076).rounded()
        let r = ((x - k * 1.57079632673412561417) - k * 6.07710050630396597660e-11) - k * 2.02226624879595063154e-21
        return (((Int(k) % 4) + 4) % 4, r)
    }

    private static func ks(_ r: Double) -> Double {
        let z = r * r
        return r + r * z * (-1.66666666666666324348e-01 + z * (8.33333333332248946124e-03 + z * (-1.98412698298579493134e-04
            + z * (2.75573137070700676789e-06 + z * (-2.50507602534068634195e-08 + z * 1.58969099521155010221e-10)))))
    }

    private static func kc(_ r: Double) -> Double {
        let z = r * r
        return 1 - z / 2 + z * z * (4.16666666666666019037e-02 + z * (-1.38888888888741095749e-03 + z * (2.48015872894767294178e-05
            + z * (-2.75573143513906633035e-07 + z * (2.08757232129817482790e-09 + z * -1.13596475577881948265e-11)))))
    }
}

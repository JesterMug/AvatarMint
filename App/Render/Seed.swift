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

import CoreGraphics
import Dispatch
import Foundation

// The second set of formulas, Mandelbrot zoom to Constellation. web/index.html has the same code in JavaScript.

private let tau = Double.pi * 2
private let fitR = 0.46

private func fmt(_ v: Double, _ places: Int) -> String { String(format: "%.\(places)f", v) }

private struct V2 {
    var x: Double
    var y: Double
}

/// Row-parallel pixel writes into a bitmap context. Rows never overlap, so threads never share bytes.
private struct Bitmap: @unchecked Sendable {
    let p: UnsafeMutablePointer<UInt8>
    let bytesPerRow: Int

    init(_ ctx: CGContext) {
        p = ctx.data!.bindMemory(to: UInt8.self, capacity: ctx.bytesPerRow * ctx.height)
        bytesPerRow = ctx.bytesPerRow
    }

    @inline(__always) func set(_ x: Int, _ y: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8) {
        let o = y * bytesPerRow + x * 4
        p[o] = r; p[o + 1] = g; p[o + 2] = b; p[o + 3] = 255
    }

    @inline(__always) func set(_ x: Int, _ y: Int, _ c: RGB) { set(x, y, c.r, c.g, c.b) }
}

private struct FloatBuffer: @unchecked Sendable {
    let p: UnsafeMutablePointer<Float>
}

private func eachRow(_ n: Int, _ body: @Sendable (Int) -> Void) {
    DispatchQueue.concurrentPerform(iterations: n, execute: body)
}

/// Centre and scale for a point cloud: inside the safe circle when fitting, else filling 86% of the square.
private func placement(_ pts: [V2], size s: Double, fit: Bool, pad: Double) -> (cx: Double, cy: Double, sc: Double) {
    var x0 = Double.infinity, x1 = -Double.infinity, y0 = Double.infinity, y1 = -Double.infinity
    for p in pts { x0 = min(x0, p.x); x1 = max(x1, p.x); y0 = min(y0, p.y); y1 = max(y1, p.y) }
    let cx = (x0 + x1) / 2, cy = (y0 + y1) / 2
    if fit {
        var reach = 1e-9
        for p in pts { reach = max(reach, hypot(p.x - cx, p.y - cy)) }
        return (cx, cy, (s * fitR - pad) / reach)
    }
    return (cx, cy, s * 0.86 / max(x1 - x0, y1 - y0, 1e-9))
}

private func laguerre(_ p: Int, _ a: Double, _ x: Double) -> Double {
    if p == 0 { return 1 }
    var l0 = 1.0, l1 = 1 + a - x
    if p == 1 { return l1 }
    for k in 1..<p {
        let l2 = ((Double(2 * k + 1) + a - x) * l1 - (Double(k) + a) * l0) / Double(k + 1)
        l0 = l1; l1 = l2
    }
    return l1
}

private func legendre(_ l: Int, _ m: Int, _ x: Double) -> Double {
    var pmm = 1.0
    if m > 0 {
        let sx = max(0, 1 - x * x).squareRoot()
        var fact = 1.0
        for _ in 1...m { pmm *= -fact * sx; fact += 2 }
    }
    if l == m { return pmm }
    var pmmp1 = x * Double(2 * m + 1) * pmm
    if l == m + 1 { return pmmp1 }
    var pll = 0.0
    for ll in (m + 2)...l {
        pll = (x * Double(2 * ll - 1) * pmmp1 - Double(ll + m - 1) * pmm) / Double(ll - m)
        pmm = pmmp1; pmmp1 = pll
    }
    return pll
}

/// Real hydrogen wavefunction in the x–z plane (φ = 0 for x ≥ 0, π for x < 0), unnormalised.
private func hydrogen(_ n: Int, _ l: Int, _ m: Int, _ x: Double, _ z: Double) -> Double {
    let r = (x * x + z * z).squareRoot()
    if r < 1e-9 { return l == 0 ? 1 : 0 }
    let rho = 2 * r / Double(n)
    let radial = pow(rho, Double(l)) * exp(-rho / 2) * laguerre(n - l - 1, Double(2 * l + 1), rho)
    var angular = legendre(l, m, z / r)
    if m % 2 == 1 && x < 0 { angular = -angular }
    return radial * angular
}

extension Style {
    func drawMore(in c: CGContext, size S: Int, rng r: Rng, palette P: Palette, complexity k: Double, fitCircle fit: Bool) -> String {
        let s = Double(S)
        let cols = P.cols.map(\.cgColor)
        let L = P.cols.count
        let white = RGB(r: 255, g: 255, b: 255), black = RGB(r: 0, g: 0, b: 0)

        switch self {
        case .mandelbrot:
            let spots = [V2(x: -0.743643887037151, y: 0.131825904205330), V2(x: -0.1011, y: 0.9563),
                         V2(x: -1.25066, y: 0.02012), V2(x: -0.7453, y: 0.1127),
                         V2(x: 0.001643721971153, y: -0.822467633298876), V2(x: -0.77568377, y: 0.13646737),
                         V2(x: 0.3602404434376143, y: -0.6413130610648031), V2(x: -1.7497591451303665, y: 0),
                         V2(x: -0.235125, y: 0.827215), V2(x: -0.722, y: 0.246)]
            let spot = r.pick(spots)
            let depth = 0.3 + k * 3.2 + r.next() * 0.8
            let w = 3.0 * pow(10, -depth)
            let cx = spot.x + (r.next() - 0.5) * w * 0.2, cy = spot.y + (r.next() - 0.5) * w * 0.2
            let rot = r.next() * tau, cr = PortableTrig.cos(rot), sr = PortableTrig.sin(rot)
            let mi = Int(150 + depth * 120)
            let ramp = colourRamp([P.bg] + P.cols + [P.bg]), inside = P.bg, bm = Bitmap(c)
            let cycles = 1.2 + depth * 0.6, logMax = log(Double(mi))
            eachRow(S) { py in
                for px in 0..<S {
                    let u = (Double(px) / s - 0.5) * w, v = (Double(py) / s - 0.5) * w
                    let x0 = cx + u * cr - v * sr, y0 = cy + u * sr + v * cr
                    let q = (x0 - 0.25) * (x0 - 0.25) + y0 * y0
                    if q * (q + (x0 - 0.25)) <= 0.25 * y0 * y0 || (x0 + 1) * (x0 + 1) + y0 * y0 <= 0.0625 {
                        bm.set(px, py, inside); continue
                    }
                    var zr = 0.0, zi = 0.0, it = 0
                    while zr * zr + zi * zi < 256 && it < mi {
                        let t = zr * zr - zi * zi + x0
                        zi = 2 * zr * zi + y0; zr = t; it += 1
                    }
                    if it == mi { bm.set(px, py, inside); continue }
                    let nu = Double(it) + 1 - log2(log(zr * zr + zi * zi) / 2)
                    var t = log(max(1, nu)) / logMax * cycles
                    t -= floor(t)
                    let j = min(255, Int(t * 255)) * 3
                    bm.set(px, py, ramp[j], ramp[j + 1], ramp[j + 2])
                }
            }
            return "z → z² + c near \(fmt(cx, 6)) \(cy < 0 ? "−" : "+") \(fmt(abs(cy), 6))i,  zoom ×\(Int(pow(10, depth)))"

        case .lorenz:
            let rho = 28 + (r.next() - 0.5) * 6, sigma = 10.0, beta = 8.0 / 3
            var x = 0.1 + r.next(), y = r.next(), z = 20 + r.next() * 5
            let N = Int((8000 + k * 40000).rounded()), dt = 0.005
            let yaw = r.next() * tau, pitch = r.next() * 0.6
            func d(_ x: Double, _ y: Double, _ z: Double) -> (Double, Double, Double) {
                (sigma * (y - x), x * (rho - z) - y, x * y - beta * z)
            }
            var pts = [V2]()
            pts.reserveCapacity(N)
            for i in 0..<(N + 600) {
                let a = d(x, y, z)
                let b = d(x + a.0 * dt / 2, y + a.1 * dt / 2, z + a.2 * dt / 2)
                x += b.0 * dt; y += b.1 * dt; z += b.2 * dt
                if i >= 600 {
                    let X = x * cos(yaw) - y * sin(yaw), Y = x * sin(yaw) + y * cos(yaw)
                    pts.append(V2(x: X, y: -(z * cos(pitch) + Y * sin(pitch))))
                }
            }
            let pl = placement(pts, size: s, fit: fit, pad: s * 0.006)
            func sp(_ p: V2) -> CGPoint { CGPoint(x: s / 2 + (p.x - pl.cx) * pl.sc, y: s / 2 + (p.y - pl.cy) * pl.sc) }
            c.setLineJoin(.round); c.setLineCap(.round)
            for (width, alpha) in [(s * 0.007, 0.10), (s * 0.0016, 0.9)] {
                c.setLineWidth(width); c.setAlpha(alpha)
                for ch in stride(from: 0, to: pts.count - 1, by: 200) {
                    let u = Double(ch) / Double(pts.count) * Double(L - 1), j = min(L - 2, Int(u))
                    c.setStrokeColor(P.cols[j].mixed(with: P.cols[j + 1], u - Double(j)).cgColor)
                    c.move(to: sp(pts[ch]))
                    for i in (ch + 1)...min(pts.count - 1, ch + 200) { c.addLine(to: sp(pts[i])) }
                    c.strokePath()
                }
            }
            c.setAlpha(1)
            return "ẋ = 10(y − x),  ẏ = x(\(fmt(rho, 1)) − z) − y,  ż = xy − 8z/3"

        case .penrose:
            struct Tri { var t: Int; var a: V2; var b: V2; var c: V2 }
            let phi = (1 + 5.0.squareRoot()) / 2
            func lerp(_ p: V2, _ q: V2, _ u: Double) -> V2 { V2(x: p.x + (q.x - p.x) * u, y: p.y + (q.y - p.y) * u) }
            var tris = [Tri]()
            for i in 0..<10 {
                var b = V2(x: cos(Double(2 * i - 1) * .pi / 10), y: sin(Double(2 * i - 1) * .pi / 10))
                var cc = V2(x: cos(Double(2 * i + 1) * .pi / 10), y: sin(Double(2 * i + 1) * .pi / 10))
                if i % 2 == 0 { swap(&b, &cc) }
                tris.append(Tri(t: 0, a: V2(x: 0, y: 0), b: b, c: cc))
            }
            let n = 4 + Int((k * 3).rounded())
            for _ in 0..<n {
                var next = [Tri]()
                next.reserveCapacity(tris.count * 3)
                for t in tris {
                    if t.t == 0 {
                        let p = lerp(t.a, t.b, 1 / phi)
                        next.append(Tri(t: 0, a: t.c, b: p, c: t.b))
                        next.append(Tri(t: 1, a: p, b: t.c, c: t.a))
                    } else {
                        let q = lerp(t.b, t.a, 1 / phi), rr = lerp(t.b, t.c, 1 / phi)
                        next.append(Tri(t: 1, a: rr, b: t.c, c: t.a))
                        next.append(Tri(t: 1, a: q, b: rr, c: t.b))
                        next.append(Tri(t: 0, a: rr, b: q, c: t.a))
                    }
                }
                tris = next
            }
            let R = s * 0.75, rot = r.next() * tau, ox = (r.next() - 0.5) * s * 0.1, oy = (r.next() - 0.5) * s * 0.1
            func sp(_ p: V2) -> CGPoint {
                CGPoint(x: s / 2 + ox + (p.x * cos(rot) - p.y * sin(rot)) * R, y: s / 2 + oy + (p.x * sin(rot) + p.y * cos(rot)) * R)
            }
            for t in tris {
                let mid = V2(x: (t.b.x + t.c.x) / 2, y: (t.b.y + t.c.y) / 2)
                let ring = Int(hypot(mid.x, mid.y) / 0.22)
                c.setFillColor(t.t == 0 ? cols[0] : cols[(1 + ring % 2) % L])
                c.move(to: sp(t.a)); c.addLine(to: sp(t.b)); c.addLine(to: sp(t.c)); c.closePath()
                c.fillPath()
            }
            c.setStrokeColor(P.bg.cgColor); c.setLineWidth(max(1, s * 0.0025)); c.setLineJoin(.round)
            for t in tris { c.move(to: sp(t.c)); c.addLine(to: sp(t.a)); c.addLine(to: sp(t.b)) }
            c.strokePath()
            return "Robinson triangles split \(n) times,  edge ratio φ = 1.618"

        case .apollonian:
            struct Circ { var k: Double; var x: Double; var y: Double }
            let r1 = 0.22 + r.next() * 0.56, r2 = 1 - r1
            let minR = 0.004 + (1 - k) * 0.03
            let rot = r.next() * tau
            let k1 = 1 / r1, k2 = 1 / r2
            let k3 = k1 + k2 - 1  // Descartes with the outer circle; the root term is exactly 0 here
            let r3 = 1 / k3, x1 = -1 + r1
            let x3 = (x1 * x1 - (r1 + r3) * (r1 + r3) + (1 - r3) * (1 - r3)) / (2 * x1)
            let y3 = max(0, (1 - r3) * (1 - r3) - x3 * x3).squareRoot()
            let O = Circ(k: -1, x: 0, y: 0), c1 = Circ(k: k1, x: x1, y: 0), c2 = Circ(k: k2, x: 1 - r2, y: 0)
            let c3 = Circ(k: k3, x: x3, y: y3), c4 = Circ(k: k3, x: x3, y: -y3)
            var out = [c1, c2, c3, c4]
            func fill(_ a: Circ, _ b: Circ, _ cc: Circ, _ d: Circ) {
                let ke = 2 * (a.k + b.k + cc.k) - d.k
                guard ke > 0, 1 / ke > minR, out.count < 30000 else { return }
                let e = Circ(k: ke,
                             x: (2 * (a.k * a.x + b.k * b.x + cc.k * cc.x) - d.k * d.x) / ke,
                             y: (2 * (a.k * a.y + b.k * b.y + cc.k * cc.y) - d.k * d.y) / ke)
                out.append(e)
                fill(a, b, e, cc); fill(a, cc, e, b); fill(b, cc, e, a)
            }
            for q in [c3, c4] { fill(O, c1, q, c2); fill(O, c2, q, c1); fill(c1, c2, q, O) }
            let R = s * (fit ? fitR - 0.002 : 0.49)
            c.setFillColor(P.bg.mixed(with: P.cols[0], 0.12).cgColor)
            c.fillEllipse(in: CGRect(x: s / 2 - R, y: s / 2 - R, width: 2 * R, height: 2 * R))
            c.setStrokeColor(P.bg.cgColor); c.setLineWidth(max(0.75, s * 0.0015))
            for ci in out {
                let rad = R / ci.k
                guard rad > 0.4 else { continue }
                let px = s / 2 + (ci.x * cos(rot) - ci.y * sin(rot)) * R, py = s / 2 + (ci.x * sin(rot) + ci.y * cos(rot)) * R
                let band = Int(floor(log(ci.k) / log(2.4)))
                c.setFillColor(cols[((band % L) + L) % L])
                let rect = CGRect(x: px - rad, y: py - rad, width: 2 * rad, height: 2 * rad)
                c.fillEllipse(in: rect); c.strokeEllipse(in: rect)
            }
            return "k₄ = k₁ + k₂ + k₃ + 2√(k₁k₂ + k₂k₃ + k₃k₁),  \(out.count) circles"

        case .automaton:
            let rules = [30, 45, 73, 75, 86, 89, 90, 101, 105, 110, 122, 126, 129, 135, 137, 149, 150, 151, 153, 165, 169, 182, 193, 195, 225]
            let rule = r.pick(rules)
            let n = Int((24 + k * 96).rounded())
            var row = [UInt8](repeating: 0, count: n), idx = [Int](repeating: 0, count: n)
            if r.next() < 0.4 { for i in 0..<n { row[i] = r.next() < 0.5 ? 1 : 0 } } else { row[n / 2] = 1 }
            let cell = s / Double(n)
            for y in 0..<n {
                let y0 = floor(Double(y) * cell), y1 = floor(Double(y + 1) * cell)
                for x in 0..<n where row[x] == 1 {
                    let x0 = floor(Double(x) * cell), x1 = floor(Double(x + 1) * cell)
                    c.setFillColor(cols[idx[x] % L])
                    c.fill(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
                }
                var next = row
                for x in 0..<n {
                    let p = Int(row[(x - 1 + n) % n]) * 4 + Int(row[x]) * 2 + Int(row[(x + 1) % n])
                    next[x] = UInt8((rule >> p) & 1); idx[x] = p
                }
                row = next
            }
            return "Rule \(rule): next cell = bit (4·left + 2·self + right) of \(rule),  \(n) cells"

        case .chladni:
            let top = 3 + Int(k * 7)
            let n = 1 + Int(r.next() * Double(top))
            var m = n
            while m == n { m = 1 + Int(r.next() * Double(top)) }
            let sign = r.next() < 0.5 ? 1.0 : -1.0
            let w = 0.05 - k * 0.025
            let line = P.cols[0], pos = P.bg.mixed(with: P.cols[1 % L], 0.16), neg = P.bg.mixed(with: P.cols[2 % L], 0.16)
            let bm = Bitmap(c), nd = Double(n) * .pi, md = Double(m) * .pi
            eachRow(S) { py in
                let yv = (Double(py) + 0.5) / s * 2 - 1
                for px in 0..<S {
                    let xv = (Double(px) + 0.5) / s * 2 - 1
                    let v = cos(nd * xv) * cos(md * yv) + sign * cos(md * xv) * cos(nd * yv)
                    let e = exp(-(v / w) * (v / w))
                    bm.set(px, py, (v > 0 ? pos : neg).mixed(with: line, e))
                }
            }
            return "cos(\(n)πx)cos(\(m)πy) \(sign > 0 ? "+" : "−") cos(\(m)πx)cos(\(n)πy) = 0"

        case .dragon:
            let it = 8 + Int((k * 6).rounded()), N = 1 << it
            let copies = r.next() < 0.5 ? 1 : (r.next() < 0.5 ? 2 : 4)
            let rot = r.next() * tau
            var base = [V2(x: 0, y: 0)]
            base.reserveCapacity(N + 1)
            var dir = 0, x = 0.0, y = 0.0
            let dx = [1.0, 0, -1, 0], dy = [0.0, 1, 0, -1]
            for i in 1...N {
                x += dx[dir]; y += dy[dir]
                base.append(V2(x: x, y: y))
                dir = (dir + ((((i & -i) << 1) & i) != 0 ? 3 : 1)) % 4
            }
            var paths = [[V2]]()
            for cp in 0..<copies {
                let a = rot + Double(cp) * .pi / 2
                paths.append(base.map { V2(x: $0.x * cos(a) - $0.y * sin(a), y: $0.x * sin(a) + $0.y * cos(a)) })
            }
            let pl = placement(paths.flatMap { $0 }, size: s, fit: fit, pad: s * 0.008)
            func sp(_ p: V2) -> CGPoint { CGPoint(x: s / 2 + (p.x - pl.cx) * pl.sc, y: s / 2 + (p.y - pl.cy) * pl.sc) }
            c.setLineWidth(min(s * 0.012, max(s * 0.0012, pl.sc * 0.55)))
            c.setLineJoin(.round); c.setLineCap(.round)
            for (cp, path) in paths.enumerated() {
                let a = P.cols[cp % L], b = P.cols[(cp + 1) % L]
                for ch in stride(from: 0, to: path.count - 1, by: 64) {
                    c.setStrokeColor(a.mixed(with: b, Double(ch) / Double(path.count)).cgColor)
                    c.move(to: sp(path[ch]))
                    for i in (ch + 1)...min(path.count - 1, ch + 64) { c.addLine(to: sp(path[i])) }
                    c.strokePath()
                }
            }
            return "turn n right when ((n & −n) << 1) & n ≠ 0,  2^\(it) segments × \(copies)"

        case .turing:
            let presets: [(Float, Float)] = [(0.0545, 0.062), (0.0367, 0.0649), (0.035, 0.065), (0.078, 0.061),
                                             (0.029, 0.057), (0.037, 0.06), (0.039, 0.058)]
            let (F, K) = r.pick(presets)
            let G = Int((64 + k * 96).rounded()), n = G * G, steps = 3000
            var bufs = (0..<4).map { _ in UnsafeMutablePointer<Float>.allocate(capacity: n) }
            defer { bufs.forEach { $0.deallocate() } }
            bufs[0].initialize(repeating: 1, count: n); bufs[1].initialize(repeating: 0, count: n)
            bufs[2].initialize(repeating: 1, count: n); bufs[3].initialize(repeating: 0, count: n)
            let seeds = 4 + Int(r.next() * 10)
            for _ in 0..<seeds {
                let sx = Int(r.next() * Double(G)), sy = Int(r.next() * Double(G)), sz = 2 + Int(r.next() * 4)
                for yy in sy..<(sy + sz) { for xx in sx..<(sx + sz) { bufs[1][(yy % G) * G + (xx % G)] = 1 } }
            }
            for _ in 0..<steps {
                let u = FloatBuffer(p: bufs[0]), v = FloatBuffer(p: bufs[1]), nu = FloatBuffer(p: bufs[2]), nv = FloatBuffer(p: bufs[3])
                eachRow(G) { y in
                    let ym = ((y - 1 + G) % G) * G, y0 = y * G, yp = ((y + 1) % G) * G
                    for x in 0..<G {
                        let xm = (x - 1 + G) % G, xp = (x + 1) % G, i = y0 + x
                        let a: Float = u.p[i], b: Float = v.p[i]
                        let ua: Float = u.p[ym + x] + u.p[yp + x] + u.p[y0 + xm] + u.p[y0 + xp]
                        let ud: Float = u.p[ym + xm] + u.p[ym + xp] + u.p[yp + xm] + u.p[yp + xp]
                        let va: Float = v.p[ym + x] + v.p[yp + x] + v.p[y0 + xm] + v.p[y0 + xp]
                        let vd: Float = v.p[ym + xm] + v.p[ym + xp] + v.p[yp + xm] + v.p[yp + xp]
                        let la: Float = 0.2 * ua + 0.05 * ud - a
                        let lb: Float = 0.2 * va + 0.05 * vd - b
                        let abb: Float = a * b * b
                        nu.p[i] = min(1, max(0, a + la - abb + F * (1 - a)))
                        nv.p[i] = min(1, max(0, b + 0.5 * lb + abb - (K + F) * b))
                    }
                }
                bufs.swapAt(0, 2); bufs.swapAt(1, 3)
            }
            let v = FloatBuffer(p: bufs[1]), ramp = colourRamp([P.bg] + P.cols), bm = Bitmap(c), g = Double(G)
            eachRow(S) { py in
                let gy = (Double(py) + 0.5) / s * g - 0.5
                let iy = Int(floor(gy)), fy = Float(gy - floor(gy))
                let y0 = ((iy % G) + G) % G, y1 = (y0 + 1) % G
                for px in 0..<S {
                    let gx = (Double(px) + 0.5) / s * g - 0.5
                    let ix = Int(floor(gx)), fx = Float(gx - floor(gx))
                    let x0 = ((ix % G) + G) % G, x1 = (x0 + 1) % G
                    let top: Float = v.p[y0 * G + x0] * (1 - fx) + v.p[y0 * G + x1] * fx
                    let bot: Float = v.p[y1 * G + x0] * (1 - fx) + v.p[y1 * G + x1] * fx
                    let b = Double(top * (1 - fy) + bot * fy)
                    let j = b.isFinite ? min(255, max(0, Int(b * 3 * 255))) * 3 : 0
                    bm.set(px, py, ramp[j], ramp[j + 1], ramp[j + 2])
                }
            }
            return "∂u/∂t = ∇²u − uv² + F(1 − u),  ∂v/∂t = ½∇²v + uv² − (F + k)v,  F = \(fmt(Double(F), 4)), k = \(fmt(Double(K), 4))"

        case .fieldLines:
            let n = 2 + Int(r.next() * 2 + k * 3)
            var poles = [(x: Double, y: Double, q: Double)]()
            for i in 0..<n {
                poles.append((s * (0.18 + r.next() * 0.64), s * (0.18 + r.next() * 0.64), (i % 2 == 0 ? 1 : -1) * (0.6 + r.next() * 0.8)))
            }
            let lines = 10 + Int(k * 26), st = s * 0.004, stopR = s * 0.012, spin = r.next() * tau
            func field(_ x: Double, _ y: Double) -> (Double, Double) {
                var bx = 0.0, by = 0.0
                for p in poles {
                    let dx = x - p.x, dy = y - p.y, r2 = dx * dx + dy * dy + 1e-6, r3 = r2 * r2.squareRoot()
                    bx += p.q * dx / r3; by += p.q * dy / r3
                }
                return (bx, by)
            }
            c.setLineWidth(s * 0.0022); c.setLineCap(.round); c.setLineJoin(.round); c.setAlpha(0.9)
            for (pi, p) in poles.enumerated() where p.q > 0 {
                c.setStrokeColor(cols[(pi / 2) % L])
                for j in 0..<lines {
                    let a = (Double(j) + 0.5) / Double(lines) * tau + spin
                    var x = p.x + cos(a) * stopR, y = p.y + sin(a) * stopR
                    c.move(to: CGPoint(x: x, y: y))
                    for _ in 0..<2500 {
                        let b1 = field(x, y), m1 = hypot(b1.0, b1.1) + 1e-12
                        let b2 = field(x + b1.0 / m1 * st / 2, y + b1.1 / m1 * st / 2), m2 = hypot(b2.0, b2.1) + 1e-12
                        x += b2.0 / m2 * st; y += b2.1 / m2 * st
                        c.addLine(to: CGPoint(x: x, y: y))
                        if x < -0.2 * s || x > 1.2 * s || y < -0.2 * s || y > 1.2 * s { break }
                        if poles.contains(where: { $0.q < 0 && hypot($0.x - x, $0.y - y) < stopR }) { break }
                    }
                    c.strokePath()
                }
            }
            c.setAlpha(1)
            for (pi, p) in poles.enumerated() {
                c.setFillColor(p.q > 0 ? cols[(pi / 2) % L] : cols[L - 1])
                c.fillEllipse(in: CGRect(x: p.x - s * 0.016, y: p.y - s * 0.016, width: s * 0.032, height: s * 0.032))
            }
            return "B(p) = Σ qᵢ(p − pᵢ)/|p − pᵢ|³,  \(n) poles"

        case .orbital:
            let states = [(2, 1, 0), (3, 1, 0), (3, 2, 0), (3, 2, 1), (3, 2, 2), (4, 1, 0), (4, 2, 0), (4, 2, 1), (4, 3, 0),
                          (4, 3, 1), (4, 3, 2), (4, 3, 3), (5, 2, 0), (5, 3, 0), (5, 3, 1), (5, 4, 0), (5, 4, 1), (5, 4, 2)]
            let (n, l, m) = r.pick(states)
            let rot = r.next() * tau, cr = PortableTrig.cos(rot), sr = PortableTrig.sin(rot)
            let view = [0, 0, 9.0, 20, 34, 52][n] * (fit ? 1 : 0.9)
            let psi = UnsafeMutablePointer<Float>.allocate(capacity: S * S)
            defer { psi.deallocate() }
            let buf = FloatBuffer(p: psi)
            eachRow(S) { py in
                let w = ((Double(py) + 0.5) / s * 2 - 1) * view
                for px in 0..<S {
                    let u = ((Double(px) + 0.5) / s * 2 - 1) * view
                    buf.p[py * S + px] = Float(hydrogen(n, l, m, u * cr - w * sr, u * sr + w * cr))
                }
            }
            var peak: Float = 1e-12
            for i in 0..<(S * S) { peak = max(peak, abs(psi[i])) }
            let bm = Bitmap(c), posC = P.cols[0], negC = P.cols[1 % L], bg = P.bg, top = peak
            eachRow(S) { py in
                for px in 0..<S {
                    let v = buf.p[py * S + px]
                    var t = pow(Double(abs(v) / top), 0.7)
                    if fit {
                        let rr = hypot(Double(px) + 0.5 - s / 2, Double(py) + 0.5 - s / 2) / s
                        t *= min(1, max(0, (0.47 - rr) / 0.03))
                    }
                    bm.set(px, py, bg.mixed(with: v >= 0 ? posC : negC, t))
                }
            }
            return "hydrogen ψ(n = \(n), l = \(l), m = \(m)) = Rₙₗ(r)·Yₗᵐ(θ, φ),  x–z slice"

        case .crystal:
            let G = 241, c0 = G / 2
            var grid = [UInt8](repeating: 0, count: G * G)
            grid[c0 * G + c0] = 1
            var cells = [(c0, c0)]
            let target = Int((1200 + k * 5000).rounded()), maxRad = Double(G) * (fit ? 0.445 : 0.48)
            var rmax = 1.0, budget = 40_000_000
            outer: while cells.count < target && rmax < maxRad && budget > 0 {
                let a = r.next() * tau, rl = rmax + 4
                var x = c0 + Int((cos(a) * rl).rounded()), y = c0 + Int((sin(a) * rl).rounded())
                let kill = (rmax + 24) * (rmax + 24)
                while budget > 0 {
                    budget -= 1
                    switch Int(r.next() * 4) {
                    case 0: x += 1
                    case 1: x -= 1
                    case 2: y += 1
                    default: y -= 1
                    }
                    let dx = Double(x - c0), dy = Double(y - c0)
                    if dx * dx + dy * dy > kill || x <= 0 || y <= 0 || x >= G - 1 || y >= G - 1 { continue outer }
                    if grid[y * G + x + 1] | grid[y * G + x - 1] | grid[(y + 1) * G + x] | grid[(y - 1) * G + x] != 0 {
                        grid[y * G + x] = 1
                        cells.append((x, y))
                        rmax = max(rmax, (dx * dx + dy * dy).squareRoot() + 1)
                        continue outer
                    }
                }
            }
            let cell = s / Double(G), dot = cell * 0.62
            for (i, p) in cells.enumerated() {
                let u = Double(i) / Double(cells.count) * Double(L - 1), j = min(L - 2, Int(u))
                c.setFillColor(P.cols[j].mixed(with: P.cols[j + 1], u - Double(j)).cgColor)
                let x = s / 2 + (Double(p.0 - c0)) * cell, y = s / 2 + (Double(p.1 - c0)) * cell
                c.fillEllipse(in: CGRect(x: x - dot, y: y - dot, width: dot * 2, height: dot * 2))
            }
            return "\(cells.count) random walkers, each frozen where it first touches the crystal"

        case .packing:
            let attempts = Int((2500 + k * 14000).rounded())
            let minR = s * 0.006, maxR = s * (0.17 - k * 0.09), gap = s * 0.004, R0 = s * fitR
            var cx = [Double](), cy = [Double](), cr = [Double](), ci = [Int]()
            for _ in 0..<attempts {
                let x = r.next() * s, y = r.next() * s
                var avail = fit ? R0 - hypot(x - s / 2, y - s / 2) : min(x, y, s - x, s - y) - s * 0.02
                if avail < minR + gap { continue }
                for i in 0..<cr.count {
                    avail = min(avail, hypot(x - cx[i], y - cy[i]) - cr[i])
                    if avail < minR + gap { break }
                }
                if avail < minR + gap { continue }
                cx.append(x); cy.append(y); cr.append(min(maxR, avail - gap)); ci.append(Int(r.next() * Double(L)))
            }
            for i in 0..<cr.count {
                c.setFillColor(cols[ci[i]])
                c.fillEllipse(in: CGRect(x: cx[i] - cr[i], y: cy[i] - cr[i], width: cr[i] * 2, height: cr[i] * 2))
                if cr[i] > s * 0.035 {
                    let ri = cr[i] * 0.62
                    c.setStrokeColor(P.bg.cgColor); c.setLineWidth(cr[i] * 0.1)
                    c.strokeEllipse(in: CGRect(x: cx[i] - ri, y: cy[i] - ri, width: ri * 2, height: ri * 2))
                }
            }
            return "\(cr.count) circles, each as large as it can be without touching another"

        case .blocks:
            let n = 4 + Int((k * 4).rounded())
            var h = [[Int]](repeating: [Int](repeating: 0, count: n), count: n), hue = h
            for x in 0..<n {
                for y in x..<n {
                    let v = r.next() < 0.25 ? 0 : 1 + Int(r.next() * 3), ci = Int(r.next() * Double(L))
                    h[x][y] = v; h[y][x] = v; hue[x][y] = ci; hue[y][x] = ci
                }
            }
            let cs = cos(Double.pi / 6)
            func pr(_ x: Double, _ y: Double, _ z: Double) -> V2 { V2(x: (x - y) * cs, y: (x + y) * 0.5 - z) }
            var pts = [V2]()
            for x in 0..<n {
                for y in 0..<n {
                    for (ax, ay) in [(0.0, 0.0), (1, 0), (0, 1), (1, 1)] {
                        pts.append(pr(Double(x) + ax, Double(y) + ay, 0)); pts.append(pr(Double(x) + ax, Double(y) + ay, Double(h[x][y])))
                    }
                }
            }
            let pl = placement(pts, size: s, fit: fit, pad: s * 0.004)
            func sp(_ p: V2) -> CGPoint { CGPoint(x: s / 2 + (p.x - pl.cx) * pl.sc, y: s / 2 + (p.y - pl.cy) * pl.sc) }
            c.setLineWidth(max(0.75, s * 0.002)); c.setLineJoin(.round); c.setStrokeColor(P.bg.cgColor)
            func face(_ q: [V2], _ col: RGB) {
                c.setFillColor(col.cgColor)
                c.move(to: sp(q[0])); for p in q.dropFirst() { c.addLine(to: sp(p)) }; c.closePath()
                c.drawPath(using: .fillStroke)
            }
            let floor = P.bg.mixed(with: P.cols[0], 0.12)
            for x in 0..<n {
                for y in 0..<n {
                    let X = Double(x), Y = Double(y)
                    face([pr(X, Y, 0), pr(X + 1, Y, 0), pr(X + 1, Y + 1, 0), pr(X, Y + 1, 0)], floor)
                }
            }
            for sum in 0...(2 * n - 2) {
                for x in 0..<n {
                    let y = sum - x
                    guard y >= 0 && y < n else { continue }
                    let base = P.cols[hue[x][y]], X = Double(x), Y = Double(y)
                    for zi in 0..<h[x][y] {
                        let z = Double(zi)
                        face([pr(X, Y + 1, z), pr(X + 1, Y + 1, z), pr(X + 1, Y + 1, z + 1), pr(X, Y + 1, z + 1)], base)
                        face([pr(X + 1, Y, z), pr(X + 1, Y + 1, z), pr(X + 1, Y + 1, z + 1), pr(X + 1, Y, z + 1)], base.mixed(with: black, 0.3))
                        face([pr(X, Y, z + 1), pr(X + 1, Y, z + 1), pr(X + 1, Y + 1, z + 1), pr(X, Y + 1, z + 1)], base.mixed(with: white, 0.35))
                    }
                }
            }
            return "\(n)×\(n) height map mirrored across the diagonal,  isometric at 30°"

        case .constellation:
            let faint = Int((150 + k * 500).rounded())
            for _ in 0..<faint {
                let x = r.next() * s, y = r.next() * s, size = s * (0.0008 + pow(r.next(), 3) * 0.004), tw = r.next()
                if fit && hypot(x - s / 2, y - s / 2) > s * fitR - size { continue }
                c.setFillColor(P.bg.mixed(with: P.cols[1 % L], 0.35 + tw * 0.6).cgColor)
                c.fillEllipse(in: CGRect(x: x - size, y: y - size, width: size * 2, height: size * 2))
            }
            let m = 5 + Int(r.next() * 6), lim = s * (fit ? 0.36 : 0.42)
            var stars = [V2](), tries = 0
            while stars.count < m && tries < 500 {
                tries += 1
                let a = r.next() * tau, d = lim * r.next().squareRoot()
                let p = V2(x: s / 2 + cos(a) * d, y: s / 2 + sin(a) * d)
                if stars.allSatisfy({ hypot($0.x - p.x, $0.y - p.y) > s * 0.1 }) { stars.append(p) }
            }
            var inTree = [Bool](repeating: false, count: stars.count), edges = [(Int, Int)]()
            if !stars.isEmpty { inTree[0] = true }
            for _ in 1..<max(1, stars.count) {
                var best = (Double.infinity, 0, 0)
                for i in stars.indices where inTree[i] {
                    for j in stars.indices where !inTree[j] {
                        let d = hypot(stars[i].x - stars[j].x, stars[i].y - stars[j].y)
                        if d < best.0 { best = (d, i, j) }
                    }
                }
                inTree[best.2] = true
                edges.append((best.1, best.2))
            }
            if stars.count > 3 && r.next() < 0.5 {
                let i = Int(r.next() * Double(stars.count)), j = Int(r.next() * Double(stars.count))
                if i != j { edges.append((i, j)) }
            }
            c.setStrokeColor(P.cols[0].cgColor); c.setAlpha(0.75); c.setLineWidth(s * 0.003); c.setLineCap(.round)
            for (i, j) in edges {
                c.move(to: CGPoint(x: stars[i].x, y: stars[i].y)); c.addLine(to: CGPoint(x: stars[j].x, y: stars[j].y))
            }
            c.strokePath(); c.setAlpha(1)
            let glowCol = P.cols[2 % L], space = CGColorSpace(name: CGColorSpace.sRGB)!
            for p in stars {
                let core = s * (0.007 + r.next() * 0.007), pt = CGPoint(x: p.x, y: p.y)
                let glow = CGGradient(colorsSpace: space, colors: [glowCol.cgColor.copy(alpha: 0.55)!, glowCol.cgColor.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
                c.drawRadialGradient(glow, startCenter: pt, startRadius: 0, endCenter: pt, endRadius: s * 0.035, options: [])
                c.setFillColor(glowCol.mixed(with: white, 0.5).cgColor)
                c.fillEllipse(in: CGRect(x: p.x - core, y: p.y - core, width: core * 2, height: core * 2))
            }
            return "\(stars.count) stars joined by their minimum spanning tree"

        default:
            return ""
        }
    }
}

import CoreGraphics
import Foundation

/// The 26 formulas. `id` is also the random-stream salt, shared with the web page.
enum Style: String, CaseIterable, Identifiable, Sendable {
    case phyllotaxis = "phyl"
    case attractor = "clif"
    case julia = "julia"
    case spirograph = "spiro"
    case harmonograph = "harm"
    case flowField = "flow"
    case voronoi = "voro"
    case maurerRose = "rose"
    case truchet = "truch"
    case identicon = "ident"
    case superformula = "super"
    case interference = "moire"
    case mandelbrot = "mandel"
    case lorenz = "lorenz"
    case penrose = "penrose"
    case apollonian = "apollo"
    case automaton = "rule"
    case chladni = "chladni"
    case dragon = "dragon"
    case turing = "turing"
    case fieldLines = "field"
    case orbital = "orbital"
    case crystal = "dla"
    case packing = "pack"
    case blocks = "iso"
    case constellation = "stars"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .phyllotaxis: "Phyllotaxis"
        case .attractor: "Strange attractor"
        case .julia: "Julia set"
        case .spirograph: "Spirograph"
        case .harmonograph: "Harmonograph"
        case .flowField: "Flow field"
        case .voronoi: "Voronoi"
        case .maurerRose: "Maurer rose"
        case .truchet: "Truchet tiles"
        case .identicon: "Identicon"
        case .superformula: "Superformula"
        case .interference: "Interference"
        case .mandelbrot: "Mandelbrot zoom"
        case .lorenz: "Lorenz attractor"
        case .penrose: "Penrose tiling"
        case .apollonian: "Apollonian gasket"
        case .automaton: "Cellular automaton"
        case .chladni: "Chladni figure"
        case .dragon: "Dragon curve"
        case .turing: "Reaction–diffusion"
        case .fieldLines: "Field lines"
        case .orbital: "Electron orbital"
        case .crystal: "Crystal growth"
        case .packing: "Circle packing"
        case .blocks: "Isometric blocks"
        case .constellation: "Constellation"
        }
    }

    var tagline: String {
        switch self {
        case .phyllotaxis: "Sunflower seed spiral"
        case .attractor: "Clifford map"
        case .julia: "z → z² + c"
        case .spirograph: "Hypotrochoid"
        case .harmonograph: "Damped pendulums"
        case .flowField: "Particles on noise"
        case .voronoi: "Nearest-seed cells"
        case .maurerRose: "Rose curve chords"
        case .truchet: "Coin-flip arcs"
        case .identicon: "Mirrored pixel grid"
        case .superformula: "Gielis shapes"
        case .interference: "Overlapping ripples"
        case .mandelbrot: "Deep zoom on the edge"
        case .lorenz: "Chaotic convection"
        case .penrose: "Aperiodic rhombi"
        case .apollonian: "Circles in circles"
        case .automaton: "Elementary rules"
        case .chladni: "Vibrating plate"
        case .dragon: "Folded paper fractal"
        case .turing: "Turing patterns"
        case .fieldLines: "Magnetic poles"
        case .orbital: "Hydrogen wavefunction"
        case .crystal: "Diffusion-limited aggregation"
        case .packing: "Largest-fit circles"
        case .blocks: "Mirrored height map"
        case .constellation: "Spanning-tree stars"
        }
    }
}

extension Style {
    /// Patterns fill the whole square and are not fitted to the circle.
    /// Every other style is a shape that can be fitted inside the circle.
    var isPattern: Bool {
        switch self {
        case .julia, .flowField, .voronoi, .truchet, .interference,
             .mandelbrot, .penrose, .automaton, .chladni, .turing, .fieldLines: true
        default: false
        }
    }
}

private let tau = Double.pi * 2

/// Radius, as a share of the image size, that fitted shapes keep within (the circle is 0.5).
private let safeRadius = 0.46

private func fmt(_ v: Double, _ places: Int) -> String { String(format: "%.\(places)f", v) }

/// Direct access to a bitmap context's pixels (row 0 is the top of the image).
private struct Pixels {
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
}

extension Style {
    /// Draws into a y-down context already filled with the palette background.
    /// Returns the formula with the numbers this seed produced.
    /// Random draws happen in the same order whether or not `fitCircle` is on,
    /// so fitting only rescales the picture; it never changes which picture you get.
    func draw(in c: CGContext, size S: Int, rng r: Rng, palette P: Palette, complexity k: Double, fitCircle fit: Bool) -> String {
        let s = Double(S)
        let cols = P.cols.map(\.cgColor)
        let L = P.cols.count

        switch self {
        case .phyllotaxis:
            let n = Int((250 + k * 1750).rounded())
            let ang = 137.508 + (r.next() - 0.5) * 0.8
            let m = r.pick([8, 13, 21, 34])
            let cs = s * 0.45 / Double(n).squareRoot()
            for i in 1...n {
                let t = Double(i) * ang * .pi / 180
                let rr = cs * Double(i).squareRoot()
                let rad = cs * (0.25 + 0.3 * Double(i) / Double(n))
                c.setFillColor(cols[Int(Double(i % m) / Double(m) * Double(L))])
                c.fillEllipse(in: CGRect(x: s / 2 + rr * cos(t) - rad, y: s / 2 + rr * sin(t) - rad, width: rad * 2, height: rad * 2))
            }
            return "θₙ = n·\(fmt(ang, 3))°,  rₙ = c√n,  \(n) seeds, arms coloured mod \(m)"

        case .attractor:
            var a = 0.0, b = 0.0, p = 0.0, d = 0.0
            var ok = false, tries = 0
            while tries < 40 && !ok {
                a = r.next() * 4 - 2; b = r.next() * 4 - 2; p = r.next() * 4 - 2; d = r.next() * 4 - 2
                var x = 0.1, y = 0.1
                var seen = Set<Int>()
                for i in 0..<4000 {
                    let nx = PortableTrig.sin(a * y) + p * PortableTrig.cos(a * x)
                    y = PortableTrig.sin(b * x) + d * PortableTrig.cos(b * y); x = nx
                    if i > 100 { seen.insert(Int(floor((x + 3) * 10)) * 100 + Int(floor((y + 3) * 10))) }
                }
                ok = seen.count > 350
                tries += 1
            }
            var x = 0.1, y = 0.1
            var x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9
            var sample = [(Double, Double)]()
            sample.reserveCapacity(20000)
            for i in 0..<20000 {
                let nx = PortableTrig.sin(a * y) + p * PortableTrig.cos(a * x)
                y = PortableTrig.sin(b * x) + d * PortableTrig.cos(b * y); x = nx
                if i > 100 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y); sample.append((x, y)) }
            }
            let sc: Double, ox: Double, oy: Double
            if fit {
                // Centre on the box, then scale by the farthest sampled point so the
                // whole attractor sits inside the circle, not just inside the square.
                let mx0 = (x0 + x1) / 2, my0 = (y0 + y1) / 2
                let reach = sample.reduce(0.0) { max($0, hypot($1.0 - mx0, $1.1 - my0)) }
                sc = s * (safeRadius - 0.01) / reach
                ox = s / 2 - mx0 * sc; oy = s / 2 - my0 * sc
            } else {
                sc = s * 0.86 / max(x1 - x0, y1 - y0)
                ox = (s - (x1 - x0) * sc) / 2 - x0 * sc; oy = (s - (y1 - y0) * sc) / 2 - y0 * sc
            }
            let N = Int((s * s * (0.5 + k * 2.5)).rounded())
            var H = [Float](repeating: 0, count: S * S)
            var mx: Float = 1
            H.withUnsafeMutableBufferPointer { h in
                for _ in 0..<N {
                    let nx = PortableTrig.sin(a * y) + p * PortableTrig.cos(a * x)
                    y = PortableTrig.sin(b * x) + d * PortableTrig.cos(b * y); x = nx
                    let px = Int(x * sc + ox), py = Int(y * sc + oy)
                    if px >= 0 && px < S && py >= 0 && py < S {
                        h[py * S + px] += 1
                        mx = max(mx, h[py * S + px])
                    }
                }
            }
            let ramp = colourRamp([P.bg] + P.cols), px = Pixels(c), lm = log(1 + Double(mx))
            for i in 0..<(S * S) {
                let j = min(255, Int(pow(log(1 + Double(H[i])) / lm, 0.7) * 255)) * 3
                px.set(i % S, i / S, ramp[j], ramp[j + 1], ramp[j + 2])
            }
            return "x′ = sin(\(fmt(a, 2))y) + \(fmt(p, 2))cos(\(fmt(a, 2))x),  y′ = sin(\(fmt(b, 2))x) + \(fmt(d, 2))cos(\(fmt(b, 2))y)"

        case .julia:
            let c0 = r.pick([(-0.8, 0.156), (-0.4, 0.6), (0.285, 0.01), (-0.70176, -0.3842), (-0.835, -0.2321),
                             (0.355, 0.355), (-0.162, 1.04), (-0.7269, 0.1889), (0.37, 0.1), (-0.54, 0.54)])
            let cr = c0.0 + (r.next() - 0.5) * 0.01, ci = c0.1 + (r.next() - 0.5) * 0.01
            let mi = Int((50 + k * 200).rounded())
            let ramp = colourRamp([P.bg] + P.cols + [P.cols[0]]), px = Pixels(c), sp = 3.1 / s
            let logMax = log(1 + Double(mi))
            for py in 0..<S {
                for pxi in 0..<S {
                    var zr = (Double(pxi) - s / 2) * sp, zi = (Double(py) - s / 2) * sp, it = 0
                    while zr * zr + zi * zi < 16 && it < mi {
                        let t = zr * zr - zi * zi + cr
                        zi = 2 * zr * zi + ci; zr = t; it += 1
                    }
                    if it == mi {
                        px.set(pxi, py, P.bg.r, P.bg.g, P.bg.b)
                    } else {
                        let nu = Double(it) + 1 - log(log((zr * zr + zi * zi).squareRoot())) / M_LN2
                        let j = max(0, min(255, Int(log(1 + max(0, nu)) / logMax * 255))) * 3
                        px.set(pxi, py, ramp[j], ramp[j + 1], ramp[j + 2])
                    }
                }
            }
            return "z → z² + c,  c = \(fmt(cr, 3)) \(ci < 0 ? "−" : "+") \(fmt(abs(ci), 3))i,  \(mi) iterations"

        case .spirograph:
            let q = 3 + Int(r.next() * 10)
            var p = 1
            repeat { p = 1 + Int(r.next() * Double(q - 1)) } while gcd(p, q) != 1
            let rr = Double(p) / Double(q), n = 1 + Int((k * 3).rounded())
            let ds = (0..<n).map { _ in rr * (0.4 + r.next() * 1.2) }
            let sc = s * 0.44 / ds.map { 1 - rr + $0 }.max()!
            c.setLineWidth(s * 0.0035); c.setLineJoin(.round)
            for (l, d) in ds.enumerated() {
                c.setStrokeColor(cols[l % L])
                let st = 700 * p, rot = Double(l) * .pi / Double(q)
                for i in 0...st {
                    let t = Double(i) / Double(st) * tau * Double(p)
                    let x = (1 - rr) * cos(t) + d * cos((1 - rr) / rr * t)
                    let y = (1 - rr) * sin(t) - d * sin((1 - rr) / rr * t)
                    let pt = CGPoint(x: s / 2 + (x * cos(rot) - y * sin(rot)) * sc, y: s / 2 + (x * sin(rot) + y * cos(rot)) * sc)
                    if i == 0 { c.move(to: pt) } else { c.addLine(to: pt) }
                }
                c.strokePath()
            }
            return "R = 1, r = \(p)/\(q):  x = (R−r)cos t + d·cos((R−r)t/r),  \(n) pen\(n > 1 ? "s" : "")"

        case .harmonograph:
            func fr() -> Double { r.pick([1.0, 2, 3, 4]) + (r.next() - 0.5) * 0.02 }
            let F = [fr(), fr(), fr(), fr()]
            let ph = F.map { _ in r.next() * tau }
            let dm = F.map { _ in 0.002 + r.next() * 0.006 }
            let N = Int((6000 + k * 24000).rounded()), tm = 320.0
            func raw(_ t: Double) -> (Double, Double) {
                (sin(F[0] * t + ph[0]) * exp(-dm[0] * t) + sin(F[1] * t + ph[1]) * exp(-dm[1] * t),
                 sin(F[2] * t + ph[2]) * exp(-dm[2] * t) + sin(F[3] * t + ph[3]) * exp(-dm[3] * t))
            }
            var sc = s * 0.22
            if fit {
                // Both axes can swing to ±2, so the corners of the trace reach past the circle.
                let reach = (0...N).reduce(0.0) { m, i in let (x, y) = raw(Double(i) / Double(N) * tm); return max(m, hypot(x, y)) }
                sc = min(sc, s * safeRadius / reach)
            }
            func pt(_ t: Double) -> CGPoint {
                let (x, y) = raw(t)
                return CGPoint(x: s / 2 + x * sc, y: s / 2 + y * sc)
            }
            c.setLineWidth(s * 0.0018)
            var prev = pt(0)
            for ch in stride(from: 0, to: N, by: 150) {
                let u = Double(ch) / Double(N) * Double(L - 1), j = min(L - 2, Int(u))
                c.setStrokeColor(P.cols[j].mixed(with: P.cols[j + 1], u - Double(j)).cgColor)
                c.move(to: prev)
                for i in (ch + 1)...min(N, ch + 150) {
                    prev = pt(Double(i) / Double(N) * tm)
                    c.addLine(to: prev)
                }
                c.strokePath()
            }
            return "x = Σ sin(fᵢt + φᵢ)·e^(−dᵢt),  ratio ≈ \(Int(F[0].rounded())):\(Int(F[2].rounded()))"

        case .flowField:
            let M = 64
            let V = (0..<(M * M)).map { _ in Double(Float(r.next())) }
            func g(_ x: Int, _ y: Int) -> Double { V[((y % M + M) % M) * M + ((x % M + M) % M)] }
            func noise(_ x: Double, _ y: Double) -> Double {
                let xi = Int(floor(x)), yi = Int(floor(y)), u = x - Double(xi), v = y - Double(yi)
                let a = u * u * (3 - 2 * u), b = v * v * (3 - 2 * v)
                let t = g(xi, yi) + (g(xi + 1, yi) - g(xi, yi)) * a
                let w = g(xi, yi + 1) + (g(xi + 1, yi + 1) - g(xi, yi + 1)) * a
                return t + (w - t) * b
            }
            let fq = 2 + r.next() * 3, n = Int((150 + k * 900).rounded()), st = s * 0.006
            c.setLineCap(.round); c.setAlpha(0.85)
            for _ in 0..<n {
                var x = r.next() * s, y = r.next() * s
                c.setStrokeColor(r.pick(cols))
                c.setLineWidth(s * (0.002 + r.next() * 0.006))
                c.move(to: CGPoint(x: x, y: y))
                for _ in 0..<80 {
                    let a = noise(x / s * fq, y / s * fq) * tau * 2
                    x += cos(a) * st; y += sin(a) * st
                    c.addLine(to: CGPoint(x: x, y: y))
                }
                c.strokePath()
            }
            c.setAlpha(1)
            return "each particle steps along θ = 4π·noise(\(fmt(fq, 2))x, \(fmt(fq, 2))y),  \(n) particles"

        case .voronoi:
            let n = Int((6 + k * 44).rounded()), e = s * 0.006
            var X = [Double](), Y = [Double](), C = [RGB]()
            for _ in 0..<n { X.append(r.next() * s); Y.append(r.next() * s); C.append(r.pick(P.cols)) }
            let px = Pixels(c)
            for y in 0..<S {
                for x in 0..<S {
                    var d1 = 1e12, d2 = 1e12, best = 0
                    for i in 0..<n {
                        let dx = Double(x) - X[i], dy = Double(y) - Y[i], dd = dx * dx + dy * dy
                        if dd < d1 { d2 = d1; d1 = dd; best = i } else if dd < d2 { d2 = dd }
                    }
                    let col = d2.squareRoot() - d1.squareRoot() < e ? P.bg : C[best]
                    px.set(x, y, col.r, col.g, col.b)
                }
            }
            return "\(n) seeds; every pixel takes the colour of its nearest seed"

        case .maurerRose:
            let n = 2 + Int(r.next() * 7)
            var d = 1
            repeat { d = 1 + Int(r.next() * 359) } while gcd(d, 360) > 4
            let sc = s * 0.44
            func pt(_ t: Double) -> CGPoint {
                let rr = sin(Double(n) * t)
                return CGPoint(x: s / 2 + rr * cos(t) * sc, y: s / 2 + rr * sin(t) * sc)
            }
            c.setLineWidth(s * (0.004 - k * 0.0025)); c.setStrokeColor(cols[0]); c.setAlpha(0.85)
            for i in 0...360 {
                let p = pt(Double(i * d) * .pi / 180)
                if i == 0 { c.move(to: p) } else { c.addLine(to: p) }
            }
            c.strokePath(); c.setAlpha(1)
            c.setLineWidth(s * 0.008); c.setStrokeColor(cols[1 % L])
            for i in 0...1440 {
                let p = pt(Double(i) / 1440 * tau)
                if i == 0 { c.move(to: p) } else { c.addLine(to: p) }
            }
            c.strokePath()
            return "r = sin(\(n)θ), joined at θ = k·\(d)° for k = 0…360"

        case .truchet:
            let n = 3 + Int((k * 11).rounded()), cell = s / Double(n)
            let tiles = (0..<(n * n)).map { _ in r.next() < 0.5 }
            let a = r.pick(P.cols)
            let others = P.cols.filter { $0 != a }
            let b = others.isEmpty ? a : r.pick(others)
            let h = cell / 2
            func arc(_ cx: Double, _ cy: Double, _ a0: Double) {
                // Overshoot each end a little so neighbouring tiles join without a hairline seam.
                let start = a0 - 0.03, span = Double.pi / 2 + 0.06
                c.move(to: CGPoint(x: cx + h * cos(start), y: cy + h * sin(start)))
                for q in 1...16 {
                    let t = start + Double(q) / 16 * span
                    c.addLine(to: CGPoint(x: cx + h * cos(t), y: cy + h * sin(t)))
                }
            }
            c.setLineCap(.butt)
            for (col, w) in [(a, cell * 0.3), (b, cell * 0.1)] {
                c.setStrokeColor(col.cgColor); c.setLineWidth(w)
                for (i, t) in tiles.enumerated() {
                    let x = Double(i % n) * cell, y = Double(i / n) * cell
                    if t { arc(x, y, 0); arc(x + cell, y + cell, .pi) } else { arc(x + cell, y, .pi / 2); arc(x, y + cell, .pi * 1.5) }
                }
                c.strokePath()
            }
            return "\(n)×\(n) quarter-circle tiles, each turned 0° or 90° by a coin flip"

        case .identicon:
            // Fitted, the grid is the square inscribed in the safe circle, so its corners stay visible.
            let n = 5 + 2 * Int((k * 3).rounded())
            let m = fit ? s * (1 - 2 * safeRadius / 2.0.squareRoot()) / 2 : s * 0.12
            let cs = (s - 2 * m) / Double(n)
            let a = r.pick(cols), b = r.pick(cols)
            for y in 0..<n {
                for x in 0..<((n + 1) / 2) where r.next() < 0.5 {
                    c.setFillColor(r.next() < 0.75 ? a : b)
                    for xx in [x, n - 1 - x] {
                        c.fill(CGRect(x: floor(m + Double(xx) * cs), y: floor(m + Double(y) * cs), width: ceil(cs) + 1, height: ceil(cs) + 1))
                    }
                }
            }
            return "\(n)×\(n) grid, mirrored so cell(x, y) = cell(\(n - 1)−x, y)"

        case .superformula:
            let m = r.pick([3.0, 4, 5, 6, 7, 8, 12])
            let n1 = 0.3 + r.next() * 5, n2 = 0.3 + r.next() * 5
            let n3 = r.next() < 0.5 ? n2 : 0.3 + r.next() * 5
            let layers = Int((4 + k * 16).rounded()), rot = (r.next() - 0.5) * 0.4
            func sf(_ p: Double) -> Double { pow(pow(abs(cos(m * p / 4)), n2) + pow(abs(sin(m * p / 4)), n3), -1 / n1) }
            var mx = 0.0
            for i in 0..<720 { let v = sf(Double(i) / 720 * tau); if v.isFinite { mx = max(mx, v) } }
            for l in 0..<layers {
                let sc = (1 - Double(l) / Double(layers)) * s * 0.46 / mx, ro = Double(l) * rot
                c.setFillColor(cols[l % L])
                for i in 0...720 {
                    let p = Double(i) / 720 * tau, v = min(mx, sf(p)) * sc
                    let pt = CGPoint(x: s / 2 + v * cos(p + ro), y: s / 2 + v * sin(p + ro))
                    if i == 0 { c.move(to: pt) } else { c.addLine(to: pt) }
                }
                c.fillPath()
            }
            return "r(φ) = (|cos(mφ/4)|^\(fmt(n2, 1)) + |sin(mφ/4)|^\(fmt(n3, 1)))^(−1/\(fmt(n1, 1))),  m = \(Int(m))"

        case .interference:
            let m = 2 + Int(r.next() * 2)
            var cx = [Double](), cy = [Double](), fq = [Double]()
            for _ in 0..<m {
                cx.append(s * (0.2 + r.next() * 0.6)); cy.append(s * (0.2 + r.next() * 0.6))
                fq.append((14 + k * 60) / s * tau * (0.8 + r.next() * 0.4))
            }
            let stops = [P.bg] + P.cols, bands = stops.count, px = Pixels(c)
            for y in 0..<S {
                for x in 0..<S {
                    var v = 0.0
                    for i in 0..<m { v += sin(hypot(Double(x) - cx[i], Double(y) - cy[i]) * fq[i]) }
                    let col = stops[min(bands - 1, max(0, Int(floor((v / Double(m) * 0.5 + 0.5) * Double(bands)))))]
                    px.set(x, y, col.r, col.g, col.b)
                }
            }
            return "colour = band of Σ sin(fᵢ·|p − cᵢ|) over \(m) ripple centres"

        case .mandelbrot, .lorenz, .penrose, .apollonian, .automaton, .chladni, .dragon,
             .turing, .fieldLines, .orbital, .crystal, .packing, .blocks, .constellation:
            return drawMore(in: c, size: S, rng: r, palette: P, complexity: k, fitCircle: fit)
        }
    }
}

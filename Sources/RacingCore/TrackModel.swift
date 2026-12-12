import Foundation

public func clampD(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    v < lo ? lo : (v > hi ? hi : v)
}

public struct Point2 {
    public var x: Double
    public var z: Double
    public init(_ x: Double, _ z: Double) { self.x = x; self.z = z }
}

/// The circuit.
///
/// The centreline is a polar curve r(theta) with one sector replaced by a
/// straight chord, so the main straight is part of the loop, the shape is
/// star-like and can never cross itself.  Elevation is mostly flat with a few
/// hills: each hill is a smooth step up, a flat top, then a smooth step down.
public final class TrackModel {
    public static let halfWidth: Double = 7.0
    public static let lineLimit: Double = 4.4
    public static let laneOffset: Double = 2.5
    public static let vMax: Double = 82.0
    public static let aLat: Double = 32.0
    public static let aBrake: Double = 40.0
    public static let aDrive: Double = 15.0
    public static let lookAhead: Double = 220.0
    public static let targetLength: Double = 2000.0

    // Layout of the polar curve.
    static let radius: Double = 250.0
    static let harmonics: [(Int, Double, Double)] = [
        (3, 26.0, 0.70),
        (5, 30.0, 2.20),
        (7, 26.0, 4.40),
        (11, 16.0, 1.10),
        (2, 8.0, 5.30),
        (9, 12.0, 3.00),
    ]
    static let chordStartDeg: Double = 0.0
    static let chordEndDeg: Double = 104.0

    // (centre_u, half_width_u, edge_u, height_m)
    static let bumps: [(Double, Double, Double, Double)] = [
        (0.150, 0.030, 0.024, 3.0),
        (0.300, 0.022, 0.022, -1.7),
        (0.470, 0.026, 0.023, 2.8),
        (0.640, 0.018, 0.020, -1.4),
        (0.790, 0.026, 0.023, 2.9),
        (0.915, 0.018, 0.020, -1.6),
    ]

    public private(set) var n = 0
    public private(set) var step: Double = 1.0
    public private(set) var length: Double = 1.0
    public private(set) var px: [Double] = []
    public private(set) var pz: [Double] = []
    public private(set) var py: [Double] = []
    public private(set) var tx: [Double] = []
    public private(set) var tz: [Double] = []
    public private(set) var slope: [Double] = []
    public private(set) var racing: [Double] = []
    public private(set) var curv: [Double] = []
    public private(set) var vlim: [Double] = []
    public private(set) var centerK: [Double] = []

    public init() {
        build()
    }

    // MARK: - elevation

    static func elevation(_ u: Double) -> Double {
        let tau = 2.0 * Double.pi
        var y = 0.35 * sin(2.0 * tau * u + 0.7)

        func step(_ x: Double) -> Double {
            let c = clampD(x, 0.0, 1.0)
            return c * c * (3.0 - 2.0 * c)
        }

        for (c, hw, e, a) in TrackModel.bumps {
            var d = u - c
            d -= (d).rounded()                 // wrap to -0.5 ... 0.5
            let rise = step((d + hw) / e)
            let fall = step((d - hw + e) / e)
            y += a * (rise - fall)
        }
        return y
    }

    // MARK: - build

    static func radiusAt(_ theta: Double) -> Double {
        var r = TrackModel.radius
        for (k, a, ph) in TrackModel.harmonics {
            r += a * cos(Double(k) * theta + ph)
        }
        return r
    }

    static func polarPoint(_ theta: Double) -> Point2 {
        let r = radiusAt(theta)
        return Point2(r * cos(theta), r * sin(theta))
    }

    /// Replace the kink at pts[index] with a circular arc.
    static func cornerBlend(_ pts: [Point2], _ index: Int, _ radius: Double, steps: Int = 26) -> [Point2] {
        let count = pts.count
        let a = pts[(index - 1 + count) % count]
        let b = pts[index]
        let c = pts[(index + 1) % count]
        var u1x = b.x - a.x, u1z = b.z - a.z
        let m1 = hypot(u1x, u1z)
        u1x /= m1; u1z /= m1
        var u2x = c.x - b.x, u2z = c.z - b.z
        let m2 = hypot(u2x, u2z)
        u2x /= m2; u2z /= m2
        let phi = atan2(u1x * u2z - u1z * u2x, u1x * u2x + u1z * u2z)
        if abs(phi) < 1e-4 { return [b] }
        var t = radius * tan(abs(phi) / 2.0)
        t = min(t, 0.45 * min(m1, m2))
        let rad = t / tan(abs(phi) / 2.0)
        let s = Point2(b.x - u1x * t, b.z - u1z * t)
        let e = Point2(b.x + u2x * t, b.z + u2z * t)
        let side: Double = phi > 0 ? 1.0 : -1.0
        let cx = s.x - u1z * side * rad
        let cz = s.z + u1x * side * rad
        let a0 = atan2(s.z - cz, s.x - cx)
        var out: [Point2] = [s]
        for k in 1..<steps {
            let ang = a0 + phi * (Double(k) / Double(steps))
            out.append(Point2(cx + rad * cos(ang), cz + rad * sin(ang)))
        }
        out.append(e)
        return out
    }

    static func buildCenterline() -> [Point2] {
        let a0 = TrackModel.chordStartDeg * Double.pi / 180.0
        let a1 = TrackModel.chordEndDeg * Double.pi / 180.0
        let p0 = polarPoint(a0)
        let p1 = polarPoint(a1)

        var pts: [Point2] = []
        let chord = hypot(p1.x - p0.x, p1.z - p0.z)
        let steps = max(2, Int(chord / 2.0))
        for k in 0..<steps {
            let f = Double(k) / Double(steps)
            pts.append(Point2(p0.x + (p1.x - p0.x) * f, p0.z + (p1.z - p0.z) * f))
        }

        let arcSteps = 3600
        for k in 0...arcSteps {
            let th = a1 + (a0 + 2.0 * Double.pi - a1) * (Double(k) / Double(arcSteps))
            pts.append(polarPoint(th))          // last one lands back on p0
        }
        pts.removeLast()

        // smooth the two junctions where the straight meets the curve
        let j = steps
        let blend = cornerBlend(pts, j, 40.0)
        var out: [Point2] = []
        out.append(contentsOf: pts[0..<j])
        out.append(contentsOf: blend)
        out.append(contentsOf: pts[(j + 1)...])
        return out
    }

    static func polylineLength(_ pts: [Point2]) -> Double {
        var total = 0.0
        for i in 0..<(pts.count - 1) {
            total += hypot(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z)
        }
        return total
    }

    static func resampleClosed(_ pts: [Point2], _ wanted: Double) -> ([Point2], Double) {
        var seg: [Double] = []
        var total = 0.0
        for i in 0..<(pts.count - 1) {
            let d = hypot(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z)
            seg.append(d)
            total += d
        }
        let count = max(4, Int(total / wanted + 0.5))
        let step = total / Double(count)
        var out: [Point2] = []
        out.reserveCapacity(count)
        var i = 0
        var acc = 0.0
        for k in 0..<count {
            let target = Double(k) * step
            while acc + seg[i] < target && i < seg.count - 1 {
                acc += seg[i]
                i += 1
            }
            let t = seg[i] <= 1e-9 ? 0.0 : (target - acc) / seg[i]
            let a = pts[i], b = pts[i + 1]
            out.append(Point2(a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t))
        }
        return (out, step)
    }

    static func smooth(_ values: [Double], radius: Int, passes: Int) -> [Double] {
        let n = values.count
        var v = values
        var out = values
        for _ in 0..<passes {
            for i in 0..<n {
                var s = 0.0
                for o in -radius...radius {
                    s += v[((i + o) % n + n) % n]
                }
                out[i] = s / Double(2 * radius + 1)
            }
            v = out
        }
        return v
    }

    static func curvature(_ x: [Double], _ z: [Double], _ step: Double, span: Int = 2) -> [Double] {
        let n = x.count
        var k = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let j = (i + span) % n
            let h = (i - span + n) % n
            var ax = x[i] - x[h], az = z[i] - z[h]
            let m = hypot(ax, az)
            ax /= m; az /= m
            var bx = x[j] - x[i], bz = z[j] - z[i]
            let mb = hypot(bx, bz)
            bx /= mb; bz /= mb
            k[i] = atan2(ax * bz - az * bx, ax * bx + az * bz) / (2.0 * step)
        }
        return k
    }

    private func build() {
        let center = TrackModel.buildCenterline()
        let scale = TrackModel.targetLength / TrackModel.polylineLength(center)
        let scaled = center.map { Point2($0.x * scale, $0.z * scale) }
        let (pts, st) = TrackModel.resampleClosed(scaled, 1.0)
        n = pts.count
        step = st
        length = st * Double(n)
        px = pts.map { $0.x }
        pz = pts.map { $0.z }
        py = (0..<n).map { TrackModel.elevation(Double($0) / Double(n)) }

        tx = [Double](repeating: 0, count: n)
        tz = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let ax = px[(i + 1) % n] - px[(i - 1 + n) % n]
            let az = pz[(i + 1) % n] - pz[(i - 1 + n) % n]
            let m = hypot(ax, az)
            tx[i] = ax / m
            tz[i] = az / m
        }

        slope = (0..<n).map { (py[($0 + 1) % n] - py[($0 - 1 + n) % n]) / (2.0 * step) }
        centerK = TrackModel.smooth(TrackModel.curvature(px, pz, step), radius: 2, passes: 3)
        racing = racingLine()
        let (k, _, _) = curvatureOf(racing)
        curv = TrackModel.smooth(k, radius: 3, passes: 2)
        vlim = curv.map { min(TrackModel.vMax, sqrt(TrackModel.aLat / max(abs($0), 1e-5))) }
    }

    // MARK: - queries

    public func normalX(_ i: Int) -> Double { -tz[((i % n) + n) % n] }
    public func normalZ(_ i: Int) -> Double { tx[((i % n) + n) % n] }

    public func point(_ index: Int, offset: Double) -> Point2 {
        let i = ((index % n) + n) % n
        return Point2(px[i] + offset * -tz[i], pz[i] + offset * tx[i])
    }

    public func height(_ index: Int) -> Double { py[((index % n) + n) % n] }

    public func index(at s: Double) -> Int {
        let i = Int((s / step).rounded()) % n
        return i < 0 ? i + n : i
    }

    private func curvatureOf(_ d: [Double]) -> ([Double], [Double], [Double]) {
        let lx = (0..<n).map { px[$0] - tz[$0] * d[$0] }
        let lz = (0..<n).map { pz[$0] + tx[$0] * d[$0] }
        return (TrackModel.curvature(lx, lz, step), lx, lz)
    }

    private func racingLine() -> [Double] {
        var best: (Double, [Double])?
        for sign in [1.0, -1.0] {
            var raw = [Double](repeating: 0, count: n)
            for i in 0..<n {
                raw[i] = clampD(sign * centerK[i] * 150.0, -1.0, 1.0) * TrackModel.lineLimit
            }
            raw = TrackModel.smooth(raw, radius: 7, passes: 3)
            let cand = raw.map { clampD($0, -TrackModel.lineLimit, TrackModel.lineLimit) }
            let (kk, _, _) = curvatureOf(cand)
            let score = kk.map { abs($0) }.max() ?? 0
            if best == nil || score < best!.0 { best = (score, cand) }
        }
        return best!.1
    }

    /// Nearest sample to a world point, searching around a hint index.
    public func nearestIndex(x wx: Double, z wz: Double, hint: Int, window: Int = 40) -> (index: Int, offset: Double) {
        var bestI = hint
        var bestD = Double.greatestFiniteMagnitude
        for o in -window...window {
            let i = ((hint + o) % n + n) % n
            let dx = wx - px[i], dz = wz - pz[i]
            let d = dx * dx + dz * dz
            if d < bestD { bestD = d; bestI = i }
        }
        let dx = wx - px[bestI], dz = wz - pz[bestI]
        let off = -dx * tz[bestI] + dz * tx[bestI]
        return (bestI, off)
    }

    public func laneTarget(_ index: Int, lane: Double) -> Double {
        clampD(racing[((index % n) + n) % n] * 0.5 + lane * TrackModel.laneOffset,
               -TrackModel.lineLimit, TrackModel.lineLimit)
    }

    /// Straight sections: runs of near-zero centreline curvature, in metres.
    public func straights(minLength: Double = 35.0) -> [Double] {
        let flat = (0..<n).map { abs(centerK[$0]) < 1.0 / 260.0 }
        var out: [Double] = []
        var start: Int?
        var i = 0
        while i < n * 2 {
            let f = flat[i % n]
            if f && start == nil { start = i }
            if !f, let s = start {
                if i - s < n { out.append(Double(i - s) * step) }
                start = nil
            }
            i += 1
        }
        if let s = start, n * 2 - s < n { out.append(Double(n * 2 - s) * step) }
        return out.filter { $0 >= minLength }
    }

    public func cornerCount(thresholdRadius: Double = 110.0) -> Int {
        let k = TrackModel.smooth(centerK, radius: 3, passes: 3)
        var peaks = 0
        var i = 0
        while i < n {
            var best = i
            var j = i
            while j < n && j - i < 45 {
                if abs(k[j]) > abs(k[best]) { best = j }
                j += 1
            }
            if abs(k[best]) > 1.0 / thresholdRadius { peaks += 1 }
            i += 45
        }
        return peaks
    }
}

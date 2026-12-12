import Foundation
import RacingCore

/// Static world geometry, built once from the track.
public final class TrackScene {
    struct Tri {
        var a: Vec3
        var b: Vec3
        var c: Vec3
        var colour: UInt32
        var centre: Vec3
        var emissive: Bool = false
    }

    private(set) var triangles: [Tri] = []
    public let track: TrackModel
    let lightDir: Vec3

    static let grass = rgb(0.22, 0.40, 0.20)
    static let grassDark = rgb(0.16, 0.32, 0.15)
    static let tarmac = rgb(0.26, 0.27, 0.30)
    static let kerbRed = rgb(0.80, 0.14, 0.14)
    static let kerbWhite = rgb(0.92, 0.92, 0.92)
    static let barrier = rgb(0.86, 0.86, 0.90)
    static let barrierBlue = rgb(0.20, 0.35, 0.75)

    public init(track: TrackModel) {
        self.track = track
        self.lightDir = norm(Vec3(-0.55, 0.78, 0.30))
        build()
    }

    private func addQuad(_ p0: Vec3, _ p1: Vec3, _ p2: Vec3, _ p3: Vec3, _ c: UInt32) {
        let centre = mul(add(add(p0, p1), add(p2, p3)), 0.25)
        triangles.append(Tri(a: p0, b: p1, c: p2, colour: c, centre: centre))
        triangles.append(Tri(a: p0, b: p2, c: p3, colour: c, centre: centre))
    }

    private func addTri(_ p0: Vec3, _ p1: Vec3, _ p2: Vec3, _ c: UInt32) {
        let centre = mul(add(add(p0, p1), p2), 1.0 / 3.0)
        triangles.append(Tri(a: p0, b: p1, c: p2, colour: c, centre: centre))
    }

    private func addBox(_ x: Double, _ y: Double, _ z: Double,
                        _ sx: Double, _ sy: Double, _ sz: Double,
                        _ c: UInt32, yaw: Double = 0) {
        let hx = sx / 2, hy = sy / 2, hz = sz / 2
        let cs = cos(yaw), sn = sin(yaw)
        func corner(_ dx: Double, _ dy: Double, _ dz: Double) -> Vec3 {
            Vec3(x + dx * cs + dz * sn, y + dy, z - dx * sn + dz * cs)
        }
        let p = [
            corner(-hx, -hy, -hz), corner(hx, -hy, -hz), corner(hx, -hy, hz), corner(-hx, -hy, hz),
            corner(-hx, hy, -hz), corner(hx, hy, -hz), corner(hx, hy, hz), corner(-hx, hy, hz),
        ]
        addQuad(p[4], p[5], p[6], p[7], shade(c, 1.0))      // top
        addQuad(p[0], p[1], p[5], p[4], shade(c, 0.78))     // sides
        addQuad(p[1], p[2], p[6], p[5], shade(c, 0.86))
        addQuad(p[2], p[3], p[7], p[6], shade(c, 0.70))
        addQuad(p[3], p[0], p[4], p[7], shade(c, 0.74))
        addQuad(p[0], p[3], p[2], p[1], shade(c, 0.55))     // bottom
    }

    private func build() {
        let n = track.n
        let half = TrackModel.halfWidth

        // ground: a wide strip either side of the road, so the world has a floor
        for i in 0..<n {
            let j = (i + 1) % n
            let nx = -track.tz[i], nz = track.tx[i]
            let nx2 = -track.tz[j], nz2 = track.tx[j]
            let y = track.py[i], y2 = track.py[j]
            for side in [-1.0, 1.0] {
                let innerY = y - 0.05
                let p0 = Vec3(track.px[i] + nx * side * half, innerY, track.pz[i] + nz * side * half)
                let p1 = Vec3(track.px[j] + nx2 * side * half, y2 - 0.05, track.pz[j] + nz2 * side * half)
                let p2 = Vec3(track.px[j] + nx2 * side * 70.0, y2 - 2.5, track.pz[j] + nz2 * side * 70.0)
                let p3 = Vec3(track.px[i] + nx * side * 70.0, y - 2.5, track.pz[i] + nz * side * 70.0)
                let c = (i / 7) % 2 == 0 ? TrackScene.grass : TrackScene.grassDark
                addQuad(p0, p1, p2, p3, c)
            }
        }

        // far ground, so the world has a horizon instead of sky below it
        let floorY = -2.8
        let big = 9000.0
        // the plain is drawn without fog, so the far distance stays green
        // instead of fading to the colour of the sky (which reads as water)
        let plain = shade(TrackScene.grass, 0.88)
        let pc = Vec3(0, floorY, 0)
        let corners = [Vec3(-big, floorY, -big), Vec3(big, floorY, -big),
                       Vec3(big, floorY, big), Vec3(-big, floorY, big)]
        for k in 0..<4 {
            let a = corners[k], b = corners[(k + 1) % 4]
            // centre at the origin so distance culling never drops the plain
            triangles.append(Tri(a: a, b: b, c: pc, colour: plain, centre: pc, emissive: true))
        }

        // road surface
        for i in 0..<n {
            let j = (i + 1) % n
            let nx = -track.tz[i], nz = track.tx[i]
            let nx2 = -track.tz[j], nz2 = track.tx[j]
            let y = track.py[i] + 0.02, y2 = track.py[j] + 0.02
            let c = i % 3 == 0 ? shade(TrackScene.tarmac, 1.06) : TrackScene.tarmac
            addQuad(Vec3(track.px[i] - nx * half, y, track.pz[i] - nz * half),
                    Vec3(track.px[j] - nx2 * half, y2, track.pz[j] - nz2 * half),
                    Vec3(track.px[j] + nx2 * half, y2, track.pz[j] + nz2 * half),
                    Vec3(track.px[i] + nx * half, y, track.pz[i] + nz * half), c)

            // kerbs on both sides
            for side in [-1.0, 1.0] {
                let kc = (i / 3) % 2 == 0 ? TrackScene.kerbRed : TrackScene.kerbWhite
                let a0 = half, a1 = half + 0.9
                addQuad(Vec3(track.px[i] + nx * side * a0, y + 0.03, track.pz[i] + nz * side * a0),
                        Vec3(track.px[j] + nx2 * side * a0, y2 + 0.03, track.pz[j] + nz2 * side * a0),
                        Vec3(track.px[j] + nx2 * side * a1, y2 + 0.05, track.pz[j] + nz2 * side * a1),
                        Vec3(track.px[i] + nx * side * a1, y + 0.05, track.pz[i] + nz * side * a1), kc)
            }

            // barrier posts and rail every 8 m
            if i % 8 == 0 {
                for side in [-1.0, 1.0] {
                    let bx = track.px[i] + nx * side * (half + 4.2)
                    let bz = track.pz[i] + nz * side * (half + 4.2)
                    addBox(bx, y + 0.45, bz, 0.14, 0.9, 0.14, TrackScene.barrier)
                    addBox(bx, y + 1.0, bz, 0.10, 0.34, 1.6,
                           side > 0 ? TrackScene.barrierBlue : TrackScene.barrier, yaw: atan2(track.tx[i], track.tz[i]))
                }
            }
        }

        // start / finish line and gantry
        let si = 6
        let sx = track.px[si], sz = track.pz[si]
        let snx = -track.tz[si], snz = track.tx[si]
        let sy = track.py[si]
        for k in 0..<14 {
            for row in 0..<2 {
                let c = (k + row) % 2 == 0 ? rgb(0.95, 0.95, 0.95) : rgb(0.10, 0.10, 0.10)
                let o0 = -half + Double(k) * (2 * half / 14)
                let o1 = o0 + 2 * half / 14
                let along0 = -0.6 + Double(row) * 0.6
                let along1 = along0 + 0.6
                addQuad(Vec3(sx + snx * o0 + track.tx[si] * along0, sy + 0.04, sz + snz * o0 + track.tz[si] * along0),
                        Vec3(sx + snx * o1 + track.tx[si] * along0, sy + 0.04, sz + snz * o1 + track.tz[si] * along0),
                        Vec3(sx + snx * o1 + track.tx[si] * along1, sy + 0.04, sz + snz * o1 + track.tz[si] * along1),
                        Vec3(sx + snx * o0 + track.tx[si] * along1, sy + 0.04, sz + snz * o0 + track.tz[si] * along1), c)
            }
        }
        addBox(sx, sy + 6.5, sz, 15.5, 0.5, 0.6, rgb(0.20, 0.22, 0.26), yaw: atan2(track.tx[si], track.tz[si]))
        for s in [-7.6, 7.6] {
            addBox(sx + snx * s, sy + 3.2, sz + snz * s, 0.4, 6.4, 0.4, rgb(0.22, 0.24, 0.28),
                   yaw: atan2(track.tx[si], track.tz[si]))
        }

        // grandstands on the main straight
        for spot in [40, 130, 215] {
            let i = spot % n
            let nx = -track.tz[i], nz = track.tx[i]
            let y = track.py[i]
            let yaw = atan2(track.tx[i], track.tz[i])
            let bx = track.px[i] + nx * 16.0
            let bz = track.pz[i] + nz * 16.0
            addBox(bx, y + 1.4, bz, 5.0, 2.8, 30.0, rgb(0.42, 0.44, 0.48), yaw: yaw)
            // stepped seating, one slab per tier so the crowd reads as rows
            for tier in 0..<4 {
                let ty = y + 2.6 + Double(tier) * 0.85
                let off = -2.2 + Double(tier) * 0.9
                addBox(track.px[i] + nx * (16.0 + off), ty, track.pz[i] + nz * (16.0 + off),
                       0.9, 0.85, 30.0, tier % 2 == 0 ? rgb(0.72, 0.20, 0.22) : rgb(0.20, 0.32, 0.62), yaw: yaw)
            }
            // roof and its posts
            addBox(bx, y + 7.0, bz, 6.4, 0.35, 31.0, rgb(0.88, 0.90, 0.94), yaw: yaw)
            for sgn in [-1.0, 1.0] {
                addBox(bx + nx * sgn * 2.8, y + 4.6, bz + nz * sgn * 2.8, 0.35, 5.2, 0.35, rgb(0.78, 0.80, 0.84))
            }
        }

        landscape()

        // trees, placed deterministically either side of the track
        var seed: UInt64 = 12345
        func rand() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
        }
        for _ in 0..<220 {
            let i = Int(rand() * Double(n)) % n
            let side: Double = rand() > 0.5 ? 1 : -1
            let off = 14.0 + rand() * 45.0
            let nx = -track.tz[i], nz = track.tx[i]
            let x = track.px[i] + nx * side * off
            let z = track.pz[i] + nz * side * off
            let y = track.py[i] - 0.9
            let h = 3.5 + rand() * 4.0
            let trunk: UInt32 = rgb(0.30, 0.22, 0.14)
            addBox(x, y + 0.8, z, 0.4, 1.6, 0.4, trunk)
            // two cones as the canopy
            let green = rand() > 0.5 ? rgb(0.14, 0.34, 0.16) : rgb(0.18, 0.40, 0.18)
            let r = 1.2 + rand() * 0.8
            let base = y + 1.4
            let top = Vec3(x, base + h, z)
            for k in 0..<5 {
                let a0 = Double(k) / 5 * 2 * Double.pi
                let a1 = Double(k + 1) / 5 * 2 * Double.pi
                addTri(Vec3(x + cos(a0) * r, base, z + sin(a0) * r),
                       Vec3(x + cos(a1) * r, base, z + sin(a1) * r), top, green)
            }
        }
    }

    /// The view all around the track: a ring of grassy hills, distant
    /// mountains, and the sun.  There is no picture here, every piece is
    /// geometry built around the circuit, so the horizon is the same from
    /// every camera angle.
    private func landscape() {
        let segments = 140
        let tau = 2.0 * Double.pi

        func ridge(_ a: Double) -> Double {
            24.0 + 15.0 * sin(3.0 * a + 0.7) + 9.0 * sin(5.0 * a + 2.1)
                + 5.5 * sin(11.0 * a + 4.0) + 3.0 * sin(17.0 * a + 1.3)
        }

        let nearGrass = rgb(0.20, 0.38, 0.18)
        let farGrass = rgb(0.26, 0.42, 0.24)

        for i in 0..<segments {
            let a0 = Double(i) / Double(segments) * tau
            let a1 = Double(i + 1) / Double(segments) * tau
            let rNear: Double = 360.0, rMid: Double = 760.0, rFar: Double = 1700.0
            func pt(_ a: Double, _ r: Double, _ y: Double) -> Vec3 { Vec3(cos(a) * r, y, sin(a) * r) }

            // lower slope, from the flat ground out to the first ridge
            addQuad(pt(a0, rNear, -1.6), pt(a1, rNear, -1.6),
                    pt(a1, rMid, ridge(a1) * 0.55), pt(a0, rMid, ridge(a0) * 0.55), nearGrass)
            // upper slope, up to the crest
            addQuad(pt(a0, rMid, ridge(a0) * 0.55), pt(a1, rMid, ridge(a1) * 0.55),
                    pt(a1, rFar, ridge(a1)), pt(a0, rFar, ridge(a0)), farGrass)
            // outer slope down to the plain, so no flat blue band shows
            addQuad(pt(a0, rFar, ridge(a0)), pt(a1, rFar, ridge(a1)),
                    pt(a1, 2700.0, -2.6), pt(a0, 2700.0, -2.6), shade(farGrass, 0.90))
        }

        // mountains behind the hills
        var seed: UInt64 = 987654321
        func rand() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
        }
        let rockLow = rgb(0.34, 0.40, 0.46)
        let rockHigh = rgb(0.62, 0.68, 0.76)
        let snow = rgb(0.92, 0.94, 0.98)
        for _ in 0..<46 {
            let a = rand() * tau
            let r = 2300.0 + rand() * 900.0
            let h = 140.0 + rand() * 260.0
            let w = 260.0 + rand() * 240.0
            let cx = cos(a) * r, cz = sin(a) * r
            let apex = Vec3(cx + (rand() - 0.5) * 80, h, cz + (rand() - 0.5) * 80)
            let sides = 5
            for k in 0..<sides {
                let b0 = Double(k) / Double(sides) * tau + a
                let b1 = Double(k + 1) / Double(sides) * tau + a
                let p0 = Vec3(cx + cos(b0) * w, -2, cz + sin(b0) * w)
                let p1 = Vec3(cx + cos(b1) * w, -2, cz + sin(b1) * w)
                addTri(p0, p1, apex, k % 2 == 0 ? rockLow : rockHigh)
                // snow cap
                let t = 0.78
                let s0 = Vec3(p0.x + (apex.x - p0.x) * t, p0.y + (apex.y - p0.y) * t, p0.z + (apex.z - p0.z) * t)
                let s1 = Vec3(p1.x + (apex.x - p1.x) * t, p1.y + (apex.y - p1.y) * t, p1.z + (apex.z - p1.z) * t)
                addTri(s0, s1, apex, snow)
            }
        }

        // the sun, as a bright disc with a soft halo, straight along the light
        let sunDir = norm(Vec3(-0.55, 0.78, 0.30))
        let centre = mul(sunDir, 3200.0)
        let rightAxis = norm(cross(sunDir, Vec3(0, 1, 0)))
        let upAxis = norm(cross(rightAxis, sunDir))
        for (radius, colour, sides) in [(120.0, rgb(0.98, 0.90, 0.62), 14), (300.0, rgb(0.80, 0.84, 0.90), 14)] {
            for k in 0..<sides {
                let t0 = Double(k) / Double(sides) * tau
                let t1 = Double(k + 1) / Double(sides) * tau
                let p0 = add(centre, add(mul(rightAxis, cos(t0) * radius), mul(upAxis, sin(t0) * radius)))
                let p1 = add(centre, add(mul(rightAxis, cos(t1) * radius), mul(upAxis, sin(t1) * radius)))
                triangles.append(Tri(a: centre, b: p0, c: p1, colour: colour, centre: centre, emissive: true))
            }
        }
    }

    /// Draws the static world, culling by distance from the camera.
    public func draw(_ r: Renderer, eye: Vec3, maxDistance: Double = 3400) {
        let maxD2 = maxDistance * maxDistance
        for t in triangles {
            let dx = t.centre.x - eye.x, dz = t.centre.z - eye.z
            if dx * dx + dz * dz > maxD2 { continue }
            if t.emissive {
                r.triangle(t.a, t.b, t.c, t.colour, emissive: true)
                continue
            }
            let nrm = cross(sub(t.b, t.a), sub(t.c, t.a))
            var lit = 0.55 + 0.45 * abs(dot(norm(nrm), lightDir))
            if t.colour == TrackScene.tarmac || t.colour == shade(TrackScene.tarmac, 1.06) {
                lit = 0.92
            }
            r.triangle(t.a, t.b, t.c, shade(t.colour, lit))
        }
    }
}

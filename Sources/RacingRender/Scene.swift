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
        let floorY = (track.py.min() ?? 0) - 3.0
        let big = 3000.0
        addQuad(Vec3(-big, floorY, -big), Vec3(big, floorY, -big),
                Vec3(big, floorY, big), Vec3(-big, floorY, big), shade(TrackScene.grass, 0.92))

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
        for spot in [40, 120, 200] {
            let i = spot % n
            let nx = -track.tz[i], nz = track.tx[i]
            let y = track.py[i]
            let yaw = atan2(track.tx[i], track.tz[i])
            addBox(track.px[i] + nx * 15.0, y + 2.0, track.pz[i] + nz * 15.0,
                   4.0, 4.0, 26.0, rgb(0.55, 0.58, 0.62), yaw: yaw)
            addBox(track.px[i] + nx * 15.0, y + 4.2, track.pz[i] + nz * 15.0,
                   3.0, 0.4, 27.0, rgb(0.90, 0.90, 0.94), yaw: yaw)
        }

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

    /// Draws the static world, culling by distance from the camera.
    public func draw(_ r: Renderer, eye: Vec3, maxDistance: Double = 420) {
        let maxD2 = maxDistance * maxDistance
        for t in triangles {
            let dx = t.centre.x - eye.x, dz = t.centre.z - eye.z
            if dx * dx + dz * dz > maxD2 { continue }
            let nrm = cross(sub(t.b, t.a), sub(t.c, t.a))
            var lit = 0.55 + 0.45 * abs(dot(norm(nrm), lightDir))
            if t.colour == TrackScene.tarmac || t.colour == shade(TrackScene.tarmac, 1.06) {
                lit = 0.92
            }
            r.triangle(t.a, t.b, t.c, shade(t.colour, lit))
        }
    }
}

/// A car built from simple boxes, drawn in world space.
public final class CarMesh {
    struct LocalTri {
        var a: Vec3
        var b: Vec3
        var c: Vec3
        var colour: UInt32
    }

    private var tris: [LocalTri] = []
    private let teamColour: UInt32

    static let black = rgb(0.06, 0.06, 0.07)
    static let carbon = rgb(0.13, 0.14, 0.16)

    public init(teamColour: Double, g: Double, b: Double) {
        self.teamColour = rgb(teamColour, g, b)
        build()
    }

    private func quad(_ p0: Vec3, _ p1: Vec3, _ p2: Vec3, _ p3: Vec3, _ c: UInt32) {
        tris.append(LocalTri(a: p0, b: p1, c: p2, colour: c))
        tris.append(LocalTri(a: p0, b: p2, c: p3, colour: c))
    }

    private func box(_ x: Double, _ y: Double, _ z: Double, _ sx: Double, _ sy: Double, _ sz: Double, _ c: UInt32) {
        let hx = sx / 2, hy = sy / 2, hz = sz / 2
        let p = [
            Vec3(x - hx, y - hy, z - hz), Vec3(x + hx, y - hy, z - hz),
            Vec3(x + hx, y - hy, z + hz), Vec3(x - hx, y - hy, z + hz),
            Vec3(x - hx, y + hy, z - hz), Vec3(x + hx, y + hy, z - hz),
            Vec3(x + hx, y + hy, z + hz), Vec3(x - hx, y + hy, z + hz),
        ]
        quad(p[4], p[5], p[6], p[7], shade(c, 1.0))
        quad(p[0], p[1], p[5], p[4], shade(c, 0.8))
        quad(p[1], p[2], p[6], p[5], shade(c, 0.9))
        quad(p[2], p[3], p[7], p[6], shade(c, 0.7))
        quad(p[3], p[0], p[4], p[7], shade(c, 0.75))
        quad(p[0], p[3], p[2], p[1], shade(c, 0.5))
    }

    private func build() {
        // nose points along +z
        box(0, 0.30, 0.0, 0.78, 0.34, 3.0, teamColour)                 // monocoque
        box(0, 0.42, 0.55, 0.52, 0.26, 1.0, teamColour)                // engine cover
        box(0, 0.72, 0.35, 0.36, 0.30, 0.30, CarMesh.carbon)           // airbox
        box(0, 0.44, 1.55, 0.42, 0.24, 1.1, CarMesh.carbon)            // nose
        box(0, 0.26, 2.15, 1.50, 0.08, 0.55, CarMesh.black)            // front wing
        box(0, 0.60, 2.10, 0.05, 0.36, 0.5, CarMesh.carbon)            // front wing pylon
        box(0, 0.55, -1.75, 0.12, 0.30, 0.30, CarMesh.carbon)          // rear wing mount
        box(0, 0.82, -1.80, 1.20, 0.07, 0.42, CarMesh.black)           // rear wing
        box(-0.58, 0.62, -1.78, 0.05, 0.34, 0.50, teamColour)          // endplates
        box(0.58, 0.62, -1.78, 0.05, 0.34, 0.50, teamColour)
        box(0, 0.65, -0.45, 0.09, 0.32, 0.07, CarMesh.black)           // halo
        box(0, 0.72, 0.02, 0.30, 0.20, 0.55, rgb(0.90, 0.80, 0.30))    // helmet

        // wheels
        for (x, z, w, h) in [(-0.82, 1.30, 0.34, 0.62), (0.82, 1.30, 0.34, 0.62),
                             (-0.86, -1.25, 0.42, 0.68), (0.86, -1.25, 0.42, 0.68)] {
            box(x, h / 2, z, w, h, h, CarMesh.black)
            box(x + (x > 0 ? 0.02 : -0.02), h / 2, z, w + 0.04, h * 0.45, h * 0.45, rgb(0.62, 0.64, 0.68))
        }
    }

    public func draw(_ r: Renderer, x: Double, y: Double, z: Double, heading: Double, steer: Double = 0) {
        let cs = cos(heading), sn = sin(heading)
        func world(_ p: Vec3) -> Vec3 {
            Vec3(x + p.x * cs + p.z * sn, y + p.y, z - p.x * sn + p.z * cs)
        }
        _ = steer
        for t in tris {
            r.triangle(world(t.a), world(t.b), world(t.c), t.colour)
        }
    }
}

struct CarMeshCache {
    private var meshes: [Int: CarMesh] = [:]
    mutating func mesh(_ car: RaceCar) -> CarMesh {
        if let m = meshes[car.id] { return m }
        let m = CarMesh(teamColour: car.team.r, g: car.team.g, b: car.team.b)
        meshes[car.id] = m
        return m
    }
}

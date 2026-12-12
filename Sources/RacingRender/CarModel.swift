import Foundation
import RacingCore

/// A Formula 1 car built from primitives: tapered nose, three-element front
/// wing, sidepods, engine cover, airbox, halo, beam wing, rain light and four
/// round wheels with rims.  Faces are shaded from their own normal, so the
/// body reads as round rather than as a pile of boxes.
public final class CarMesh {
    struct LocalTri {
        var a: Vec3
        var b: Vec3
        var c: Vec3
        var colour: UInt32
    }

    private var tris: [LocalTri] = []
    private let team: UInt32
    private let light = norm(Vec3(-0.55, 0.78, 0.30))

    static let black = rgb(0.05, 0.05, 0.06)
    static let carbon = rgb(0.12, 0.13, 0.15)
    static let rim = rgb(0.55, 0.57, 0.62)
    static let gold = rgb(0.85, 0.68, 0.20)
    static let lightRed = rgb(0.85, 0.10, 0.10)

    init(teamColour: Double, g: Double, b: Double) {
        self.team = rgb(teamColour, g, b)
        build()
    }

    // MARK: - helpers

    private func add(_ p0: Vec3, _ p1: Vec3, _ p2: Vec3, _ c: UInt32, forcedShade: Double? = nil) {
        let n = norm(cross(sub(p1, p0), sub(p2, p0)))
        let k = forcedShade ?? (0.58 + 0.42 * abs(dot(n, light)))
        tris.append(LocalTri(a: p0, b: p1, c: p2, colour: shade(c, k)))
    }

    private func quad(_ p0: Vec3, _ p1: Vec3, _ p2: Vec3, _ p3: Vec3, _ c: UInt32, forcedShade: Double? = nil) {
        add(p0, p1, p2, c, forcedShade: forcedShade)
        add(p0, p2, p3, c, forcedShade: forcedShade)
    }

    private func box(_ cx: Double, _ cy: Double, _ cz: Double,
                     _ sx: Double, _ sy: Double, _ sz: Double, _ c: UInt32) {
        let hx = sx / 2, hy = sy / 2, hz = sz / 2
        let p = [
            Vec3(cx - hx, cy - hy, cz - hz), Vec3(cx + hx, cy - hy, cz - hz),
            Vec3(cx + hx, cy - hy, cz + hz), Vec3(cx - hx, cy - hy, cz + hz),
            Vec3(cx - hx, cy + hy, cz - hz), Vec3(cx + hx, cy + hy, cz - hz),
            Vec3(cx + hx, cy + hy, cz + hz), Vec3(cx - hx, cy + hy, cz + hz),
        ]
        quad(p[4], p[5], p[6], p[7], c)
        quad(p[0], p[1], p[5], p[4], c)
        quad(p[1], p[2], p[6], p[5], c)
        quad(p[2], p[3], p[7], p[6], c)
        quad(p[3], p[0], p[4], p[7], c)
        quad(p[0], p[3], p[2], p[1], c)
    }

    /// Flat plate in the XZ plane, used for wings and the floor.
    private func plate(_ cx: Double, _ cy: Double, _ cz: Double,
                       _ sx: Double, _ sz: Double, thickness: Double, _ c: UInt32) {
        box(cx, cy, cz, sx, thickness, sz, c)
    }

    /// A tapered tube along Z: radius r0 at z0, r1 at z1.
    private func tube(_ y: Double, _ z0: Double, _ z1: Double,
                      _ r0: Double, _ r1: Double, _ c: UInt32, sides: Int = 10) {
        for i in 0..<sides {
            let a0 = Double(i) / Double(sides) * 2 * Double.pi
            let a1 = Double(i + 1) / Double(sides) * 2 * Double.pi
            let p0 = Vec3(cos(a0) * r0, y + sin(a0) * r0 * 0.75, z0)
            let p1 = Vec3(cos(a1) * r0, y + sin(a1) * r0 * 0.75, z0)
            let p2 = Vec3(cos(a1) * r1, y + sin(a1) * r1 * 0.75, z1)
            let p3 = Vec3(cos(a0) * r1, y + sin(a0) * r1 * 0.75, z1)
            quad(p0, p1, p2, p3, c)
        }
    }

    /// Wheel: axis along X, so it rolls about the X axis.
    private func wheel(_ cx: Double, _ cy: Double, _ cz: Double,
                       _ radius: Double, _ width: Double, _ c: UInt32, sides: Int = 12) {
        let hw = width / 2
        for i in 0..<sides {
            let a0 = Double(i) / Double(sides) * 2 * Double.pi
            let a1 = Double(i + 1) / Double(sides) * 2 * Double.pi
            let y0 = cy + cos(a0) * radius, z0 = cz + sin(a0) * radius
            let y1 = cy + cos(a1) * radius, z1 = cz + sin(a1) * radius
            quad(Vec3(cx - hw, y0, z0), Vec3(cx - hw, y1, z1),
                 Vec3(cx + hw, y1, z1), Vec3(cx + hw, y0, z0), c)
            // side walls
            add(Vec3(cx - hw, cy, cz), Vec3(cx - hw, y0, z0), Vec3(cx - hw, y1, z1), shade(c, 0.55))
            add(Vec3(cx + hw, cy, cz), Vec3(cx + hw, y1, z1), Vec3(cx + hw, y0, z0), shade(c, 0.55))
        }
        // rim discs, slightly inset and lighter
        for side in [-1.0, 1.0] {
            let x = cx + side * (hw + 0.012)
            let rr = radius * 0.62
            for i in 0..<sides {
                let a0 = Double(i) / Double(sides) * 2 * Double.pi
                let a1 = Double(i + 1) / Double(sides) * 2 * Double.pi
                add(Vec3(x, cy, cz),
                    Vec3(x, cy + cos(a0) * rr, cz + sin(a0) * rr),
                    Vec3(x, cy + cos(a1) * rr, cz + sin(a1) * rr), CarMesh.rim, forcedShade: 0.8)
            }
        }
    }

    // MARK: - the car

    private func build() {
        // nose points along +z
        let floorY = 0.10

        // floor and diffuser
        plate(0, floorY, 0.10, 1.05, 2.60, thickness: 0.05, CarMesh.carbon)
        box(0, 0.22, -1.62, 0.95, 0.24, 0.30, CarMesh.carbon)

        // nose cone and front wing
        tube(0.42, 1.10, 2.55, 0.26, 0.11, team)
        box(0, 0.16, 2.62, 1.95, 0.055, 0.48, CarMesh.black)     // main plane
        box(0, 0.27, 2.50, 1.80, 0.045, 0.34, CarMesh.carbon)    // second element
        box(0, 0.38, 2.33, 1.30, 0.04, 0.22, team)               // flap
        for side in [-1.0, 1.0] {
            box(side * 0.94, 0.26, 2.58, 0.04, 0.30, 0.50, team) // endplates
        }

        // monocoque, sidepods and engine cover
        box(0, 0.40, 0.65, 0.60, 0.42, 1.70, team)
        for side in [-1.0, 1.0] {
            box(side * 0.50, 0.34, -0.35, 0.34, 0.36, 1.55, team)
            box(side * 0.50, 0.28, 0.42, 0.30, 0.24, 0.55, CarMesh.carbon)   // bargeboard
        }
        tube(0.44, -1.55, -0.10, 0.30, 0.24, team, sides: 8)     // engine cover tail
        box(0, 0.86, -0.20, 0.34, 0.34, 0.52, CarMesh.carbon)    // airbox
        box(0, 0.80, -0.55, 0.24, 0.16, 0.36, team)              // shark fin

        // cockpit opening and driver
        box(0, 0.62, 0.62, 0.44, 0.10, 0.70, CarMesh.black)
        box(0, 0.70, 0.58, 0.28, 0.18, 0.30, CarMesh.gold)       // helmet
        box(0, 0.755, 0.50, 0.24, 0.06, 0.12, CarMesh.black)     // visor

        // halo: hoop over the cockpit plus a centre post
        box(0, 0.80, 0.98, 0.62, 0.06, 0.07, CarMesh.carbon)
        for side in [-1.0, 1.0] {
            box(side * 0.30, 0.74, 0.82, 0.07, 0.20, 0.40, CarMesh.carbon)
        }
        box(0, 0.72, 1.10, 0.06, 0.20, 0.06, CarMesh.carbon)

        // rear wing: two elements, endplates and a beam wing
        box(0, 0.92, -1.88, 1.12, 0.05, 0.36, CarMesh.black)
        box(0, 1.04, -1.96, 1.12, 0.04, 0.24, team)
        for side in [-1.0, 1.0] {
            box(side * 0.58, 0.92, -1.90, 0.04, 0.46, 0.60, team)
        }
        box(0, 0.62, -1.72, 0.90, 0.04, 0.26, CarMesh.carbon)
        box(0, 1.08, -1.98, 1.00, 0.03, 0.08, team)              // DRS flap

        // rain light
        box(0, 0.44, -1.72, 0.10, 0.10, 0.06, CarMesh.lightRed)

        // wheels
        wheel(-0.84, 0.33, 1.52, 0.33, 0.32, CarMesh.black)
        wheel(0.84, 0.33, 1.52, 0.33, 0.32, CarMesh.black)
        wheel(-0.88, 0.36, -1.42, 0.36, 0.40, CarMesh.black)
        wheel(0.88, 0.36, -1.42, 0.36, 0.40, CarMesh.black)

        // brake ducts
        for (x, z) in [(-0.84, 1.42), (0.84, 1.42), (-0.88, -1.32), (0.88, -1.32)] {
            box(x, 0.42, z, 0.18, 0.18, 0.10, CarMesh.carbon)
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

    /// Soft dark patch under the car, so it does not look like it floats.
    public func drawShadow(_ r: Renderer, x: Double, y: Double, z: Double, heading: Double) {
        let cs = cos(heading), sn = sin(heading)
        func world(_ dx: Double, _ dz: Double) -> Vec3 {
            Vec3(x + dx * cs + dz * sn, y + 0.012, z - dx * sn + dz * cs)
        }
        let c = rgb(0.10, 0.16, 0.10)
        r.triangle(world(-0.8, -1.9), world(0.8, -1.9), world(0.8, 1.9), c, emissive: true)
        r.triangle(world(-0.8, -1.9), world(0.8, 1.9), world(-0.8, 1.9), c, emissive: true)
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

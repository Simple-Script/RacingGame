import Foundation

public struct Vec3 {
    public var x: Double
    public var y: Double
    public var z: Double
    public init(_ x: Double = 0, _ y: Double = 0, _ z: Double = 0) {
        self.x = x; self.y = y; self.z = z
    }
    public var length: Double { (x * x + y * y + z * z).squareRoot() }
}

@inline(__always) public func sub(_ a: Vec3, _ b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
@inline(__always) public func add(_ a: Vec3, _ b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
@inline(__always) public func mul(_ a: Vec3, _ s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
@inline(__always) public func dot(_ a: Vec3, _ b: Vec3) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
@inline(__always) public func cross(_ a: Vec3, _ b: Vec3) -> Vec3 {
    Vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
@inline(__always) public func norm(_ a: Vec3) -> Vec3 {
    let l = a.length
    return l < 1e-9 ? Vec3() : Vec3(a.x / l, a.y / l, a.z / l)
}

@inline(__always) public func rgb(_ r: Double, _ g: Double, _ b: Double) -> UInt32 {
    let rr = UInt32(max(0, min(255, r * 255)))
    let gg = UInt32(max(0, min(255, g * 255)))
    let bb = UInt32(max(0, min(255, b * 255)))
    return 0xFF00_0000 | (rr << 16) | (gg << 8) | bb
}

@inline(__always) public func mixColour(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
    let tt = max(0, min(1, t))
    let ar = Double((a >> 16) & 0xFF), ag = Double((a >> 8) & 0xFF), ab = Double(a & 0xFF)
    let br = Double((b >> 16) & 0xFF), bg = Double((b >> 8) & 0xFF), bb = Double(b & 0xFF)
    return rgb((ar + (br - ar) * tt) / 255, (ag + (bg - ag) * tt) / 255, (ab + (bb - ab) * tt) / 255)
}

@inline(__always) func shade(_ c: UInt32, _ k: Double) -> UInt32 {
    let r = Double((c >> 16) & 0xFF) * k
    let g = Double((c >> 8) & 0xFF) * k
    let b = Double(c & 0xFF) * k
    return rgb(min(r, 255) / 255, min(g, 255) / 255, min(b, 255) / 255)
}

public struct Camera {
    public var eye: Vec3
    public var yaw: Double
    public var pitch: Double
    public var fov: Double
    public init(eye: Vec3 = Vec3(), yaw: Double = 0, pitch: Double = 0, fov: Double = 1.0) {
        self.eye = eye; self.yaw = yaw; self.pitch = pitch; self.fov = fov
    }
}

/// Software rasteriser: colour + depth buffer, triangle fill, 2D overlay.
public final class Renderer {
    public let width: Int
    public let height: Int
    public private(set) var colour: [UInt32]
    private var depth: [Float]
    private let horizon: UInt32 = rgb(0.62, 0.72, 0.86)
    public var fogColour: UInt32 = rgb(0.62, 0.72, 0.86)

    private var camEye = Vec3()
    private var camRight = Vec3(1, 0, 0)
    private var camUp = Vec3(0, 1, 0)
    private var camFwd = Vec3(0, 0, 1)
    private var focal: Double = 400
    private var cxs: Double = 0
    private var cys: Double = 0
    private var near: Double = 0.35

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
        colour = [UInt32](repeating: 0, count: width * height)
        depth = [Float](repeating: 0, count: width * height)
    }

    public var pixels: [UInt32] { colour }

    // MARK: - camera

    public func setCamera(_ cam: Camera) {
        camEye = cam.eye
        let cp = cos(cam.pitch), sp = sin(cam.pitch)
        camFwd = norm(Vec3(sin(cam.yaw) * cp, sp, cos(cam.yaw) * cp))
        camRight = norm(Vec3(cos(cam.yaw), 0, -sin(cam.yaw)))
        camUp = norm(cross(camFwd, camRight))
        focal = (Double(height) / 2) / tan(cam.fov / 2)
        cxs = Double(width) / 2
        cys = Double(height) / 2
    }

    // MARK: - frame

    public func clear() {
        let topA = rgb(0.18, 0.38, 0.72)
        let topB = rgb(0.42, 0.62, 0.88)
        for y in 0..<height {
            let t = Double(y) / Double(height)
            let c = mixColour(topA, topB, min(1, t * 1.5))
            let base = mixColour(c, horizon, max(0, (t - 0.35) / 0.65))
            for x in 0..<width { colour[y * width + x] = base }
        }
        for i in 0..<depth.count { depth[i] = 0 }
    }

    public func clearColour(_ c: UInt32) {
        for i in 0..<colour.count { colour[i] = c }
        for i in 0..<depth.count { depth[i] = 0 }
    }

    // MARK: - 3D

    public func triangle(_ a: Vec3, _ b: Vec3, _ c: Vec3, _ colourValue: UInt32, emissive: Bool = false) {
        // clip the triangle against the near plane, so big surfaces that pass
        // beside or through the camera still draw their visible part
        var poly = [view(a), view(b), view(c)]
        var clipped: [Vec3] = []
        let count = poly.count
        for i in 0..<count {
            let p = poly[i]
            let q = poly[(i + 1) % count]
            let pIn = p.z >= near
            let qIn = q.z >= near
            if pIn { clipped.append(p) }
            if pIn != qIn {
                let t = (near - p.z) / (q.z - p.z)
                clipped.append(Vec3(p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t, near))
            }
        }
        if clipped.count < 3 { return }
        poly = clipped

        var fill = colourValue
        if !emissive {
            let nearest = poly.map { $0.z }.min() ?? 0
            let f = min(1.0, max(0.0, (nearest - 900.0) / 6000.0))
            fill = mixColour(fill, fogColour, f)
        }

        for k in 1..<(poly.count - 1) {
            rasterize(poly[0], poly[k], poly[k + 1], fill)
        }
    }

    private func rasterize(_ va: Vec3, _ vb: Vec3, _ vc: Vec3, _ fill: UInt32) {
        let sx0 = cxs + va.x * focal / va.z
        let sy0 = cys - va.y * focal / va.z
        let sx1 = cxs + vb.x * focal / vb.z
        let sy1 = cys - vb.y * focal / vb.z
        let sx2 = cxs + vc.x * focal / vc.z
        let sy2 = cys - vc.y * focal / vc.z

        let minX = max(0, Int(min(sx0, min(sx1, sx2)).rounded(.down)))
        let maxX = min(width - 1, Int(max(sx0, max(sx1, sx2)).rounded(.up)))
        let minY = max(0, Int(min(sy0, min(sy1, sy2)).rounded(.down)))
        let maxY = min(height - 1, Int(max(sy0, max(sy1, sy2)).rounded(.up)))
        if minX > maxX || minY > maxY { return }

        let area = (sx1 - sx0) * (sy2 - sy0) - (sx2 - sx0) * (sy1 - sy0)
        if abs(area) < 1e-9 { return }

        let iz0 = 1.0 / va.z, iz1 = 1.0 / vb.z, iz2 = 1.0 / vc.z
        let invArea = 1.0 / area

        colour.withUnsafeMutableBufferPointer { buf in
            depth.withUnsafeMutableBufferPointer { zbuf in
                for y in minY...maxY {
                    let py = Double(y) + 0.5
                    for x in minX...maxX {
                        let px = Double(x) + 0.5
                        let e0 = (sx1 - px) * (sy2 - py) - (sx2 - px) * (sy1 - py)
                        let e1 = (sx2 - px) * (sy0 - py) - (sx0 - px) * (sy2 - py)
                        let e2 = (sx0 - px) * (sy1 - py) - (sx1 - px) * (sy0 - py)
                        let inside = (e0 * invArea >= 0) && (e1 * invArea >= 0) && (e2 * invArea >= 0)
                        if !inside { continue }
                        let iz = (e0 * iz0 + e1 * iz1 + e2 * iz2) * invArea
                        let idx = y * width + x
                        if Float(iz) > zbuf[idx] {
                            zbuf[idx] = Float(iz)
                            buf[idx] = fill
                        }
                    }
                }
            }
        }
    }

    @inline(__always) private func view(_ p: Vec3) -> Vec3 {
        let rel = sub(p, camEye)
        return Vec3(dot(rel, camRight), dot(rel, camUp), dot(rel, camFwd))
    }

    // MARK: - 2D overlay

    public func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        let x0 = max(0, x), y0 = max(0, y)
        let x1 = min(width, x + w), y1 = min(height, y + h)
        if x1 <= x0 || y1 <= y0 { return }
        for yy in y0..<y1 {
            let base = yy * width
            for xx in x0..<x1 { colour[base + xx] = c }
        }
    }

    public func fillRectAlpha(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32, _ alpha: Double) {
        let x0 = max(0, x), y0 = max(0, y)
        let x1 = min(width, x + w), y1 = min(height, y + h)
        if x1 <= x0 || y1 <= y0 { return }
        for yy in y0..<y1 {
            let base = yy * width
            for xx in x0..<x1 {
                colour[base + xx] = mixColour(colour[base + xx], c, alpha)
            }
        }
    }

    public func line2D(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ c: UInt32, width w: Int = 1) {
        let steps = Int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let x = Int(x0 + (x1 - x0) * t)
            let y = Int(y0 + (y1 - y0) * t)
            fillRect(x - w / 2, y - w / 2, w, w, c)
        }
    }

    public func text(_ s: String, _ x: Int, _ y: Int, scale: Int = 2, _ c: UInt32) {
        var cx = x
        for ch in s.uppercased() {
            if ch == " " { cx += 4 * scale; continue }
            guard let rows = Font.glyph(ch) else { cx += 4 * scale; continue }
            for (ry, row) in rows.enumerated() {
                for rx in 0..<5 where (row >> (4 - rx)) & 1 == 1 {
                    fillRect(cx + rx * scale, y + ry * scale, scale, scale, c)
                }
            }
            cx += 6 * scale
        }
    }

    public func textWidth(_ s: String, scale: Int = 2) -> Int {
        s.count * 6 * scale
    }
}

public enum Font {
    static let table: [Character: [UInt8]] = [
        "0": [0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00010, 0b00100, 0b01000, 0b11111],
        "3": [0b11110, 0b00001, 0b00001, 0b01110, 0b00001, 0b00001, 0b11110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        "6": [0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
        "A": [0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "B": [0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110],
        "C": [0b01110, 0b10001, 0b10000, 0b10000, 0b10000, 0b10001, 0b01110],
        "D": [0b11100, 0b10010, 0b10001, 0b10001, 0b10001, 0b10010, 0b11100],
        "E": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111],
        "F": [0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000],
        "G": [0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01111],
        "H": [0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001],
        "I": [0b01110, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "J": [0b00111, 0b00010, 0b00010, 0b00010, 0b00010, 0b10010, 0b01100],
        "K": [0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001],
        "L": [0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111],
        "M": [0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001],
        "N": [0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001],
        "O": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "P": [0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000],
        "Q": [0b01110, 0b10001, 0b10001, 0b10001, 0b10101, 0b10010, 0b01101],
        "R": [0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001],
        "S": [0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110],
        "T": [0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100],
        "U": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "V": [0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b00100],
        "W": [0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001],
        "X": [0b10001, 0b10001, 0b01010, 0b00100, 0b01010, 0b10001, 0b10001],
        "Y": [0b10001, 0b10001, 0b01010, 0b00100, 0b00100, 0b00100, 0b00100],
        "Z": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0b11111],
        ":": [0b00000, 0b00100, 0b00100, 0b00000, 0b00100, 0b00100, 0b00000],
        ".": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b01100, 0b01100],
        "/": [0b00001, 0b00010, 0b00010, 0b00100, 0b01000, 0b01000, 0b10000],
        "-": [0b00000, 0b00000, 0b00000, 0b11111, 0b00000, 0b00000, 0b00000],
        "+": [0b00000, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0b00000],
        "%": [0b11001, 0b11010, 0b00010, 0b00100, 0b01000, 0b01011, 0b10011],
        "!": [0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00000, 0b00100],
        "(": [0b00010, 0b00100, 0b01000, 0b01000, 0b01000, 0b00100, 0b00010],
        ")": [0b01000, 0b00100, 0b00010, 0b00010, 0b00010, 0b00100, 0b01000],
    ]

    static func glyph(_ c: Character) -> [UInt8]? { table[c] }
}

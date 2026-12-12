import Foundation
import RacingCore

public struct HudRow {
    public var name: String
    public var colour: UInt32
    public var gap: String
    public var isPlayer: Bool
    public init(name: String, colour: UInt32, gap: String, isPlayer: Bool) {
        self.name = name; self.colour = colour; self.gap = gap; self.isPlayer = isPlayer
    }
}

public struct HudState {
    public var speedKph: Double = 0
    public var gear: Int = 1
    public var lap: Int = 1
    public var totalLaps: Int = 3
    public var position: Int = 1
    public var lapTime: Double = 0
    public var bestLap: Double = 0
    public var lastLap: Double = 0
    public var rows: [HudRow] = []
    public var message: String?
    public var message2: String?
    public var showTouch: Bool = false
    public var steer: Double = 0
    public var throttle: Double = 0
    public var brake: Double = 0
    public var cameraName: String = "CHASE"
    public var hint: String = ""
    public var playerX: Double = 0
    public var playerZ: Double = 0
    public var carPositions: [(Double, Double, UInt32)] = []
    public init() {}
}

public enum Hud {
    public static let panel = rgb(0.06, 0.07, 0.09)
    public static let accent = rgb(0.95, 0.72, 0.18)
    public static let white = rgb(0.96, 0.96, 0.98)
    public static let grey = rgb(0.62, 0.64, 0.70)

    public static func timeText(_ t: Double) -> String {
        if !t.isFinite || t <= 0 || t > 36000 { return "--:--.--" }
        let m = Int(t) / 60
        let s = t - Double(m * 60)
        return String(format: "%d:%05.2f", m, s)
    }

    public static func draw(_ r: Renderer, _ s: HudState, track: TrackModel) {
        let w = r.width, h = r.height
        let sc = max(2, h / 360)          // glyph scale

        // position and lap, top left
        let panelW = 74 * sc
        r.fillRectAlpha(20, 20, panelW, 50 * sc / 2 + 16, panel, 0.70)
        r.text("P\(s.position)", 30, 28, scale: sc + 1, accent)
        r.text("/\(max(s.rows.count, 1))", 30 + 34 * sc / 2, 32, scale: sc, grey)
        r.text("LAP \(min(s.lap, s.totalLaps))/\(s.totalLaps)", 30, 28 + 20 * sc / 2, scale: sc, white)

        // lap times, top right
        let timeTextValue = "TIME " + timeText(s.lapTime)
        let bestText = "BEST " + timeText(s.bestLap)
        let tw = r.textWidth(timeTextValue, scale: sc)
        let bw = r.textWidth(bestText, scale: sc)
        r.fillRectAlpha(w - max(tw, bw) - 40, 20, max(tw, bw) + 22, 50 * sc / 2 + 16, panel, 0.62)
        r.text(timeTextValue, w - tw - 30, 28, scale: sc, white)
        r.text(bestText, w - bw - 30, 28 + 20 * sc / 2, scale: sc, grey)

        // speed and gear, bottom right
        let big = sc + 3
        let speedText = String(format: "%.0f", s.speedKph)
        let sw = r.textWidth(speedText, scale: big)
        let speedW = 30 * sc + 60
        let px = w - speedW - 20, py = h - 16 * sc - 74
        r.fillRectAlpha(px, py, speedW, 16 * sc + 62, panel, 0.72)
        r.text(speedText, px + speedW - sw - 12, py + 8, scale: big, white)
        r.text("KM/H", px + 12, py + 10, scale: sc, grey)
        r.text("GEAR \(s.gear)", px + 12, py + 16 * sc + 22, scale: sc, accent)

        r.text(s.cameraName, w - r.textWidth(s.cameraName, scale: sc) - 24,
               20 + 50 * sc / 2 + 24, scale: sc, grey)

        // standings
        if !s.rows.isEmpty {
            let bx = 20
            let bwid = 118 * sc
            let rh = 11 * sc
            let by = 20 + 50 * sc / 2 + 26
            r.fillRectAlpha(bx, by - 4, bwid, rh * min(s.rows.count, 9) + 8, panel, 0.60)
            for (i, row) in s.rows.prefix(9).enumerated() {
                let c = row.isPlayer ? accent : white
                r.fillRect(bx + 5, by + i * rh + 2, 3, rh - 4, row.colour)
                r.text("\(i + 1)", bx + 12, by + i * rh, scale: sc, c)
                r.text(row.name, bx + 12 + 11 * sc, by + i * rh, scale: sc, c)
                let gwd = r.textWidth(row.gap, scale: sc)
                r.text(row.gap, bx + bwid - gwd - 6, by + i * rh, scale: sc, c)
            }
        }

        minimap(r, track, s, size: 60 * sc)

        if let m = s.message {
            let ms = sc + 2
            let tw2 = r.textWidth(m, scale: ms)
            let second = s.message2 ?? ""
            let tw3 = r.textWidth(second, scale: sc)
            let boxW = max(tw2, tw3) + 48
            let bx = (w - boxW) / 2
            let by = h / 2 - (second.isEmpty ? 20 : 44)
            r.fillRectAlpha(bx, by, boxW, (second.isEmpty ? 46 : 92), panel, 0.80)
            r.text(m, (w - tw2) / 2, by + 14, scale: ms, accent)
            if !second.isEmpty {
                r.text(second, (w - tw3) / 2, by + 14 + 30 * sc / 2 + 10, scale: sc, white)
            }
        }

        if !s.hint.isEmpty {
            let tw4 = r.textWidth(s.hint, scale: sc)
            r.fillRectAlpha((w - tw4) / 2 - 12, h - 26 * sc / 2 - 14, tw4 + 24, 12 * sc + 12, panel, 0.55)
            r.text(s.hint, (w - tw4) / 2, h - 26 * sc / 2 - 4, scale: sc, grey)
        }

        if s.showTouch { touchControls(r, s, scale: sc) }
    }

    static func minimap(_ r: Renderer, _ track: TrackModel, _ s: HudState, size: Int) {
        let x0 = r.width - size - 12
        let y0 = 118
        r.fillRectAlpha(x0, y0, size, size, panel, 0.55)
        var minX = Double.greatestFiniteMagnitude, maxX = -Double.greatestFiniteMagnitude
        var minZ = Double.greatestFiniteMagnitude, maxZ = -Double.greatestFiniteMagnitude
        for i in 0..<track.n {
            minX = min(minX, track.px[i]); maxX = max(maxX, track.px[i])
            minZ = min(minZ, track.pz[i]); maxZ = max(maxZ, track.pz[i])
        }
        let pad = 8.0
        let sc = min((Double(size) - 2 * pad) / (maxX - minX), (Double(size) - 2 * pad) / (maxZ - minZ))
        let cx = (minX + maxX) / 2, cz = (minZ + maxZ) / 2
        func px(_ x: Double) -> Double { Double(x0) + Double(size) / 2 + (x - cx) * sc }
        func py(_ z: Double) -> Double { Double(y0) + Double(size) / 2 - (z - cz) * sc }

        for i in stride(from: 0, to: track.n, by: 3) {
            let j = (i + 3) % track.n
            r.line2D(px(track.px[i]), py(track.pz[i]), px(track.px[j]), py(track.pz[j]), grey, width: 2)
        }
        // start line marker
        let si = 6
        r.fillRect(Int(px(track.px[si])) - 2, Int(py(track.pz[si])) - 2, 4, 4, white)
        for (x, z, c) in s.carPositions {
            r.fillRect(Int(px(x)) - 2, Int(py(z)) - 2, 4, 4, c)
        }
        r.fillRect(Int(px(s.playerX)) - 3, Int(py(s.playerZ)) - 3, 6, 6, accent)
    }

    static func touchControls(_ r: Renderer, _ s: HudState, scale: Int) {
        let w = r.width, h = r.height
        let baseY = h - 120

        // steering pad on the left
        let padX = 40, padW = min(360, w / 3), padH = 60
        r.fillRectAlpha(padX, baseY, padW, padH, panel, 0.45)
        let knob = padX + padW / 2 + Int(Double(padW / 2 - 30) * s.steer)
        r.fillRect(knob - 26, baseY + 6, 52, padH - 12, accent)
        r.text("<", padX + 12, baseY + 16, scale: scale, white)
        r.text(">", padX + padW - 24, baseY + 16, scale: scale, white)

        // pedals on the right
        let bw = 84, bh = 52
        let brakeX = w - 2 * bw - 40
        r.fillRectAlpha(brakeX, baseY, bw, bh, rgb(0.70, 0.14, 0.14), s.brake > 0 ? 0.95 : 0.5)
        r.text("BRAKE", brakeX + 8, baseY + 20, scale: scale, white)
        r.fillRectAlpha(brakeX + bw + 10, baseY, bw, bh, rgb(0.16, 0.65, 0.30), s.throttle > 0 ? 0.95 : 0.5)
        r.text("GAS", brakeX + bw + 22, baseY + 20, scale: scale, white)
    }
}

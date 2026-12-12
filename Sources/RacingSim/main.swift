import Foundation
import RacingCore
import RacingRender

// Headless check of the circuit and the drivers: prints the numbers that
// describe the track, then runs the race without a player and reports lap
// times, overtakes and contact.  Also writes a map PNG.
//
//   swift run RacingSim [seconds]

func trackMapPNG(_ track: TrackModel, cars: [RaceCar], path: String) {
    let w = 1400, h = 1000
    var img = [UInt8](repeating: 0, count: w * h * 3)
    for i in 0..<(w * h) {
        img[i * 3] = 14
        img[i * 3 + 1] = 16
        img[i * 3 + 2] = 20
    }
    var minX = Double.greatestFiniteMagnitude, maxX = -Double.greatestFiniteMagnitude
    var minZ = Double.greatestFiniteMagnitude, maxZ = -Double.greatestFiniteMagnitude
    for i in 0..<track.n {
        minX = min(minX, track.px[i]); maxX = max(maxX, track.px[i])
        minZ = min(minZ, track.pz[i]); maxZ = max(maxZ, track.pz[i])
    }
    let margin = 60.0
    let scale = min((Double(w) - 2 * margin) / (maxX - minX), (Double(h) - 2 * margin) / (maxZ - minZ))
    let cx = (minX + maxX) / 2, cz = (minZ + maxZ) / 2

    func put(_ x: Double, _ z: Double, _ r: UInt8, _ g: UInt8, _ b: UInt8, size: Int) {
        let px = Int(Double(w) / 2 + (x - cx) * scale)
        let py = Int(Double(h) / 2 - (z - cz) * scale)
        for dy in -size...size {
            for dx in -size...size where dx * dx + dy * dy <= size * size {
                let xx = px + dx, yy = py + dy
                if xx >= 0 && xx < w && yy >= 0 && yy < h {
                    let o = (yy * w + xx) * 3
                    img[o] = r; img[o + 1] = g; img[o + 2] = b
                }
            }
        }
    }

    // track surface, kerbs and racing line
    for i in stride(from: 0, to: track.n, by: 1) {
        let nx = -track.tz[i], nz = track.tx[i]
        for s in stride(from: -9.0, through: 9.0, by: 1.0) {
            let kerb = abs(s) > 7.0
            let colour = kerb ? ((i / 3) % 2 == 0 ? (200, 40, 40) : (235, 235, 235)) : (62, 64, 70)
            put(track.px[i] + nx * s, track.pz[i] + nz * s,
                UInt8(colour.0), UInt8(colour.1), UInt8(colour.2), size: 1)
        }
        put(track.px[i] + nx * track.racing[i], track.pz[i] + nz * track.racing[i], 255, 200, 60, size: 0)
    }
    for c in cars {
        put(c.x, c.z, 255, 80, 80, size: 5)
    }
    PNG.write(path: path, width: w, height: h, rgb: img)
}

let seconds = CommandLine.arguments.count > 1 ? (Double(CommandLine.arguments[1]) ?? 240.0) : 240.0
let track = TrackModel()
print("length \(Int(track.length)) m   samples \(track.n)   step \(String(format: "%.2f", track.step)) m")
let radii = track.curv.map { abs($0) > 1e-4 ? 1.0 / abs($0) : 9999 }
print("min racing-line radius \(String(format: "%.1f", radii.min()!)) m")
let gmax = track.slope.map { abs($0) }.max()!
let flat = Double(track.slope.filter { abs($0) < 0.01 }.count) / Double(track.n)
print("max gradient \(String(format: "%.1f", 100 * gmax))%   flat (<1%) \(String(format: "%.0f", 100 * flat))% of lap" +
      "   elevation range \(String(format: "%.1f", track.py.max()! - track.py.min()!)) m")
let straightList = track.straights().sorted(by: >)
print("corners \(track.cornerCount())   straights (m): \(straightList.map { Int($0) })")
let vmean = track.vlim.reduce(0, +) / Double(track.n)
print("vlim mean \(String(format: "%.1f", vmean))  min \(String(format: "%.1f", track.vlim.min()!))" +
      "  max \(String(format: "%.1f", track.vlim.max()!)) m/s")

let race = Race(track: track, aiDrivesAll: true)
race.countdown = 0
let dt = 1.0 / 60.0
var steps = 0
while Double(steps) * dt < seconds {
    race.update(dt: dt, player: DriverInput())
    steps += 1
}

let order = race.standings
print("\n   car  team   lap   best     last   pace")
for c in order {
    let best = c.bestLap.isFinite ? String(format: "%6.2f", c.bestLap) : "   ---"
    print(String(format: "   %3d  %-4@ %4d  %@  %6.2f  %.3f", c.id + 1, c.team.short as NSString, c.lap, best as NSString, c.lastLap, c.pace))
}
let spread = order.map { $0.s }.max()! - order.map { $0.s }.min()!
print(String(format: "\n   spread %.0f m   min gap %.1f m   contact %.2fs",
             spread, race.minGap, race.contactTime))

trackMapPNG(track, cars: race.cars, path: "tools/out/racing_map.png")
print("   wrote tools/out/racing_map.png")

// Still frames of the 3D view, so the renderer can be checked without a window.
func saveFrame(_ r: Renderer, _ path: String) {
    var rgbBytes = [UInt8](repeating: 0, count: r.width * r.height * 3)
    for i in 0..<(r.width * r.height) {
        let c = r.colour[i]
        rgbBytes[i * 3] = UInt8((c >> 16) & 0xFF)
        rgbBytes[i * 3 + 1] = UInt8((c >> 8) & 0xFF)
        rgbBytes[i * 3 + 2] = UInt8(c & 0xFF)
    }
    PNG.write(path: path, width: r.width, height: r.height, rgb: rgbBytes)
}

if CommandLine.arguments.contains("--shots") {
    let session = GameSession()
    session.startRace()
    for _ in 0..<240 {
        session.update(dt: 1.0 / 120.0, input: DriverInput(), paused: false)
    }
    let r = Renderer(width: 1280, height: 720)
    for (mode, name) in [(0, "chase"), (2, "tv"), (1, "onboard"), (3, "trackside")] {
        session.cameraMode = mode
        session.render(r)
        Hud.draw(r, session.hudState(), track: session.track)
        saveFrame(r, "tools/out/shot_\(name).png")
    }
    session.phase = .menu
    r.clear()
    Hud.draw(r, session.hudState(), track: session.track)
    saveFrame(r, "tools/out/shot_menu.png")
    print("   wrote tools/out/shot_*.png")
}

// Player physics check: can the car drive a lap with ordinary inputs?
let playerRace = Race(track: track)
playerRace.countdown = 0
let pStep = 1.0 / 120.0
var awayMax = 0.0
var ticks = 0
while Double(ticks) * pStep < 150.0 {
    let car = playerRace.cars[0]
    playerRace.update(dt: pStep, player: Autopilot.input(for: car, track: track))
    awayMax = max(awayMax, abs(car.d))
    ticks += 1
}
let pc = playerRace.cars[0]
print(String(format: "\n   player: lap %d  best %.2f s  last %.2f s  max off-centre %.1f m (track half width %.1f)",
             pc.lap, (pc.bestLap.isFinite ? pc.bestLap : 0), pc.lastLap, awayMax, TrackModel.halfWidth))

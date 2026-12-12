import Foundation
import RacingCore

public enum Phase {
    case menu
    case racing
    case paused
    case finished
}

/// Holds the race, the cameras and the drawing.  The window layer only feeds
/// it input and blits the result, so the same code can render a still frame.
public final class GameSession {
    public let track: TrackModel
    public let scene: TrackScene
    public var race: Race
    private var meshes = CarMeshCache()

    public var phase: Phase = .menu
    public var cameraMode: Int = 0
    public var lookYaw: Double = 0
    public var lookPitch: Double = 0
    public var shake: Double = 0
    public var totalLaps = 3
    public var mouseSteer = false
    public var showTouch = false
    public var lastLapShown: Double = 0
    public var flash: Double = 0

    let cameraNames = ["CHASE", "ONBOARD", "TV", "TRACKSIDE"]

    public init() {
        track = TrackModel()
        scene = TrackScene(track: track)
        race = Race(track: track)
        race.totalLaps = totalLaps
    }

    public func startRace() {
        race = Race(track: track)
        race.totalLaps = totalLaps
        race.countdown = 3.6
        phase = .racing
        cameraMode = 0
        lookYaw = 0
        lookPitch = 0
    }

    public func togglePause() {
        if phase == .racing { phase = .paused }
        else if phase == .paused { phase = .racing }
    }

    public func update(dt: Double, input: DriverInput, paused: Bool) {
        guard phase == .racing || phase == .paused else { return }
        if !paused {
            race.update(dt: dt, player: input)
            if race.cars[0].finished && phase == .racing {
                phase = .finished
            }
        }
        if shake > 0 { shake = max(0, shake - dt * 2.0) }
        if flash > 0 { flash = max(0, flash - dt * 1.5) }
    }

    // MARK: - cameras

    public func camera(for player: RaceCar) -> Camera {
        let heading = player.heading
        switch phase {
        case .menu:
            let t = race.time * 0.18
            let eye = Vec3(cos(t) * 60, 22, sin(t) * 60)
            return Camera(eye: eye, yaw: t + Double.pi / 2, pitch: -0.30, fov: 1.05)
        default:
            break
        }
        switch cameraMode {
        case 1:      // onboard: just above and in front of the cockpit
            let eye = Vec3(player.x + sin(heading) * 0.15, player.y + 1.28, player.z + cos(heading) * 0.15)
            return Camera(eye: eye, yaw: heading + lookYaw * 0.4, pitch: -0.045 + lookPitch * 0.5, fov: 1.22)
        case 2:      // TV, looking back at the car from the inside of the corner
            let t = race.time * 0.35
            let eye = Vec3(player.x + cos(t) * 26 + sin(heading) * 14,
                           player.y + 9.0,
                           player.z + sin(t) * 26 + cos(heading) * 14)
            let dir = norm(Vec3(player.x - eye.x, player.y + 0.4 - eye.y, player.z - eye.z))
            return Camera(eye: eye, yaw: atan2(dir.x, dir.z), pitch: asin(dir.y), fov: 0.95)
        case 3:      // trackside: a camera near the track, following the car
            let i = track.index(at: player.s + 55)
            let nx = -track.tz[i], nz = track.tx[i]
            let eye = Vec3(track.px[i] + nx * 12.0, track.py[i] + 4.2, track.pz[i] + nz * 12.0)
            let dir = norm(Vec3(player.x - eye.x, player.y + 0.5 - eye.y, player.z - eye.z))
            return Camera(eye: eye, yaw: atan2(dir.x, dir.z), pitch: asin(max(-1, min(1, dir.y))), fov: 0.85)
        default:     // chase
            let back = 8.6, height = 3.15
            let yaw = heading + lookYaw
            let eye = Vec3(player.x - sin(yaw) * back, player.y + height, player.z - cos(yaw) * back)
            return Camera(eye: eye, yaw: yaw, pitch: -0.10 - lookPitch, fov: 1.12)
        }
    }

    // MARK: - render

    public func render(_ r: Renderer) {
        let player = race.cars[0]
        r.clear()
        let cam = camera(for: player)
        r.setCamera(cam)
        scene.draw(r, eye: cam.eye)
        for car in race.cars {
            meshes.mesh(car).drawShadow(r, x: car.x, y: car.y, z: car.z, heading: car.heading)
        }
        for car in race.cars {
            if car.isPlayer && cameraMode == 1 { continue }   // no car in front of the onboard camera
            let m = meshes.mesh(car)
            m.draw(r, x: car.x, y: car.y, z: car.z, heading: car.heading, steer: car.steerVisual)
        }
    }

    public func hudState() -> HudState {
        var s = HudState()
        let player = race.cars[0]
        s.speedKph = player.v * 3.6
        s.gear = min(8, max(1, 1 + Int(player.v / TrackModel.vMax * 7.0)))
        s.lap = min(player.lap + 1, totalLaps)
        s.totalLaps = totalLaps
        s.position = race.position(of: player)
        s.lapTime = phase == .menu ? 0 : race.time - player.lapStart
        s.bestLap = player.bestLap
        s.lastLap = player.lastLap
        s.cameraName = cameraNames[min(cameraMode, cameraNames.count - 1)]
        s.showTouch = showTouch
        s.playerX = player.x
        s.playerZ = player.z
        s.carPositions = race.cars.map { ($0.x, $0.z, $0.isPlayer ? Hud.accent : $0.team.rgbColour) }

        let order = race.standings
        var rows: [HudRow] = []
        for (i, c) in order.enumerated() {
            let gap: String
            if i == 0 {
                gap = "LEADER"
            } else {
                let ahead = order[i - 1]
                var metres = (ahead.s + Double(ahead.lap) * track.length) - (c.s + Double(c.lap) * track.length)
                if metres < 0 { metres += track.length }
                gap = String(format: "+%.1fS", metres / max(20.0, c.v))
            }
            rows.append(HudRow(name: c.isPlayer ? "YOU" : c.team.short,
                               colour: c.team.rgbColour, gap: gap, isPlayer: c.isPlayer))
        }
        s.rows = rows

        switch phase {
        case .menu:
            s.message = "APEX FORMULA"
            s.message2 = "PRESS ENTER OR CLICK TO RACE"
            s.hint = "WASD / ARROWS DRIVE   C CAMERA   ESC PAUSE   M MOUSE STEER"
        case .paused:
            s.message = "PAUSED"
            s.message2 = "ESC TO CONTINUE"
        case .finished:
            s.message = "FINISHED"
            s.message2 = "P\(race.position(of: player))  BEST \(Hud.timeText(player.bestLap))  -  ENTER TO RACE AGAIN"
        case .racing:
            if race.countdown > 0 {
                let n = Int(ceil(race.countdown - 0.6))
                s.message = n > 0 ? "\(n)" : "GO"
                s.message2 = nil
            } else if race.time - player.lapStart < 1.2 && player.lap == 0 {
                s.message = "GO"
            }
        }
        return s
    }
}

extension Team {
    var rgbColour: UInt32 {
        rgb(r, g, b)
    }
}

import Foundation

public struct DriverInput {
    public var throttle: Double = 0
    public var brake: Double = 0
    public var steer: Double = 0
    public var handbrake: Bool = false
    public init(throttle: Double = 0, brake: Double = 0, steer: Double = 0, handbrake: Bool = false) {
        self.throttle = throttle
        self.brake = brake
        self.steer = steer
        self.handbrake = handbrake
    }
}

public struct Team {
    public let name: String
    public let short: String
    public let r: Double, g: Double, b: Double
}

public let teams: [Team] = [
    Team(name: "Ferrari", short: "FER", r: 0.86, g: 0.10, b: 0.12),
    Team(name: "Mercedes", short: "MER", r: 0.20, g: 0.85, b: 0.78),
    Team(name: "Red Bull", short: "RBR", r: 0.15, g: 0.28, b: 0.75),
    Team(name: "McLaren", short: "MCL", r: 0.95, g: 0.55, b: 0.10),
    Team(name: "Aston Martin", short: "AMR", r: 0.10, g: 0.50, b: 0.35),
    Team(name: "Alpine", short: "ALP", r: 0.25, g: 0.45, b: 0.90),
    Team(name: "Williams", short: "WIL", r: 0.30, g: 0.65, b: 0.95),
    Team(name: "Haas", short: "HAA", r: 0.85, g: 0.85, b: 0.85),
    Team(name: "Sauber", short: "SAU", r: 0.15, g: 0.75, b: 0.30),
]

public final class RaceCar {
    public let id: Int
    public let team: Team
    public var s: Double
    public var d: Double
    public var v: Double = 0
    public let pace: Double
    public var lane: Double
    public var laneTimer: Double = 0
    public var lap: Int = 0
    public var lapStart: Double = 0
    public var lastLap: Double = 0
    public var bestLap: Double = .greatestFiniteMagnitude
    public var isPlayer: Bool = false
    public var x: Double = 0
    public var z: Double = 0
    public var y: Double = 0
    public var heading: Double = 0
    public var steerVisual: Double = 0
    public var finished: Bool = false
    public var finishTime: Double = 0

    init(id: Int, team: Team, s: Double, lane: Double, pace: Double) {
        self.id = id
        self.team = team
        self.s = s
        self.d = lane
        self.lane = lane >= 0 ? 1 : -1
        self.pace = pace
    }
}

public final class Race {
    public let track: TrackModel
    public let cars: [RaceCar]
    public private(set) var time: Double = 0
    public var raceTime: Double = 0
    public private(set) var contactTime: Double = 0
    public private(set) var minGap: Double = .greatestFiniteMagnitude
    public let aiDrivesAll: Bool
    public private(set) var playerLaps: Int = 0
    public var started = false
    public var countdown: Double = 4.0
    public var totalLaps = 3

    public init(track: TrackModel, aiDrivesAll: Bool = false) {
        self.aiDrivesAll = aiDrivesAll
        self.track = track
        var list: [RaceCar] = []
        let grid = 9
        for i in 0..<grid {
            let t = teams[i % teams.count]
            let row = i / 2
            let lane = (i % 2 == 0) ? 3.4 : -3.4
            let car = RaceCar(id: i, team: t,
                              s: track.length - 18.0 - Double(row) * 14.0,
                              lane: lane,
                              pace: 0.945 + 0.0150 * Double(i))
            list.append(car)
        }
        list[0].isPlayer = !aiDrivesAll
        cars = list
        placeOnTrack()
    }

    // MARK: - placement

    private func placeOnTrack(includePlayer: Bool = true) {
        for c in cars where includePlayer || !c.isPlayer {
            let i = track.index(at: c.s)
            let p = track.point(i, offset: c.d)
            c.x = p.x
            c.z = p.z
            c.y = track.height(i)
            c.heading = atan2(track.tx[i], track.tz[i])
        }
    }

    // MARK: - update

    public func update(dt: Double, player: DriverInput) {
        if !started {
            if countdown > 0 {
                countdown -= dt
                placeOnTrack()
                return
            }
            started = true
            time = 0
            for c in cars { c.lapStart = 0 }
        }
        time += dt
        raceTime += dt
        let L = track.length

        for c in cars where !c.isPlayer {
            driveAI(c, dt)
        }

        if !aiDrivesAll {
            updatePlayer(dt, input: player)
        }
        resolveContacts(dt)
        placeOnTrack(includePlayer: false)   // the player drives in world space

        // timing
        for c in cars where !c.isPlayer {
            while c.s >= L {
                c.s -= L
                if c.lap == 0 {
                    // first crossing of the line: this is where lap 1 starts
                    c.lap = 1
                } else {
                    c.lastLap = time - c.lapStart
                    c.bestLap = min(c.bestLap, c.lastLap)
                    c.lap += 1
                }
                c.lapStart = time
            }
            if c.s < 0 { c.s += L }
        }
        if cars[0].lap > playerLaps {
            playerLaps = cars[0].lap
        }
    }

    private func driveAI(_ c: RaceCar, _ dt: Double) {
        let L = track.length
        let vmax = TrackModel.vMax * c.pace
        let i = track.index(at: c.s)

        var target = vmax
        var dist = 3.0
        while dist < TrackModel.lookAhead {
            let j = track.index(at: c.s + dist)
            let lim = min(vmax, track.vlim[j] * c.pace)
            let allowed = sqrt(lim * lim + 2.0 * TrackModel.aBrake * dist)
            if allowed < target { target = allowed }
            dist += 4.0
        }

        var myLane = c.lane
        var myTarget = track.laneTarget(i, lane: myLane)

        var ahead: RaceCar?
        var aheadGap: Double = 1e9
        var alongside: RaceCar?
        var alongsideGap: Double = 1e9
        for o in cars where o !== c {
            var gap = o.s - c.s
            while gap > L * 0.5 { gap -= L }
            while gap < -L * 0.5 { gap += L }
            let dd = o.d - myTarget
            if gap > 0.8 && gap < 110.0 && abs(dd) < 2.4 && gap < aheadGap {
                aheadGap = gap
                ahead = o
            }
            if abs(gap) <= 10.0 && abs(o.d - c.d) < 3.0 && abs(gap) < alongsideGap {
                alongsideGap = abs(gap)
                alongside = o
            }
        }

        var wanted = 8.0 + 0.62 * c.v
        let attacking = (ahead != nil && c.pace > ahead!.pace + 0.004 && aheadGap < 70.0)
        if attacking { wanted = 6.5 + 0.36 * c.v }
        let blocked = (ahead != nil && aheadGap < wanted)

        var targetD = myTarget
        if blocked, let a = ahead {
            let other = -myLane
            let otherTarget = track.laneTarget(track.index(at: c.s) + 11, lane: other)
            var clear = true
            for o in cars where o !== c {
                var gap = o.s - c.s
                while gap > L * 0.5 { gap -= L }
                while gap < -L * 0.5 { gap += L }
                if gap > -8.0 && gap < 18.0 && abs(o.d - otherTarget) < 2.9 {
                    clear = false
                    break
                }
            }
            let closing = c.v - a.v
            let wantsOut = closing > 0.15 || aheadGap < 13.0 || attacking
            if clear && wantsOut && c.laneTimer <= 0 {
                c.lane = other
                c.laneTimer = 1.5
                myLane = other
                myTarget = otherTarget
                targetD = myTarget
                if aheadGap < 10.0 { target = min(target, a.v + 0.4) }
            } else {
                target = min(target, a.v + clampD((aheadGap - wanted) * 0.6, -9, 6))
                if aheadGap < 8.0 && closing > 0 { target = min(target, a.v - 1.5) }
            }
        } else if let a = ahead, aheadGap < 55.0 {
            target = min(target, a.v + clampD((aheadGap - wanted) * 0.5, -6, 5))
        }

        if c.laneTimer > 0 { c.laneTimer -= dt }
        targetD = clampD(targetD, -TrackModel.lineLimit, TrackModel.lineLimit)

        if let o = alongside, alongsideGap < 7.5 {
            if abs(targetD - o.d) < 3.2 {
                let away: Double = targetD >= o.d ? 1 : -1
                var cand = clampD(o.d + away * 3.2, -TrackModel.lineLimit, TrackModel.lineLimit)
                if abs(cand - o.d) < 3.0 {
                    cand = clampD(o.d - away * 3.2, -TrackModel.lineLimit, TrackModel.lineLimit)
                }
                targetD = cand
            }
        }

        if let a = ahead {
            let stopOk = sqrt(max(0, a.v * a.v + 2.0 * TrackModel.aBrake * max(0, aheadGap - 4.5)))
            target = min(target, stopOk)
        }

        target = clampD(target, 5.0, vmax)
        if c.v < target {
            let acc = TrackModel.aDrive * max(0, 1.0 - pow(c.v / vmax, 1.5)) + 1.0
            c.v = min(target, c.v + acc * dt)
        } else {
            c.v = max(target, c.v - TrackModel.aBrake * dt)
        }

        let rate = 6.5 + 0.09 * c.v
        c.d = clampD(c.d + clampD(targetD - c.d, -rate * dt, rate * dt),
                     -TrackModel.lineLimit, TrackModel.lineLimit)
        c.steerVisual = clampD((targetD - c.d) * 0.35, -1, 1)
        c.s += c.v * dt
    }

    private func updatePlayer(_ dt: Double, input: DriverInput) {
        let p = cars[0]
        let L = track.length

        let idx = track.index(at: p.s)
        let onTrack = abs(p.d) <= TrackModel.halfWidth + 0.6

        var v = p.v
        let vmax = TrackModel.vMax * (onTrack ? 1.0 : 0.42)
        let grip = onTrack ? 1.0 : 0.55

        if input.throttle > 0 && v < vmax {
            let a = TrackModel.aDrive * max(0, 1.0 - pow(min(v / vmax, 0.999), 1.5)) + 1.0
            v += a * input.throttle * dt
        }
        if input.brake > 0 {
            v -= TrackModel.aBrake * input.brake * dt
        }
        // rolling drag and off-track drag
        v -= (0.35 + v * 0.0022 + (onTrack ? 0 : 6.0)) * dt
        if input.handbrake { v -= 18.0 * dt }
        v = max(0, min(v, vmax))

        // yaw rate limited by lateral grip: a = v * yaw
        let lateralLimit = TrackModel.aLat * grip
        let maxYaw = min(2.6, lateralLimit / max(v, 5.0))
        let yaw = input.steer * maxYaw * (v > 1.0 ? 1 : 0)
        p.heading += yaw * dt

        p.x += sin(p.heading) * v * dt
        p.z += cos(p.heading) * v * dt

        let near = track.nearestIndex(x: p.x, z: p.z, hint: idx, window: 60)
        // signed lateral offset, the barrier stops the car
        let limit = TrackModel.halfWidth + 3.9
        var off = near.offset
        if abs(off) > limit {
            off = clampD(off, -limit, limit)
            let base = track.point(near.index, offset: off)
            p.x = base.x
            p.z = base.z
            // slide along the barrier instead of sticking to it
            let tangentYaw = atan2(track.tx[near.index], track.tz[near.index])
            var dy = tangentYaw - p.heading
            while dy > .pi { dy -= 2 * .pi }
            while dy < -.pi { dy += 2 * .pi }
            if abs(dy) > 0.9 {
                p.heading = tangentYaw + clampD(dy, -0.9, 0.9)
                v = min(v, 12)
            } else {
                p.heading += dy * 0.25 * dt * 60.0
                v = min(v, 26)
            }
        }

        // progress along the lap, with wrap detection
        var newS = Double(near.index) * track.step
        let prevS = p.s
        if newS > L * 0.75 && prevS < L * 0.25 { newS -= L }
        if newS < L * 0.25 && prevS > L * 0.75 { newS += L }
        if newS >= L {
            newS -= L
            if p.lap == 0 {
                p.lap = 1
            } else {
                p.lastLap = time - p.lapStart
                p.bestLap = min(p.bestLap, p.lastLap)
                p.lap += 1
            }
            p.lapStart = time
            playerLaps = p.lap
        }
        p.s = max(0, min(L - 0.001, newS))
        p.d = off
        p.v = v
        p.steerVisual = input.steer

        if p.lap >= totalLaps && !p.finished {
            p.finished = true
            p.finishTime = time
        }
    }

    private func resolveContacts(_ dt: Double) {
        let count = cars.count
        for a in 0..<count {
            for b in (a + 1)..<count {
                let c1 = cars[a], c2 = cars[b]
                let dx = c1.x - c2.x
                let dz = c1.z - c2.z
                let dist = hypot(dx, dz)
                if dist < minGap { minGap = dist }
                if dist < 3.0 && dist > 1e-4 {
                    contactTime += dt
                    let push = (3.0 - dist) * 0.5
                    let ux = dx / dist, uz = dz / dist
                    if c1.isPlayer {
                        c1.x += ux * push
                        c1.z += uz * push
                    }
                    if c2.isPlayer {
                        c2.x -= ux * push
                        c2.z -= uz * push
                    }
                    c1.v *= 0.94
                    c2.v *= 0.94
                }
            }
        }
    }

    public var standings: [RaceCar] {
        cars.sorted { $0.lap != $1.lap ? $0.lap > $1.lap : $0.s > $1.s }
    }

    public func position(of car: RaceCar) -> Int {
        let order = standings
        return (order.firstIndex { $0 === car } ?? 0) + 1
    }

    public func gapAhead(of car: RaceCar) -> Double? {
        let order = standings
        guard let i = order.firstIndex(where: { $0 === car }), i > 0 else { return nil }
        let me = order[i], him = order[i - 1]
        var gap = (him.s + Double(him.lap) * track.length) - (me.s + Double(me.lap) * track.length)
        if gap < 0 { gap += track.length }
        return gap
    }
}

/// A simple driver used only for tests: aims at the racing line and brakes for
/// the next corner. Proves the player physics can get round the lap.
public enum Autopilot {
    public static func input(for car: RaceCar, track: TrackModel) -> DriverInput {
        // pure pursuit: aim at a point on the racing line a little ahead
        let idx = track.index(at: car.s + 22)
        let aim = track.point(idx, offset: track.racing[idx] * 0.55)
        let dx = aim.x - car.x
        let dz = aim.z - car.z
        let desired = atan2(dx, dz)
        var dy = desired - car.heading
        while dy > .pi { dy -= 2 * .pi }
        while dy < -.pi { dy += 2 * .pi }
        let steer = clampD(dy * 2.4, -1, 1)

        var limit = TrackModel.vMax
        var dist = 6.0
        while dist < 120.0 {
            let j = track.index(at: car.s + dist)
            let allowed = (track.vlim[j] * track.vlim[j] + 2.0 * TrackModel.aBrake * dist).squareRoot() * 0.82
            limit = min(limit, allowed)
            dist += 8.0
        }
        let throttle: Double = car.v < limit ? 1 : 0
        let brake: Double = car.v > limit + 4 ? 1 : 0
        return DriverInput(throttle: throttle, brake: brake, steer: steer)
    }
}

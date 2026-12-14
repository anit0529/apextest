import Foundation
import simd
import DriveSimCore

public enum GameModeType: String, Codable, CaseIterable, Sendable {
    case freeRoam = "Free Roam"
    case cityDriving = "City Driving"
    case highwayCruising = "Highway Cruising"
    case parkingChallenge = "Parking Challenge"
    case drivingSchool = "Driving School"
    case testTrack = "Test Track"
    case offRoad = "Off-Road Trail"
    case timeTrial = "Time Trial"
    case trafficChallenge = "Traffic Challenge"
}

public enum WeatherCondition: String, Codable, CaseIterable, Sendable {
    case clear = "Clear"
    case overcast = "Overcast"
    case rain = "Rain"
    case fog = "Fog"
}

public enum TrafficSignalColor: String, Sendable {
    case green
    case yellow
    case red
}

public struct TrafficAgent: Identifiable, Sendable {
    public let id: Int
    public var position: SIMD3<Float>
    public var yawRad: Float
    public var speedMps: Float
    public var targetSpeedMps: Float
    public var laneIndex: Int
    public var pathProgress: Float
    public var color: RGBColor
    public var braking: Bool
}

public struct StationZone: Identifiable, Sendable {
    public enum Kind: String, Sendable { case fuel, repair }
    public let id: String
    public let kind: Kind
    public let centerXZ: SIMD2<Float>
    public let radiusMeters: Float
}

public struct DrivingLesson: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let objective: String
    public let spawnPosition: SIMD3<Float>
    public let spawnYaw: Float
    public let targetPosition: SIMD3<Float>
    public let targetRadius: Float
    public let weather: WeatherCondition
}

public struct BuildingObstacle: Sendable {
    public let minXZ: SIMD2<Float>
    public let maxXZ: SIMD2<Float>
    public let height: Float
}

/// Unified connected driving world with:
/// - Modern City grid + traffic lights
/// - Highway Perimeter Loop
/// - Elevated Mountain Road (real heightfield)
/// - Test Track & Racing Circuit with kerbs
/// - Parking Challenge Bays
/// - Off-Road Dirt & Puddle Trail
/// - Fuel & Repair Service Stations
public final class DrivingWorld: WorldSurfaceQuery, @unchecked Sendable {
    public var weather: WeatherCondition = .clear
    public var timeOfDayHours: Float = 14.5 // 0..24
    public var autoTimeCycle: Bool = true
    public private(set) var roadWetness: Float = 0.0 // 0..1

    public private(set) var signalCycleSeconds: Float = 0
    public private(set) var northSouthSignal: TrafficSignalColor = .green
    public private(set) var eastWestSignal: TrafficSignalColor = .red

    public private(set) var trafficAgents: [TrafficAgent] = []
    public let buildings: [BuildingObstacle]
    public let stations: [StationZone]
    public let lessons: [DrivingLesson]

    // Track loop waypoints (oval + chicane circuit in +X/+Z quadrant)
    public let trackCenterXZ = SIMD2<Float>(340, 0)
    public let parkingBayCenterXZ = SIMD2<Float>(-140, 140)
    public let mountainCenterXZ = SIMD2<Float>(-360, -280)
    public let offroadCenterXZ = SIMD2<Float>(0, -340)

    public init() {
        // City blocks inside [-120..120] x [-120..120], leaving 22m wide avenues at x = -60, 0, 60 and z = -60, 0, 60
        var built: [BuildingObstacle] = []
        let blockStarts: [Float] = [-102, -44, 16, 76]
        for bx in blockStarts {
            for bz in blockStarts {
                // Leave central plaza & parking entrance open
                if bx == -44 && bz == 16 { continue }
                let h: Float = 14.0 + Float((abs(Int(bx) * 7 + Int(bz) * 13)) % 28)
                built.append(BuildingObstacle(
                    minXZ: SIMD2<Float>(bx, bz),
                    maxXZ: SIMD2<Float>(bx + 28, bz + 28),
                    height: h
                ))
            }
        }
        self.buildings = built

        self.stations = [
            StationZone(id: "city_fuel", kind: .fuel, centerXZ: SIMD2<Float>(-30, 30), radiusMeters: 9.0),
            StationZone(id: "city_repair", kind: .repair, centerXZ: SIMD2<Float>(-28, 52), radiusMeters: 9.0),
            StationZone(id: "track_pit_fuel", kind: .fuel, centerXZ: SIMD2<Float>(245, -20), radiusMeters: 10.0)
        ]

        self.lessons = [
            DrivingLesson(
                id: "lesson_parallel_park",
                title: "Precision Reverse & Bay Parking",
                objective: "Smoothly steer into the marked bay at low speed and stop completely with the parking brake.",
                spawnPosition: SIMD3<Float>(-140, 0.4, 110),
                spawnYaw: 0,
                targetPosition: SIMD3<Float>(-140, 0.4, 140),
                targetRadius: 3.4,
                weather: .clear
            ),
            DrivingLesson(
                id: "lesson_abs_brake",
                title: "Emergency ABS Braking",
                objective: "Accelerate to 90 km/h on the test straight, then perform a controlled full-brake stop inside the target box.",
                spawnPosition: SIMD3<Float>(255, 0.4, -120),
                spawnYaw: 0,
                targetPosition: SIMD3<Float>(255, 0.4, 60),
                targetRadius: 6.5,
                weather: .clear
            ),
            DrivingLesson(
                id: "lesson_wet_corner",
                title: "Wet-Road Traction Control",
                objective: "Navigate the slick rain circuit corner without spinning out and reach the exit gate.",
                spawnPosition: SIMD3<Float>(340, 0.4, -110),
                spawnYaw: .pi * 0.5,
                targetPosition: SIMD3<Float>(430, 0.4, 0),
                targetRadius: 8.5,
                weather: .rain
            ),
            DrivingLesson(
                id: "lesson_hill_start",
                title: "Mountain Slope Hill Start",
                objective: "Hold on the steep mountain grade and climb smoothly to the summit checkpoint.",
                spawnPosition: SIMD3<Float>(-320, 4.0, -240),
                spawnYaw: -.pi * 0.65,
                targetPosition: SIMD3<Float>(-390, 14.0, -310),
                targetRadius: 9.0,
                weather: .overcast
            )
        ]

        rebuildTraffic(density: 0.6)
    }

    public func spawnPoint(for mode: GameModeType) -> (SIMD3<Float>, Float) {
        switch mode {
        case .freeRoam, .cityDriving, .trafficChallenge:
            return (SIMD3<Float>(8, 0.4, -45), 0)
        case .highwayCruising:
            return (SIMD3<Float>(185, 0.4, -50), 0)
        case .parkingChallenge:
            return (SIMD3<Float>(-140, 0.4, 105), 0)
        case .drivingSchool:
            return (lessons[0].spawnPosition, lessons[0].spawnYaw)
        case .testTrack, .timeTrial:
            return (SIMD3<Float>(255, 0.4, -110), 0)
        case .offRoad:
            return (SIMD3<Float>(0, 0.6, -245), .pi)
        }
    }

    public func rebuildTraffic(density: Float) {
        let count = Int(round(max(0, min(1, density)) * 18.0))
        let colors: [RGBColor] = [
            .alpineWhite, .gunmetalSilver, .obsidianBlack, .midnightBlue,
            RGBColor(r: 0.65, g: 0.14, b: 0.16), RGBColor(r: 0.25, g: 0.45, b: 0.35)
        ]
        var list: [TrafficAgent] = []
        for i in 0..<count {
            let lane = i % 4
            let progress = Float(i) / max(1.0, Float(count))
            let (pos, yaw) = trafficPose(lane: lane, progress: progress)
            list.append(TrafficAgent(
                id: i,
                position: pos,
                yawRad: yaw,
                speedMps: 11.0,
                targetSpeedMps: lane >= 2 ? 22.0 : 12.5,
                laneIndex: lane,
                pathProgress: progress,
                color: colors[i % colors.count],
                braking: false
            ))
        }
        trafficAgents = list
    }

    public func step(dt: Float, playerPosition: SIMD3<Float>, trafficDensity: Float) {
        if autoTimeCycle {
            timeOfDayHours += dt * 0.018 // ~1.5 min per full day/night cycle feel
            if timeOfDayHours >= 24.0 { timeOfDayHours -= 24.0 }
        }

        // Rain wetness build/dry
        if weather == .rain {
            roadWetness = min(1.0, roadWetness + dt * 0.08)
        } else {
            roadWetness = max(0.0, roadWetness - dt * 0.03)
        }

        // Traffic signal cycle (18s green, 3s yellow, 18s red)
        signalCycleSeconds = (signalCycleSeconds + dt).truncatingRemainder(dividingBy: 39.0)
        if signalCycleSeconds < 16.5 {
            northSouthSignal = .green
            eastWestSignal = .red
        } else if signalCycleSeconds < 19.5 {
            northSouthSignal = .yellow
            eastWestSignal = .red
        } else if signalCycleSeconds < 36.0 {
            northSouthSignal = .red
            eastWestSignal = .green
        } else {
            northSouthSignal = .red
            eastWestSignal = .yellow
        }

        let desiredCount = Int(round(max(0, min(1, trafficDensity)) * 18.0))
        if abs(desiredCount - trafficAgents.count) >= 2 {
            rebuildTraffic(density: trafficDensity)
        }

        // Update AI traffic
        for i in 0..<trafficAgents.count {
            var agent = trafficAgents[i]
            var desiredSpeed = agent.targetSpeedMps

            // Respect traffic lights near city intersections (x/z multiples of 60)
            if agent.laneIndex < 2 {
                let nearNS = agent.laneIndex == 0
                let sig = nearNS ? northSouthSignal : eastWestSignal
                if sig != .green {
                    let coord = nearNS ? agent.position.z : agent.position.x
                    let modCoord = coord.truncatingRemainder(dividingBy: 60.0)
                    if abs(modCoord) > 10 && abs(modCoord) < 22 {
                        desiredSpeed = 0
                    }
                }
            }

            // Yield to player ahead
            let toPlayer = SIMD2<Float>(playerPosition.x - agent.position.x, playerPosition.z - agent.position.z)
            let distPlayer = simd_length(toPlayer)
            let fwd = SIMD2<Float>(sin(agent.yawRad), cos(agent.yawRad))
            if distPlayer < 16.0 && simd_dot(toPlayer / max(0.01, distPlayer), fwd) > 0.65 {
                desiredSpeed = 0
            }

            // Yield to other traffic ahead
            for j in 0..<trafficAgents.count where j != i {
                let other = trafficAgents[j]
                let dVec = SIMD2<Float>(other.position.x - agent.position.x, other.position.z - agent.position.z)
                let d = simd_length(dVec)
                if d < 14.0 && simd_dot(dVec / max(0.01, d), fwd) > 0.72 {
                    desiredSpeed = min(desiredSpeed, other.speedMps * 0.7)
                }
            }

            agent.braking = desiredSpeed < agent.speedMps - 0.8
            let accelRate: Float = desiredSpeed > agent.speedMps ? 4.5 : 9.0
            agent.speedMps += (desiredSpeed - agent.speedMps) * min(1.0, accelRate * dt)

            let pathPerimeter: Float = agent.laneIndex < 2 ? 240.0 : 880.0
            agent.pathProgress = (agent.pathProgress + (agent.speedMps * dt) / pathPerimeter).truncatingRemainder(dividingBy: 1.0)
            let (newPos, newYaw) = trafficPose(lane: agent.laneIndex, progress: agent.pathProgress)
            agent.position = newPos
            agent.yawRad = newYaw
            trafficAgents[i] = agent
        }
    }

    private func trafficPose(lane: Int, progress: Float) -> (SIMD3<Float>, Float) {
        switch lane {
        case 0: // City Northbound/Southbound avenue x = 4
            let z = -120.0 + progress * 240.0
            return (SIMD3<Float>(4.0, 0.35, z), 0)
        case 1: // City East/West avenue z = 4
            let x = -120.0 + progress * 240.0
            return (SIMD3<Float>(x, 0.35, 4.0), .pi * 0.5)
        case 2: // Outer highway loop clockwise
            let angle = progress * .pi * 2.0
            let rx: Float = 185.0
            let rz: Float = 185.0
            let x = cos(angle) * rx
            let z = sin(angle) * rz
            let yaw = atan2(-sin(angle) * rx, cos(angle) * rz)
            return (SIMD3<Float>(x, 0.35, z), yaw)
        default: // Outer highway counter-lane
            let angle = (1.0 - progress) * .pi * 2.0
            let rx: Float = 175.0
            let rz: Float = 175.0
            let x = cos(angle) * rx
            let z = sin(angle) * rz
            let yaw = atan2(sin(angle) * rx, -cos(angle) * rz)
            return (SIMD3<Float>(x, 0.35, z), yaw)
        }
    }

    // MARK: - WorldSurfaceQuery
    public func sampleGround(atXZ pos: SIMD2<Float>, weatherWetness: Float) -> GroundSample {
        let wetness = max(roadWetness, weatherWetness)

        // 1. Mountain elevation region (smooth conical + ridge hill in -X, -Z)
        let dMtn = simd_length(pos - mountainCenterXZ)
        var height: Float = 0
        var normal = SIMD3<Float>(0, 1, 0)
        if dMtn < 130.0 {
            let t = (130.0 - dMtn) / 130.0
            height = 18.0 * t * t * (3.0 - 2.0 * t)
            let dhdr = -18.0 * 6.0 * t * (1.0 - t) / 130.0
            let dir = dMtn > 0.1 ? (pos - mountainCenterXZ) / dMtn : SIMD2<Float>(1, 0)
            normal = simd_normalize(SIMD3<Float>(-dhdr * dir.x, 1.0, -dhdr * dir.y))
        }

        // 2. Off-road trail bumps & gravel
        let dOff = simd_length(pos - offroadCenterXZ)
        if dOff < 95.0 {
            let bump = sin(pos.x * 0.22) * cos(pos.y * 0.22) * 0.45
            height += bump
            let puddle = sin(pos.x * 0.08 + pos.y * 0.06) > 0.85
            let surf: SurfaceMaterial = puddle ? .puddle : .dirtOffroad
            return GroundSample(height: height, normal: normal, surface: surf)
        }

        // 3. Test track / Racing circuit oval around (340, 0)
        let relTrack = pos - trackCenterXZ
        if abs(relTrack.x) < 125 && abs(relTrack.y) < 155 {
            let distOval = abs(hypot(relTrack.x / 85.0, relTrack.y / 115.0) - 1.0)
            if distOval < 0.14 {
                if distOval > 0.115 {
                    return GroundSample(height: height + 0.03, normal: normal, surface: .kerb)
                }
                if wetness > 0.35 && sin(pos.x * 0.12) * cos(pos.y * 0.12) > 0.82 {
                    return GroundSample(height: height, normal: normal, surface: .puddle)
                }
                return GroundSample(height: height, normal: normal, surface: wetness > 0.2 ? .wetAsphalt : .dryAsphalt)
            }
            return GroundSample(height: height, normal: normal, surface: .grass)
        }

        // 4. City roads, highway loop, parking lot
        let onCityRoad = abs(pos.x) < 130 && abs(pos.y) < 130 && (
            abs(pos.x.truncatingRemainder(dividingBy: 60.0)) < 8.5 ||
            abs(pos.y.truncatingRemainder(dividingBy: 60.0)) < 8.5
        )
        let rOrigin = simd_length(pos)
        let onHighway = abs(rOrigin - 180.0) < 12.0
        let onParking = simd_length(pos - parkingBayCenterXZ) < 34.0
        let onMountainRoad = dMtn < 130.0 && abs(dMtn - 75.0) < 9.5

        if onCityRoad || onHighway || onParking || onMountainRoad {
            if wetness > 0.4 && sin(pos.x * 0.09) * cos(pos.y * 0.09) > 0.86 {
                return GroundSample(height: height, normal: normal, surface: .puddle)
            }
            return GroundSample(height: height, normal: normal, surface: wetness > 0.2 ? .wetAsphalt : .dryAsphalt)
        }

        if dMtn < 130.0 {
            return GroundSample(height: height, normal: normal, surface: .gravel)
        }
        return GroundSample(height: height, normal: normal, surface: .grass)
    }

    public func resolveWallCollisions(position: inout SIMD3<Float>, velocity: inout SIMD3<Float>, halfExtents: SIMD2<Float>, yaw: Float) -> Float {
        let radius = max(halfExtents.x, halfExtents.y) * 0.82
        var maxImpulse: Float = 0

        for b in buildings {
            let clampedX = min(b.maxXZ.x, max(b.minXZ.x, position.x))
            let clampedZ = min(b.maxXZ.y, max(b.minXZ.y, position.z))
            let dx = position.x - clampedX
            let dz = position.z - clampedZ
            let distSq = dx * dx + dz * dz
            if distSq < radius * radius {
                let dist = sqrt(max(0.0001, distSq))
                let nx = dx / dist
                let nz = dz / dist
                let overlap = radius - dist
                position.x += nx * overlap
                position.z += nz * overlap
                let vn = velocity.x * nx + velocity.z * nz
                if vn < 0 {
                    let impulse = -vn * 1.25
                    maxImpulse = max(maxImpulse, impulse)
                    velocity.x -= nx * vn * 1.32
                    velocity.z -= nz * vn * 1.32
                    velocity *= 0.88
                }
            }
        }

        // World boundary [-580..580]
        let bound: Float = 560.0
        if abs(position.x) > bound {
            position.x = copysign(bound, position.x)
            maxImpulse = max(maxImpulse, abs(velocity.x))
            velocity.x = -velocity.x * 0.4
        }
        if abs(position.z) > bound {
            position.z = copysign(bound, position.z)
            maxImpulse = max(maxImpulse, abs(velocity.z))
            velocity.z = -velocity.z * 0.4
        }
        return maxImpulse
    }
}

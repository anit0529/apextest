import Foundation
import simd
import DriveSimCore
import DriveSimVehicles

public enum SurfaceMaterial: String, Codable, Sendable {
    case dryAsphalt
    case wetAsphalt
    case puddle
    case kerb
    case gravel
    case dirtOffroad
    case grass

    public var baseFrictionMultiplier: Float {
        switch self {
        case .dryAsphalt: return 1.00
        case .wetAsphalt: return 0.74
        case .puddle: return 0.44
        case .kerb: return 0.92
        case .gravel: return 0.66
        case .dirtOffroad: return 0.62
        case .grass: return 0.54
        }
    }

    public var rollingResistance: Float {
        switch self {
        case .dryAsphalt, .wetAsphalt, .kerb: return 0.013
        case .puddle: return 0.032
        case .gravel: return 0.038
        case .dirtOffroad: return 0.045
        case .grass: return 0.055
        }
    }
}

public struct GroundSample: Sendable {
    public var height: Float
    public var normal: SIMD3<Float>
    public var surface: SurfaceMaterial

    public init(height: Float = 0, normal: SIMD3<Float> = SIMD3<Float>(0, 1, 0), surface: SurfaceMaterial = .dryAsphalt) {
        self.height = height
        self.normal = normal
        self.surface = surface
    }
}

public protocol WorldSurfaceQuery: Sendable {
    func sampleGround(atXZ pos: SIMD2<Float>, weatherWetness: Float) -> GroundSample
    func resolveWallCollisions(position: inout SIMD3<Float>, velocity: inout SIMD3<Float>, halfExtents: SIMD2<Float>, yaw: Float) -> Float
}

public struct FlatTestSurface: WorldSurfaceQuery {
    public var surface: SurfaceMaterial
    public init(surface: SurfaceMaterial = .dryAsphalt) { self.surface = surface }
    public func sampleGround(atXZ pos: SIMD2<Float>, weatherWetness: Float) -> GroundSample {
        let effectiveSurface: SurfaceMaterial = (surface == .dryAsphalt && weatherWetness > 0.25) ? .wetAsphalt : surface
        return GroundSample(height: 0, normal: SIMD3<Float>(0, 1, 0), surface: effectiveSurface)
    }
    public func resolveWallCollisions(position: inout SIMD3<Float>, velocity: inout SIMD3<Float>, halfExtents: SIMD2<Float>, yaw: Float) -> Float {
        return 0
    }
}

public struct WheelState: Sendable {
    public var angularVelocityRadPerSec: Float = 0
    public var rotationAngleRad: Float = 0
    public var steerAngleRad: Float = 0
    public var suspensionCompressionM: Float = 0.08
    public var previousCompressionM: Float = 0.08
    public var normalLoadN: Float = 3500
    public var longitudinalSlip: Float = 0
    public var lateralSlipAngleRad: Float = 0
    public var temperatureCelsius: Float = 40
    public var wearPercent: Float = 0 // 0...100
    public var brakeTempCelsius: Float = 45
    public var surface: SurfaceMaterial = .dryAsphalt
    public var isGrounded: Bool = true
    public var isLocked: Bool = false
    public var absPulsing: Bool = false

    public init() {}
}

public struct VehicleControlInputs: Sendable {
    public var throttle: Float = 0        // 0...1
    public var brake: Float = 0           // 0...1
    public var clutch: Float = 0          // 0=engaged, 1=pressed/disengaged
    public var handbrake: Float = 0       // 0...1
    public var requestedShiftUp: Bool = false
    public var requestedShiftDown: Bool = false
    public var requestedGear: Int? = nil  // Optional direct gear
    public var toggleIgnition: Bool = false
    public var hornActive: Bool = false

    public init() {}
}

public struct VehicleTelemetry: Sendable {
    public var speedMps: Float = 0
    public var speedKmh: Float = 0
    public var speedMph: Float = 0
    public var engineRPM: Float = 0
    public var engineTempCelsius: Float = 82
    public var engineOverheating: Bool = false
    public var boostBar: Float = 0
    public var blowOffTriggered: Bool = false
    public var currentGear: Int = 0 // -1 = R, 0 = N, 1..N = forward
    public var isShifting: Bool = false
    public var fuelLiters: Float = 50
    public var fuelCapacityLiters: Float = 50
    public var engineRunning: Bool = false
    public var engineStalled: Bool = false
    public var absActive: Bool = false
    public var tcsActive: Bool = false
    public var escActive: Bool = false
    public var engineDamage: Float = 0       // 0...1
    public var transmissionDamage: Float = 0 // 0...1
    public var bodyDamage: Float = 0         // 0...1
    public var lastCollisionImpulse: Float = 0
    public var pitchRadians: Float = 0
    public var rollRadians: Float = 0
    public var yawRadians: Float = 0
    public var steeringWheelAngleDeg: Float = 0
    public var lateralG: Float = 0
    public var longitudinalG: Float = 0
    public var maxTyreSlip: Float = 0
    public var peakBrakeTempC: Float = 45
    public var onKerbOrRough: Bool = false

    public init() {}
}

public struct VehicleAccessoryState: Equatable, Sendable {
    public var headlightsOn: Bool = false
    public var highBeamsOn: Bool = false
    public var leftIndicatorOn: Bool = false
    public var rightIndicatorOn: Bool = false
    public var hazardsOn: Bool = false
    public var parkingBrakeOn: Bool = true
    public var seatbeltFastened: Bool = true
    public var wipersSpeed: Int = 0 // 0=off, 1=intermittent, 2=fast
    public var wiperAngleRad: Float = 0
    public var windowsOpenRatio: Float = 0 // 0...1
    public var doorLeftOpen: Bool = false
    public var doorRightOpen: Bool = false
    public var hoodOpen: Bool = false
    public var trunkOpen: Bool = false
    public var indicatorBlinkPhase: Float = 0

    public var brakeLightsOn: Bool = false
    public var reverseLightsOn: Bool = false
    public var hornPlaying: Bool = false

    public init() {}
}

/// High-frequency, zero-allocation 4-wheel realistic vehicle dynamics engine.
public final class VehicleDynamicsEngine: @unchecked Sendable {
    public private(set) var spec: ResolvedVehicleSpec
    public private(set) var position: SIMD3<Float>
    public private(set) var velocity: SIMD3<Float> = .zero
    public private(set) var yawRad: Float = 0
    public private(set) var yawRateRadPerSec: Float = 0
    public private(set) var pitchRad: Float = 0
    public private(set) var pitchRate: Float = 0
    public private(set) var rollRad: Float = 0
    public private(set) var rollRate: Float = 0

    // Wheels ordered: 0=FL, 1=FR, 2=RL, 3=RR
    public private(set) var wheels: [WheelState] = Array(repeating: WheelState(), count: 4)
    public private(set) var telemetry = VehicleTelemetry()
    public var accessories = VehicleAccessoryState()

    private var currentGear: Int = 1 // Starts in 1 for auto or N for manual
    private var shiftTimer: Float = 0
    private var targetGearAfterShift: Int = 1
    private var engineRPM: Float
    private var engineTempC: Float = 75
    private var boostBar: Float = 0
    private var prevThrottle: Float = 0
    private var fuelLiters: Float
    private var engineRunning: Bool = true
    private var engineStalled: Bool = false
    private var absPulseClock: Float = 0

    private var engineDamage: Float = 0
    private var transmissionDamage: Float = 0
    private var bodyDamage: Float = 0

    public init(spec: ResolvedVehicleSpec, spawnPosition: SIMD3<Float> = SIMD3<Float>(0, 0.4, 0), spawnYawRad: Float = 0) {
        self.spec = spec
        self.position = spawnPosition
        self.yawRad = spawnYawRad
        self.engineRPM = spec.manifest.engine.idleRPM
        self.fuelLiters = spec.manifest.engine.fuelTankLiters
        self.telemetry.fuelLiters = self.fuelLiters
        self.telemetry.fuelCapacityLiters = spec.manifest.engine.fuelTankLiters
        self.telemetry.engineRunning = true
        resetWheelRestingLoads()
    }

    public func applyUpdatedSpec(_ newSpec: ResolvedVehicleSpec) {
        self.spec = newSpec
        self.telemetry.fuelCapacityLiters = newSpec.manifest.engine.fuelTankLiters
        self.fuelLiters = min(self.fuelLiters, newSpec.manifest.engine.fuelTankLiters)
    }

    public func reset(position: SIMD3<Float>, yawRad: Float, engineRunning: Bool = true) {
        self.position = position
        self.velocity = .zero
        self.yawRad = yawRad
        self.yawRateRadPerSec = 0
        self.pitchRad = 0
        self.pitchRate = 0
        self.rollRad = 0
        self.rollRate = 0
        self.engineRunning = engineRunning
        self.engineStalled = false
        self.engineRPM = engineRunning ? spec.manifest.engine.idleRPM : 0
        self.boostBar = 0
        self.currentGear = 1
        self.shiftTimer = 0
        self.wheels = Array(repeating: WheelState(), count: 4)
        resetWheelRestingLoads()
    }

    public func refuelFull() {
        fuelLiters = spec.manifest.engine.fuelTankLiters
    }

    public func repairAll() {
        engineDamage = 0
        transmissionDamage = 0
        bodyDamage = 0
        engineTempC = spec.manifest.engine.optimalTempCelsius
        for i in 0..<4 {
            wheels[i].wearPercent = 0
            wheels[i].brakeTempCelsius = 45
        }
    }

    private func resetWheelRestingLoads() {
        let totalWeight = spec.effectiveMassKg * 9.81
        let fBias = spec.manifest.dimensions.frontWeightBias
        wheels[0].normalLoadN = totalWeight * fBias * 0.5
        wheels[1].normalLoadN = totalWeight * fBias * 0.5
        wheels[2].normalLoadN = totalWeight * (1.0 - fBias) * 0.5
        wheels[3].normalLoadN = totalWeight * (1.0 - fBias) * 0.5
    }

    public func torqueCurveNm(atRPM rpm: Float) -> Float {
        let curve = spec.manifest.engine.torqueCurve
        guard !curve.isEmpty else { return 0 }
        if rpm <= curve[0].rpm { return curve[0].torqueNm * spec.effectiveTorqueMultiplier }
        if rpm >= curve[curve.count - 1].rpm { return curve[curve.count - 1].torqueNm * spec.effectiveTorqueMultiplier }
        for i in 0..<(curve.count - 1) {
            let a = curve[i]
            let b = curve[i + 1]
            if rpm >= a.rpm && rpm <= b.rpm {
                let t = (rpm - a.rpm) / max(1.0, b.rpm - a.rpm)
                return (a.torqueNm + (b.torqueNm - a.torqueNm) * t) * spec.effectiveTorqueMultiplier
            }
        }
        return curve[curve.count - 1].torqueNm * spec.effectiveTorqueMultiplier
    }

    /// Fixed-timestep physics update (recommended dt <= 1/120 s)
    public func step(
        dt: Float,
        controls: VehicleControlInputs,
        steeringNormalized: Float, // -1 (left) ... +1 (right)
        steeringWheelAngleDeg: Float,
        settings: SimSettings,
        world: WorldSurfaceQuery,
        weatherWetness: Float
    ) {
        absPulseClock += dt
        accessories.indicatorBlinkPhase += dt
        if accessories.wipersSpeed > 0 {
            let wiperRate: Float = accessories.wipersSpeed == 1 ? 2.4 : 4.6
            accessories.wiperAngleRad = 0.55 * (0.5 + 0.5 * sin(absPulseClock * wiperRate))
        } else {
            accessories.wiperAngleRad *= max(0, 1.0 - dt * 6.0)
        }

        if controls.toggleIgnition {
            engineRunning.toggle()
            if engineRunning {
                engineStalled = false
                engineRPM = max(spec.manifest.engine.idleRPM, 950)
            }
        }

        let dims = spec.manifest.dimensions
        let forward = SIMD3<Float>(sin(yawRad), 0, cos(yawRad))
        let right = SIMD3<Float>(cos(yawRad), 0, -sin(yawRad))

        let localForwardSpeed = simd_dot(velocity, forward)
        let localRightSpeed = simd_dot(velocity, right)
        let speedMps = hypot(localForwardSpeed, localRightSpeed)

        // 1. Gear Shifting & Transmission Logic
        handleTransmission(dt: dt, controls: controls, localForwardSpeed: localForwardSpeed, settings: settings)

        // 2. Steering Geometry (Ackermann + Speed-Sensitive)
        let maxSteerRad = spec.manifest.steering.maxWheelSteerAngleDegrees * .pi / 180.0
        let speedSteerAtten = 1.0 / (1.0 + abs(localForwardSpeed) * 0.022 * spec.manifest.steering.speedSensitivity)
        let centerSteerRad = steeringNormalized * maxSteerRad * speedSteerAtten
        let ack = spec.manifest.steering.ackermannFactor
        if abs(centerSteerRad) > 0.001 {
            let turnRadius = dims.wheelbaseMeters / max(0.01, tan(abs(centerSteerRad)))
            let inner = atan(dims.wheelbaseMeters / max(0.5, turnRadius - dims.frontTrackMeters * 0.5))
            let outer = atan(dims.wheelbaseMeters / (turnRadius + dims.frontTrackMeters * 0.5))
            let blendedInner = abs(centerSteerRad) + (inner - abs(centerSteerRad)) * ack
            let blendedOuter = abs(centerSteerRad) + (outer - abs(centerSteerRad)) * ack
            if centerSteerRad > 0 {
                wheels[0].steerAngleRad = blendedOuter
                wheels[1].steerAngleRad = blendedInner
            } else {
                wheels[0].steerAngleRad = -blendedInner
                wheels[1].steerAngleRad = -blendedOuter
            }
        } else {
            wheels[0].steerAngleRad = 0
            wheels[1].steerAngleRad = 0
        }
        wheels[2].steerAngleRad = 0
        wheels[3].steerAngleRad = 0

        // 3. Engine RPM, Forced Induction & Fuel / Thermal Simulation
        let throttle = (engineRunning && !engineStalled && fuelLiters > 0.01) ? max(0, min(1, controls.throttle)) : 0
        let maxRPM = spec.manifest.engine.maxRPM + spec.effectiveRedlineBonusRPM
        let redlineRPM = spec.manifest.engine.redlineRPM + spec.effectiveRedlineBonusRPM
        let idleRPM = spec.manifest.engine.idleRPM
        let isEV = spec.manifest.engine.induction == .electricMotor

        // Boost spool & blow-off
        var blowOff = false
        if spec.effectiveMaxBoostBar > 0.01 && engineRunning {
            let rpmLoadFactor = min(1.0, max(0.15, engineRPM / max(1000, redlineRPM * 0.72)))
            let targetBoost = throttle * spec.effectiveMaxBoostBar * rpmLoadFactor
            if prevThrottle - throttle > 0.35 && boostBar > 0.45 {
                blowOff = true
            }
            let rate = targetBoost > boostBar ? spec.effectiveSpoolRate : spec.effectiveSpoolRate * 2.2
            boostBar += (targetBoost - boostBar) * min(1.0, rate * dt)
        } else {
            boostBar = 0
        }
        prevThrottle = throttle

        // Gear ratio
        let effectiveGearRatio: Float
        if shiftTimer > 0 || currentGear == 0 {
            effectiveGearRatio = 0
        } else if currentGear == -1 {
            effectiveGearRatio = -spec.manifest.transmission.reverseRatio * spec.effectiveFinalDrive
        } else {
            let idx = min(spec.manifest.transmission.gearRatios.count - 1, max(0, currentGear - 1))
            effectiveGearRatio = spec.manifest.transmission.gearRatios[idx] * spec.effectiveFinalDrive
        }

        // Driven wheel speed -> coupled RPM
        let drivenWheelOmega = averageDrivenWheelOmega()
        let wheelRadius = spec.manifest.tyres.wheelRadiusMeters
        let clutchEngagement: Float
        if settings.transmission == .manualWithClutch {
            clutchEngagement = max(0, min(1, 1.0 - controls.clutch))
        } else {
            // Smooth automatic torque-converter launch clutch at very low speeds
            clutchEngagement = abs(effectiveGearRatio) < 0.01 ? 0 : min(1.0, max(0.22, abs(localForwardSpeed) / 3.5 + throttle * 0.6))
        }

        let coupledRPM = abs(drivenWheelOmega * effectiveGearRatio) * 60.0 / (2.0 * .pi)
        let baseTorque = torqueCurveNm(atRPM: engineRPM)
        let boostFactor: Float = spec.effectiveMaxBoostBar > 0.01 ? (0.86 + 0.14 * (boostBar / max(0.1, spec.effectiveMaxBoostBar)) + 0.10 * (boostBar / max(0.1, spec.effectiveMaxBoostBar))) : 1.0
        let damageFactor = max(0.35, 1.0 - engineDamage * 0.65)
        let heatDerate: Float = engineTempC > spec.manifest.engine.overheatTempCelsius ? 0.62 : 1.0

        // Rev limiter cut
        let revCut: Float = engineRPM >= maxRPM ? 0.0 : 1.0
        let engineDriveTorque = throttle * baseTorque * boostFactor * damageFactor * heatDerate * revCut
        let engineBrakeTorque = (1.0 - throttle) * baseTorque * spec.manifest.engine.engineBrakingFactor * (engineRPM / max(1000, redlineRPM))

        if !engineRunning || fuelLiters <= 0.001 {
            engineRPM = max(0, engineRPM - 2400 * dt)
            if fuelLiters <= 0.001 { engineRunning = false }
        } else if abs(effectiveGearRatio) < 0.01 || clutchEngagement < 0.15 {
            // Free-revving in neutral or clutch pressed
            let idleAssist: Float = engineRPM < idleRPM ? (idleRPM - engineRPM) * 0.45 : 0
            let netFlywheel = (engineDriveTorque + idleAssist - engineBrakeTorque * 0.65) / max(0.08, spec.manifest.engine.flywheelInertiaKgM2)
            engineRPM += (netFlywheel * 60.0 / (2.0 * .pi)) * dt * 0.35
            engineRPM = min(maxRPM, max(isEV ? 0 : idleRPM * 0.92, engineRPM))
        } else {
            // Coupled to drivetrain
            let targetRPM = max(isEV ? 0 : idleRPM * 0.85, coupledRPM + throttle * 420 * (1.0 - clutchEngagement * 0.7))
            engineRPM += (targetRPM - engineRPM) * min(1.0, (10.0 + 18.0 * clutchEngagement) * dt)
            engineRPM = min(maxRPM, engineRPM)

            // Stall check in manual+clutch mode
            if !isEV && settings.transmission == .manualWithClutch && clutchEngagement > 0.75 && engineRPM < idleRPM * 0.48 && abs(localForwardSpeed) < 1.5 {
                engineStalled = true
                engineRunning = false
                engineRPM = 0
            }
        }

        // Engine temperature & fuel consumption
        let heatGen = (throttle * 14.0 + (engineRPM / max(1000, redlineRPM)) * 6.5) * (isEV ? 0.45 : 1.0)
        let cooling = ((engineTempC - 22.0) * (0.08 + speedMps * 0.014)) * (1.0 + Float(spec.upgrades.intercoolerStage) * 0.15)
        engineTempC = min(138, max(20, engineTempC + (heatGen - cooling) * dt * 0.25))

        if engineRunning && !isEV {
            let burnPerSec = (spec.manifest.engine.baseFuelBurnLitersPer100Km / 100_000.0) * max(3.0, speedMps) * (0.35 + throttle * 1.65)
            fuelLiters = max(0, fuelLiters - burnPerSec * dt)
        } else if engineRunning && isEV {
            let burnPerSec = (spec.manifest.engine.baseFuelBurnLitersPer100Km / 100_000.0) * max(1.0, speedMps) * (0.15 + throttle * 1.35)
            fuelLiters = max(0, fuelLiters - burnPerSec * dt)
        }

        // 4. Suspension, Ground Contact & Dynamic Weight Transfer
        let halfWB = dims.wheelbaseMeters * 0.5
        let halfTF = dims.frontTrackMeters * 0.5
        let halfTR = dims.rearTrackMeters * 0.5
        let wheelOffsets: [SIMD2<Float>] = [
            SIMD2<Float>(-halfTF,  halfWB), // FL
            SIMD2<Float>( halfTF,  halfWB), // FR
            SIMD2<Float>(-halfTR, -halfWB), // RL
            SIMD2<Float>( halfTR, -halfWB)  // RR
        ]

        var groundHeights: [Float] = [0, 0, 0, 0]
        var anyKerbOrRough = false

        let totalMass = spec.effectiveMassKg
        let g: Float = 9.81
        let baseWeight = totalMass * g
        let downforceN = 0.5 * 1.225 * spec.effectiveDownforceCl * spec.manifest.aero.frontalAreaM2 * speedMps * speedMps

        // Dynamic longitudinal & lateral weight transfer from previous step accelerations
        let longAccelG = telemetry.longitudinalG
        let latAccelG = telemetry.lateralG
        let longTransferN = (totalMass * longAccelG * g * dims.cogHeightMeters) / max(1.5, dims.wheelbaseMeters)
        let latTransferFrontN = (totalMass * latAccelG * g * dims.cogHeightMeters) / max(1.0, dims.frontTrackMeters) * 0.52
        let latTransferRearN = (totalMass * latAccelG * g * dims.cogHeightMeters) / max(1.0, dims.rearTrackMeters) * 0.48

        for i in 0..<4 {
            let localOff = wheelOffsets[i]
            let worldXZ = SIMD2<Float>(
                position.x + right.x * localOff.x + forward.x * localOff.y,
                position.z + right.z * localOff.x + forward.z * localOff.y
            )
            let sample = world.sampleGround(atXZ: worldXZ, weatherWetness: weatherWetness)
            groundHeights[i] = sample.height
            wheels[i].surface = sample.surface
            if sample.surface == .kerb || sample.surface == .gravel || sample.surface == .dirtOffroad {
                anyKerbOrRough = true
            }
        }

        let avgGroundY = (groundHeights[0] + groundHeights[1] + groundHeights[2] + groundHeights[3]) * 0.25
        let targetChassisY = avgGroundY + spec.effectiveGroundClearanceM + wheelRadius * 0.5
        position.y += (targetChassisY - position.y) * min(1.0, 18.0 * dt)

        // Compute spring/damper & weight per corner
        let frontBaseN = (baseWeight * dims.frontWeightBias + downforceN * 0.42 - longTransferN) * 0.5
        let rearBaseN = (baseWeight * (1.0 - dims.frontWeightBias) + downforceN * 0.58 + longTransferN) * 0.5
        let cornerTargets = [
            max(150, frontBaseN - latTransferFrontN),
            max(150, frontBaseN + latTransferFrontN),
            max(150, rearBaseN - latTransferRearN),
            max(150, rearBaseN + latTransferRearN)
        ]

        // Pitch and roll spring-damper response
        let targetPitch = -(longTransferN / max(1000, spec.effectiveFrontSpringNm + spec.effectiveRearSpringNm)) * 1.85
        let targetRoll = -(latTransferFrontN + latTransferRearN) / max(1000, spec.manifest.suspension.antiRollStiffnessFront + spec.manifest.suspension.antiRollStiffnessRear) * 2.1
        let pitchSpring: Float = (spec.effectiveFrontSpringNm + spec.effectiveRearSpringNm) * 0.0022
        let pitchDamp: Float = (spec.effectiveFrontDamperNsM + spec.effectiveRearDamperNsM) * 0.0028
        pitchRate += (pitchSpring * (targetPitch - pitchRad) - pitchDamp * pitchRate) * dt
        pitchRad = min(0.14, max(-0.14, pitchRad + pitchRate * dt))

        let rollSpring: Float = (spec.manifest.suspension.antiRollStiffnessFront + spec.manifest.suspension.antiRollStiffnessRear) * 0.0045
        let rollDamp: Float = (spec.effectiveFrontDamperNsM + spec.effectiveRearDamperNsM) * 0.0030
        rollRate += (rollSpring * (targetRoll - rollRad) - rollDamp * rollRate) * dt
        rollRad = min(0.18, max(-0.18, rollRad + rollRate * dt))

        for i in 0..<4 {
            wheels[i].previousCompressionM = wheels[i].suspensionCompressionM
            let springK = i < 2 ? spec.effectiveFrontSpringNm : spec.effectiveRearSpringNm
            let targetComp = min(spec.manifest.suspension.maxTravelMeters, max(0.01, cornerTargets[i] / max(5000, springK)))
            wheels[i].suspensionCompressionM += (targetComp - wheels[i].suspensionCompressionM) * min(1.0, 22.0 * dt)
            wheels[i].normalLoadN = cornerTargets[i]
            wheels[i].isGrounded = true
        }

        // 5. Drivetrain Torque Allocation (FWD / RWD / AWD / 4WD + LSD)
        let netCrankTorque = (engineDriveTorque - engineBrakeTorque) * clutchEngagement
        let totalWheelDriveTorque = netCrankTorque * effectiveGearRatio * (1.0 - transmissionDamage * 0.45)

        // Traction control (TCS) limits drive torque if driven wheels spin excessively
        var tcsCut: Float = 1.0
        var tcsActive = false
        if settings.tractionControlEnabled && throttle > 0.25 && speedMps > 2.0 {
            let maxDrivenSlip = maxDrivenLongitudinalSlip()
            if maxDrivenSlip > 0.22 {
                tcsCut = max(0.25, 1.0 - (maxDrivenSlip - 0.22) * 2.2)
                tcsActive = true
            }
        }
        let controlledDriveTorque = totalWheelDriveTorque * tcsCut

        var wheelDriveTorque: [Float] = [0, 0, 0, 0]
        switch spec.manifest.transmission.drivetrain {
        case .fwd:
            distributeAxleTorque(total: controlledDriveTorque, leftIdx: 0, rightIdx: 1, out: &wheelDriveTorque)
        case .rwd:
            distributeAxleTorque(total: controlledDriveTorque, leftIdx: 2, rightIdx: 3, out: &wheelDriveTorque)
        case .awd:
            let frontFrac = spec.manifest.transmission.awdFrontSplit
            distributeAxleTorque(total: controlledDriveTorque * frontFrac, leftIdx: 0, rightIdx: 1, out: &wheelDriveTorque)
            distributeAxleTorque(total: controlledDriveTorque * (1.0 - frontFrac), leftIdx: 2, rightIdx: 3, out: &wheelDriveTorque)
        case .fourWD:
            distributeAxleTorque(total: controlledDriveTorque * 0.5, leftIdx: 0, rightIdx: 1, out: &wheelDriveTorque)
            distributeAxleTorque(total: controlledDriveTorque * 0.5, leftIdx: 2, rightIdx: 3, out: &wheelDriveTorque)
        }

        // 6. Tyre Forces, Braking, ABS, Brake Temp/Fade & Yaw Dynamics
        let brakeInput = max(0, min(1, controls.brake))
        let handbrakeInput = accessories.parkingBrakeOn ? 1.0 : max(0, min(1, controls.handbrake))
        accessories.brakeLightsOn = brakeInput > 0.06 || accessories.parkingBrakeOn
        accessories.reverseLightsOn = currentGear == -1

        var totalForceLocal = SIMD3<Float>(0, 0, 0) // x = right, z = forward
        var totalYawTorque: Float = 0
        var anyABS = false
        var maxSlip: Float = 0
        var peakBrakeTemp: Float = 45

        let wheelInertia: Float = 1.25 // kg*m^2

        for i in 0..<4 {
            let offset = wheelOffsets[i]
            // Velocity of wheel contact patch in chassis frame
            let vxPatch = localRightSpeed + yawRateRadPerSec * offset.y
            let vzPatch = localForwardSpeed - yawRateRadPerSec * offset.x

            let steer = wheels[i].steerAngleRad
            let cs = cos(steer)
            let sn = sin(steer)

            // Rotate patch velocity into wheel frame (forward along wheel, lateral perpendicular)
            let vWheelForward = vzPatch * cs + vxPatch * sn
            let vWheelLateral = vxPatch * cs - vzPatch * sn

            let omega = wheels[i].angularVelocityRadPerSec
            let wheelSurfaceSpeed = omega * wheelRadius
            let denomSpeed = max(abs(vWheelForward), max(abs(wheelSurfaceSpeed), 0.75))
            let longSlip = (wheelSurfaceSpeed - vWheelForward) / denomSpeed
            let latSlipAngle = atan2(vWheelLateral, max(0.8, abs(vWheelForward)))

            wheels[i].longitudinalSlip = longSlip
            wheels[i].lateralSlipAngleRad = latSlipAngle

            // Combined surface & compound & thermal & wear grip
            let surface = wheels[i].surface
            let compoundWetFactor: Float
            if surface == .wetAsphalt || surface == .puddle {
                switch spec.customisation.tyreCompound {
                case .wetRain: compoundWetFactor = 1.22
                case .semiSlickTrack: compoundWetFactor = 0.78
                default: compoundWetFactor = 1.0
                }
            } else {
                compoundWetFactor = 1.0
            }

            // Aquaplaning above 75 km/h (20.8 m/s) in deep puddles
            let hydroplaneFactor: Float = (surface == .puddle && abs(vWheelForward) > 20.8)
                ? max(0.28, 1.0 - (abs(vWheelForward) - 20.8) * 0.032)
                : 1.0

            let wearPenalty = 1.0 - (wheels[i].wearPercent / 100.0) * 0.22
            let tempDelta = abs(wheels[i].temperatureCelsius - spec.manifest.tyres.optimalTempCelsius)
            let tempFactor = max(0.84, 1.0 - tempDelta * 0.0018)
            let muPeak = spec.effectivePeakGrip * surface.baseFrictionMultiplier * compoundWetFactor * hydroplaneFactor * wearPenalty * tempFactor

            // Pacejka-inspired lateral + longitudinal curves
            let normLong = min(1.0, max(-1.0, longSlip / 0.14))
            let muLong = muPeak * sin(1.52 * atan(2.6 * normLong))
            let normLat = min(1.0, max(-1.0, latSlipAngle / 0.19))
            let muLat = -muPeak * sin(1.48 * atan(2.8 * normLat))

            // Friction ellipse coupling
            let fMax = wheels[i].normalLoadN * muPeak
            var fxWheel = wheels[i].normalLoadN * muLong
            var fyWheel = wheels[i].normalLoadN * muLat
            let mag = hypot(fxWheel, fyWheel)
            if mag > fMax && mag > 0.001 {
                let scale = fMax / mag
                fxWheel *= scale
                fyWheel *= scale
            }

            // Rolling resistance
            let fRoll = -copysign(wheels[i].normalLoadN * surface.rollingResistance, vWheelForward) * min(1.0, abs(vWheelForward) / 0.5)
            fxWheel += fRoll

            // Brakes + ABS + Brake Fade
            let isFront = i < 2
            let bias = isFront ? spec.effectiveBrakeFrontBias : (1.0 - spec.effectiveBrakeFrontBias)
            let brakeFade: Float = wheels[i].brakeTempCelsius > 600
                ? max(0.45, 1.0 - (wheels[i].brakeTempCelsius - 600) * 0.0016)
                : 1.0
            var requestedBrakeTorque = brakeInput * spec.effectiveBrakeTorqueNm * bias * brakeFade
            if !isFront && handbrakeInput > 0.05 {
                requestedBrakeTorque += handbrakeInput * spec.manifest.brakes.handbrakeTorqueNm * 0.5
            }

            // ABS pulse modulation
            var absPulsing = false
            if settings.absEnabled && brakeInput > 0.15 && abs(localForwardSpeed) > 2.4 && handbrakeInput < 0.2 {
                if longSlip < -0.17 {
                    absPulsing = true
                    anyABS = true
                    let pulse: Float = (sin(absPulseClock * 62.0) > 0) ? 0.18 : 0.72
                    requestedBrakeTorque *= pulse
                }
            }
            wheels[i].absPulsing = absPulsing

            // Update wheel angular velocity from drive torque, ground reaction, and brake torque
            let groundReactionTorque = fxWheel * wheelRadius
            let brakeSign: Float = abs(omega) > 0.05 ? -copysign(1.0, omega) : 0
            let brakeReactionTorque = brakeSign * requestedBrakeTorque
            let netWheelTorque = wheelDriveTorque[i] - groundReactionTorque + brakeReactionTorque

            let prevOmega = omega
            var nextOmega = omega + (netWheelTorque / wheelInertia) * dt
            if requestedBrakeTorque > 100 && prevOmega * nextOmega < 0 {
                nextOmega = 0
            }
            if abs(vWheelForward) < 0.2 && brakeInput > 0.3 && abs(wheelDriveTorque[i]) < requestedBrakeTorque {
                nextOmega = 0
            }
            wheels[i].angularVelocityRadPerSec = nextOmega
            wheels[i].rotationAngleRad += nextOmega * dt
            wheels[i].isLocked = abs(vWheelForward) > 2.5 && abs(nextOmega) < 0.4

            // Brake & tyre thermal evolution
            let brakeWork = requestedBrakeTorque * abs(omega) * 0.00018
            let brakeCool = (wheels[i].brakeTempCelsius - 25.0) * (0.04 + speedMps * 0.003) * spec.effectiveBrakeCooling
            wheels[i].brakeTempCelsius = min(980, max(20, wheels[i].brakeTempCelsius + (brakeWork - brakeCool) * dt))
            peakBrakeTemp = max(peakBrakeTemp, wheels[i].brakeTempCelsius)

            let slipMag = hypot(longSlip, sin(latSlipAngle))
            maxSlip = max(maxSlip, slipMag)
            let tyreHeat = slipMag * speedMps * 0.45
            let tyreCool = (wheels[i].temperatureCelsius - 25.0) * 0.045
            wheels[i].temperatureCelsius = min(135, max(20, wheels[i].temperatureCelsius + (tyreHeat - tyreCool) * dt))
            wheels[i].wearPercent = min(100, wheels[i].wearPercent + slipMag * speedMps * 0.00008 * dt)

            // Rotate wheel forces back into chassis frame
            let fChassisForward = fxWheel * cs - fyWheel * sn
            let fChassisRight = fxWheel * sn + fyWheel * cs
            totalForceLocal.z += fChassisForward
            totalForceLocal.x += fChassisRight

            // Yaw torque (r x F): z-forward, x-right -> +yaw rotates right (+x forward? Wait: forward=(sin yaw, 0, cos yaw) -> +yaw turns right!)
            // Checking sign: right-front lateral force (+x) creates +yaw?
            // If front wheel steers right (+steer), fChassisRight > 0 at offset.y > 0 (+front) -> turns nose right (+yaw)!
            totalYawTorque += fChassisRight * offset.y - fChassisForward * offset.x
        }

        // 7. Stability Control (ESC) corrective yaw damping
        var escActive = false
        if settings.stabilityControlEnabled && speedMps > 8.0 && handbrakeInput < 0.2 {
            let desiredYawRate = (localForwardSpeed / max(1.8, dims.wheelbaseMeters)) * tan(centerSteerRad)
            let yawError = desiredYawRate - yawRateRadPerSec
            if abs(yawError) > 0.35 {
                escActive = true
                totalYawTorque += yawError * totalMass * 1.45
            }
        }

        // 8. Aerodynamic Drag & Slope Gravity
        let aeroDrag = -0.5 * 1.225 * spec.effectiveDragCd * spec.manifest.aero.frontalAreaM2 * speedMps * velocity
        let centerSample = world.sampleGround(atXZ: SIMD2<Float>(position.x, position.z), weatherWetness: weatherWetness)
        let gravitySlopeForce = SIMD3<Float>(centerSample.normal.x, 0, centerSample.normal.z) * (-totalMass * g * 0.75)

        let worldForce = forward * totalForceLocal.z + right * totalForceLocal.x + aeroDrag + gravitySlopeForce
        let linearAccel = worldForce / totalMass

        let prevLocalForward = localForwardSpeed
        let prevLocalRight = localRightSpeed
        velocity += linearAccel * dt

        // Low-speed static rest damping so parked car doesn't creep
        if throttle < 0.02 && (brakeInput > 0.1 || handbrakeInput > 0.1) && speedMps < 0.35 {
            velocity *= max(0, 1.0 - 15.0 * dt)
            yawRateRadPerSec *= max(0, 1.0 - 15.0 * dt)
        }

        // Integrate yaw
        let yawInertia = totalMass * (dims.lengthMeters * dims.lengthMeters + dims.widthMeters * dims.widthMeters) / 11.5
        yawRateRadPerSec += (totalYawTorque / max(500, yawInertia)) * dt
        yawRateRadPerSec *= max(0, 1.0 - 0.35 * dt) // aerodynamic yaw damping
        yawRad += yawRateRadPerSec * dt

        // Integrate XZ position & check wall collisions
        position.x += velocity.x * dt
        position.z += velocity.z * dt

        let collisionImpulse = world.resolveWallCollisions(
            position: &position,
            velocity: &velocity,
            halfExtents: SIMD2<Float>(dims.widthMeters * 0.5, dims.lengthMeters * 0.5),
            yaw: yawRad
        )
        if collisionImpulse > 1.0 {
            let severity = min(0.35, collisionImpulse * 0.015)
            bodyDamage = min(1.0, bodyDamage + severity)
            if collisionImpulse > 8.0 {
                engineDamage = min(1.0, engineDamage + severity * 0.45)
                transmissionDamage = min(1.0, transmissionDamage + severity * 0.35)
            }
        }

        // 9. Update Telemetry
        let newForwardSpeed = simd_dot(velocity, forward)
        let newRightSpeed = simd_dot(velocity, right)
        let newSpeed = hypot(newForwardSpeed, newRightSpeed)

        telemetry.speedMps = newSpeed
        telemetry.speedKmh = newSpeed * 3.6
        telemetry.speedMph = newSpeed * 2.23694
        telemetry.engineRPM = engineRPM
        telemetry.engineTempCelsius = engineTempC
        telemetry.engineOverheating = engineTempC > spec.manifest.engine.overheatTempCelsius
        telemetry.boostBar = boostBar
        telemetry.blowOffTriggered = blowOff
        telemetry.currentGear = currentGear
        telemetry.isShifting = shiftTimer > 0
        telemetry.fuelLiters = fuelLiters
        telemetry.fuelCapacityLiters = spec.manifest.engine.fuelTankLiters
        telemetry.engineRunning = engineRunning
        telemetry.engineStalled = engineStalled
        telemetry.absActive = anyABS
        telemetry.tcsActive = tcsActive
        telemetry.escActive = escActive
        telemetry.engineDamage = engineDamage
        telemetry.transmissionDamage = transmissionDamage
        telemetry.bodyDamage = bodyDamage
        telemetry.lastCollisionImpulse = collisionImpulse
        telemetry.pitchRadians = pitchRad
        telemetry.rollRadians = rollRad
        telemetry.yawRadians = yawRad
        telemetry.steeringWheelAngleDeg = steeringWheelAngleDeg
        telemetry.longitudinalG = ((newForwardSpeed - prevLocalForward) / max(0.0001, dt)) / g
        telemetry.lateralG = ((newRightSpeed - prevLocalRight) / max(0.0001, dt)) / g
        telemetry.maxTyreSlip = maxSlip
        telemetry.peakBrakeTempC = peakBrakeTemp
        telemetry.onKerbOrRough = anyKerbOrRough
    }

    private func handleTransmission(
        dt: Float,
        controls: VehicleControlInputs,
        localForwardSpeed: Float,
        settings: SimSettings
    ) {
        if shiftTimer > 0 {
            shiftTimer -= dt
            if shiftTimer <= 0 {
                currentGear = targetGearAfterShift
            }
            return
        }

        if let direct = controls.requestedGear {
            let maxGear = spec.manifest.transmission.gearRatios.count
            let clamped = max(-1, min(maxGear, direct))
            if clamped != currentGear {
                initiateShift(to: clamped)
            }
            return
        }

        let maxGear = spec.manifest.transmission.gearRatios.count
        switch settings.transmission {
        case .manual, .manualWithClutch:
            if controls.requestedShiftUp && currentGear < maxGear {
                if settings.transmission == .manualWithClutch && controls.clutch < 0.35 && engineRunning {
                    transmissionDamage = min(1.0, transmissionDamage + 0.015)
                }
                initiateShift(to: currentGear + 1)
            } else if controls.requestedShiftDown && currentGear > -1 {
                if settings.transmission == .manualWithClutch && controls.clutch < 0.35 && engineRunning {
                    transmissionDamage = min(1.0, transmissionDamage + 0.015)
                }
                initiateShift(to: currentGear - 1)
            }

        case .automatic:
            if controls.requestedShiftUp && currentGear < maxGear {
                initiateShift(to: currentGear + 1)
                return
            }
            if controls.requestedShiftDown && currentGear > -1 {
                initiateShift(to: currentGear - 1)
                return
            }
            // Auto-reverse when stopped and holding brake, or auto-forward when pressing throttle
            if currentGear >= 1 && localForwardSpeed < 0.4 && controls.brake > 0.45 && controls.throttle < 0.05 {
                initiateShift(to: -1)
                return
            }
            if currentGear == -1 && localForwardSpeed > -0.4 && controls.throttle > 0.25 {
                initiateShift(to: 1)
                return
            }
            if currentGear == 0 && controls.throttle > 0.2 {
                initiateShift(to: 1)
                return
            }
            if currentGear >= 1 {
                let redline = spec.manifest.engine.redlineRPM + spec.effectiveRedlineBonusRPM
                let upshiftThreshold = redline * (0.76 + 0.18 * controls.throttle)
                let downshiftThreshold = max(spec.manifest.engine.idleRPM * 1.55, redline * (0.34 + 0.16 * controls.throttle))
                if engineRPM >= upshiftThreshold && currentGear < maxGear && localForwardSpeed > 3.0 {
                    initiateShift(to: currentGear + 1)
                } else if engineRPM <= downshiftThreshold && currentGear > 1 {
                    initiateShift(to: currentGear - 1)
                }
            }
        }
    }

    private func initiateShift(to gear: Int) {
        targetGearAfterShift = gear
        if abs(gear - currentGear) == 0 { return }
        // Instant shift into/out of neutral; mechanical shift duration otherwise
        if gear == 0 {
            currentGear = 0
            shiftTimer = 0
        } else {
            shiftTimer = spec.effectiveShiftDuration
        }
    }

    private func averageDrivenWheelOmega() -> Float {
        switch spec.manifest.transmission.drivetrain {
        case .fwd:
            return (wheels[0].angularVelocityRadPerSec + wheels[1].angularVelocityRadPerSec) * 0.5
        case .rwd:
            return (wheels[2].angularVelocityRadPerSec + wheels[3].angularVelocityRadPerSec) * 0.5
        case .awd, .fourWD:
            return (wheels[0].angularVelocityRadPerSec + wheels[1].angularVelocityRadPerSec +
                    wheels[2].angularVelocityRadPerSec + wheels[3].angularVelocityRadPerSec) * 0.25
        }
    }

    private func maxDrivenLongitudinalSlip() -> Float {
        switch spec.manifest.transmission.drivetrain {
        case .fwd:
            return max(abs(wheels[0].longitudinalSlip), abs(wheels[1].longitudinalSlip))
        case .rwd:
            return max(abs(wheels[2].longitudinalSlip), abs(wheels[3].longitudinalSlip))
        case .awd, .fourWD:
            return max(
                max(abs(wheels[0].longitudinalSlip), abs(wheels[1].longitudinalSlip)),
                max(abs(wheels[2].longitudinalSlip), abs(wheels[3].longitudinalSlip))
            )
        }
    }

    private func distributeAxleTorque(total: Float, leftIdx: Int, rightIdx: Int, out: inout [Float]) {
        let lsd = spec.effectiveLSDLock
        let wL = wheels[leftIdx].angularVelocityRadPerSec
        let wR = wheels[rightIdx].angularVelocityRadPerSec
        let diff = wL - wR
        let bias = max(-0.45, min(0.45, diff * 0.08 * lsd))
        out[leftIdx] += total * (0.5 - bias)
        out[rightIdx] += total * (0.5 + bias)
    }
}

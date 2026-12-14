import Foundation
import simd
import DriveSimCore
import DriveSimVehicles

public enum FFBEventType: Equatable, Sendable {
    case none
    case roadTexture
    case kerbRumble
    case understeerSlip
    case highSpeedInstability
    case collisionImpact
}

public struct FFBFeedback: Equatable, Sendable {
    public var intensity: Float       // 0.0 ... 1.0
    public var frequencyHz: Float     // 15 ... 160
    public var wheelVibrationOffsetDeg: Float
    public var eventType: FFBEventType

    public static let zero = FFBFeedback(intensity: 0, frequencyHz: 0, wheelVibrationOffsetDeg: 0, eventType: .none)
}

/// High-precision continuous steering wheel controller supporting:
/// - Touch/mouse circular wheel grabbing with unwrapped multi-turn angles (no 180-deg flip)
/// - Natural velocity-damped return-to-center proportional to vehicle speed (caster trail)
/// - Speed-sensitive road-wheel gain, deadzone, steering assist, and FFB telemetry
public struct SteeringController: Sendable {
    public private(set) var wheelAngleDegrees: Float = 0.0 // e.g. -450 ... +450
    public private(set) var wheelAngularVelocityDegPerSec: Float = 0.0
    public private(set) var normalizedOutput: Float = 0.0  // -1 (left) ... +1 (right)
    public private(set) var ffb: FFBFeedback = .zero

    public private(set) var isGrabbingWheel: Bool = false
    private var lastTouchAngleRad: Float = 0.0
    private var filteredWheelAngleDeg: Float = 0.0
    private var vibrationPhase: Float = 0.0

    public init() {}

    public mutating func reset() {
        wheelAngleDegrees = 0
        wheelAngularVelocityDegPerSec = 0
        normalizedOutput = 0
        isGrabbingWheel = false
        filteredWheelAngleDeg = 0
        ffb = .zero
    }

    public func maxWheelLockDegrees(for spec: SteeringSpec) -> Float {
        // Real passenger & sports cars range ~420 to 540 deg each direction (840-1080 lock-to-lock)
        let raw = spec.maxWheelSteerAngleDegrees * spec.steeringRatio
        return min(540.0, max(320.0, raw))
    }

    // MARK: - Circular Touch / Mouse Wheel Grab
    public mutating func beginWheelGrab(dxFromCenter: Float, dyFromCenter: Float) {
        let radius = hypot(dxFromCenter, dyFromCenter)
        guard radius > 6.0 else { return }
        isGrabbingWheel = true
        lastTouchAngleRad = atan2(dyFromCenter, dxFromCenter)
    }

    public mutating func updateWheelGrab(
        dxFromCenter: Float,
        dyFromCenter: Float,
        spec: SteeringSpec,
        sensitivity: Float,
        dt: Float
    ) {
        let radius = hypot(dxFromCenter, dyFromCenter)
        guard radius > 8.0 else { return }
        if !isGrabbingWheel {
            beginWheelGrab(dxFromCenter: dxFromCenter, dyFromCenter: dyFromCenter)
            return
        }

        let currentAngle = atan2(dyFromCenter, dxFromCenter)
        var delta = currentAngle - lastTouchAngleRad
        // Unwrap across -pi / +pi boundary for seamless multi-turn circular dragging
        while delta > .pi { delta -= 2.0 * .pi }
        while delta < -.pi { delta += 2.0 * .pi }
        lastTouchAngleRad = currentAngle

        // Screen coords: clockwise drag increases right-turn wheel angle
        let deltaDeg = -(delta * 180.0 / .pi) * max(0.35, min(2.2, sensitivity))
        let maxLock = maxWheelLockDegrees(for: spec)
        let prev = wheelAngleDegrees
        wheelAngleDegrees = min(maxLock, max(-maxLock, wheelAngleDegrees + deltaDeg))
        if dt > 0.0001 {
            wheelAngularVelocityDegPerSec = (wheelAngleDegrees - prev) / dt
        }
    }

    public mutating func endWheelGrab() {
        isGrabbingWheel = false
    }

    // MARK: - Continuous Frame Update (Keyboard / Buttons / Gyro / Return-to-Center / FFB)
    public mutating func step(
        dt: Float,
        mode: SteeringControlMode,
        digitalLeft: Bool,
        digitalRight: Bool,
        analogAxis: Float,          // -1...+1 (controller stick or gyro)
        vehicleSpeedMps: Float,
        frontSlipRatio: Float,      // 0...1+
        rearSlipAngleRad: Float,
        onKerbOrRough: Bool,
        collisionImpulse: Float,
        spec: SteeringSpec,
        settings: SimSettings
    ) {
        let maxLock = maxWheelLockDegrees(for: spec)
        let absSpeed = abs(vehicleSpeedMps)

        switch mode {
        case .virtualWheel:
            if !isGrabbingWheel {
                applyReturnToCenter(dt: dt, absSpeed: absSpeed, maxLock: maxLock, strength: settings.returnToCenterStrength)
            }
        case .gyroscopeTilt:
            let dead = settings.steeringDeadzone
            let mag = abs(analogAxis)
            let shaped: Float
            if mag <= dead {
                shaped = 0
            } else {
                let norm = (mag - dead) / max(0.01, 1.0 - dead)
                shaped = copysign(pow(norm, 1.25), analogAxis)
            }
            let targetDeg = min(maxLock, max(-maxLock, shaped * maxLock * settings.steeringSensitivity))
            let rate: Float = 14.0
            let prev = wheelAngleDegrees
            wheelAngleDegrees += (targetDeg - wheelAngleDegrees) * min(1.0, rate * dt)
            wheelAngularVelocityDegPerSec = (wheelAngleDegrees - prev) / max(0.0001, dt)

        case .gameController:
            let dead = settings.steeringDeadzone
            let mag = abs(analogAxis)
            let shaped: Float = mag <= dead ? 0 : copysign(pow((mag - dead) / max(0.01, 1.0 - dead), 1.35), analogAxis)
            let speedGain = 1.0 / (1.0 + absSpeed * 0.028 * spec.speedSensitivity)
            let targetDeg = min(maxLock, max(-maxLock, shaped * maxLock * speedGain * settings.steeringSensitivity))
            let prev = wheelAngleDegrees
            wheelAngleDegrees += (targetDeg - wheelAngleDegrees) * min(1.0, 12.0 * dt)
            wheelAngularVelocityDegPerSec = (wheelAngleDegrees - prev) / max(0.0001, dt)

        case .keyboardMouse, .touchButtons:
            let inputDir: Float = (digitalRight ? 1.0 : 0.0) - (digitalLeft ? 1.0 : 0.0)
            if abs(inputDir) > 0.01 {
                // Progressive turn-in: faster initially, smoother near high speed
                let speedDamp = 1.0 / (1.0 + absSpeed * 0.032 * spec.speedSensitivity)
                let turnRateDegPerSec = (480.0 * settings.steeringSensitivity) * (0.45 + 0.55 * speedDamp)
                let effectiveMax = maxLock * (0.38 + 0.62 * speedDamp)
                let prev = wheelAngleDegrees
                wheelAngleDegrees = min(effectiveMax, max(-effectiveMax, wheelAngleDegrees + inputDir * turnRateDegPerSec * dt))
                wheelAngularVelocityDegPerSec = (wheelAngleDegrees - prev) / max(0.0001, dt)
            } else if !isGrabbingWheel {
                applyReturnToCenter(dt: dt, absSpeed: absSpeed, maxLock: maxLock, strength: settings.returnToCenterStrength * 1.45)
            }
        }

        // Smooth interpolation to eliminate micro-jitter
        let smoothAlpha = min(1.0, dt * 38.0)
        filteredWheelAngleDeg += (wheelAngleDegrees - filteredWheelAngleDeg) * smoothAlpha

        // Optional gentle steering assist counter-steer on oversteer
        var assistedAngle = filteredWheelAngleDeg
        if settings.steeringAssist > 0.01 && absSpeed > 5.0 && abs(rearSlipAngleRad) > 0.09 {
            let counterDeg = max(-160, min(160, rearSlipAngleRad * 180.0 / .pi * 3.8 * settings.steeringAssist))
            assistedAngle = min(maxLock, max(-maxLock, assistedAngle - counterDeg))
        }

        let rawNorm = assistedAngle / maxLock
        let dead = settings.steeringDeadzone
        if abs(rawNorm) <= dead {
            normalizedOutput = 0
        } else {
            let scaled = (abs(rawNorm) - dead) / max(0.01, 1.0 - dead)
            normalizedOutput = copysign(min(1.0, scaled), rawNorm)
        }

        // Force-feedback & road surface sensation synthesis
        updateFFB(
            dt: dt,
            absSpeed: absSpeed,
            frontSlipRatio: frontSlipRatio,
            onKerbOrRough: onKerbOrRough,
            collisionImpulse: collisionImpulse
        )
    }

    private mutating func applyReturnToCenter(dt: Float, absSpeed: Float, maxLock: Float, strength: Float) {
        // Real caster self-aligning torque rises with speed and stays gentle near standstill
        let speedFactor = min(1.0, absSpeed / 8.0)
        let springK: Float = (2.2 + 24.0 * speedFactor) * strength
        let damping: Float = 2.0 * sqrt(max(1.0, springK)) * 1.04
        let accel = -springK * wheelAngleDegrees - damping * wheelAngularVelocityDegPerSec
        wheelAngularVelocityDegPerSec += accel * dt
        wheelAngleDegrees += wheelAngularVelocityDegPerSec * dt
        if abs(wheelAngleDegrees) < 0.35 && abs(wheelAngularVelocityDegPerSec) < 3.0 {
            wheelAngleDegrees = 0
            wheelAngularVelocityDegPerSec = 0
        }
        wheelAngleDegrees = min(maxLock, max(-maxLock, wheelAngleDegrees))
    }

    private mutating func updateFFB(
        dt: Float,
        absSpeed: Float,
        frontSlipRatio: Float,
        onKerbOrRough: Bool,
        collisionImpulse: Float
    ) {
        vibrationPhase += dt
        if collisionImpulse > 0.5 {
            let intensity = min(1.0, collisionImpulse / 12.0)
            ffb = FFBFeedback(
                intensity: intensity,
                frequencyHz: 45,
                wheelVibrationOffsetDeg: sin(vibrationPhase * 90) * intensity * 9.0,
                eventType: .collisionImpact
            )
            return
        }
        if onKerbOrRough && absSpeed > 2.5 {
            let intensity = min(0.85, 0.25 + absSpeed * 0.018)
            ffb = FFBFeedback(
                intensity: intensity,
                frequencyHz: 32 + absSpeed * 1.1,
                wheelVibrationOffsetDeg: sin(vibrationPhase * 75) * intensity * 4.5,
                eventType: .kerbRumble
            )
            return
        }
        if frontSlipRatio > 0.28 && absSpeed > 6.0 {
            let intensity = min(0.70, (frontSlipRatio - 0.28) * 1.1)
            ffb = FFBFeedback(
                intensity: intensity,
                frequencyHz: 65,
                wheelVibrationOffsetDeg: sin(vibrationPhase * 110) * intensity * 2.5,
                eventType: .understeerSlip
            )
            return
        }
        if absSpeed > 42.0 { // >150 km/h subtle chassis & aero shimmer
            let intensity = min(0.28, (absSpeed - 42.0) * 0.01)
            ffb = FFBFeedback(
                intensity: intensity,
                frequencyHz: 95,
                wheelVibrationOffsetDeg: sin(vibrationPhase * 130) * intensity * 1.4,
                eventType: .highSpeedInstability
            )
            return
        }
        if absSpeed > 3.0 {
            let roadI = min(0.14, absSpeed * 0.003)
            ffb = FFBFeedback(
                intensity: roadI,
                frequencyHz: 24,
                wheelVibrationOffsetDeg: sin(vibrationPhase * 42) * roadI * 1.0,
                eventType: .roadTexture
            )
            return
        }
        ffb = .zero
    }
}

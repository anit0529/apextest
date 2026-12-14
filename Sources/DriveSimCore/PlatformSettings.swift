import Foundation
#if os(iOS)
import UIKit
#endif

public enum DeviceClass: String, Codable, CaseIterable, Sendable {
    case iPhone
    case iPad
    case macAppleSilicon
    case macIntel

    public static var current: DeviceClass {
        #if os(iOS)
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
            }
        }
        return .iPhone
        #elseif arch(arm64)
        return .macAppleSilicon
        #else
        return .macIntel
        #endif
    }
}

public enum DeviceHealth {
    public static var thermalLevel: Int {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return 0
        case .fair: return 1
        case .serious: return 2
        case .critical: return 3
        @unknown default: return 0
        }
    }

    public static var isLowPowerMode: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }
}

public enum GraphicsQualityPreset: String, Codable, CaseIterable, Sendable {
    case batterySaver
    case balanced
    case high
    case ultra
}

public enum TargetFrameRate: Int, Codable, CaseIterable, Sendable {
    case fps30 = 30
    case fps60 = 60
    case fps120 = 120
}

public enum SteeringControlMode: String, Codable, CaseIterable, Sendable {
    case virtualWheel
    case gyroscopeTilt
    case touchButtons
    case keyboardMouse
    case gameController
}

public enum TransmissionPreference: String, Codable, CaseIterable, Sendable {
    case automatic
    case manual
    case manualWithClutch
}

public enum HUDLayoutPreset: String, Codable, CaseIterable, Sendable {
    case standard
    case compactMobile
    case tabletWide
    case minimalistCockpit
}

public struct QualityProfile: Codable, Equatable, Sendable {
    public var preset: GraphicsQualityPreset
    public var renderScale: Float
    public var shadowMapSize: Int
    public var dynamicShadows: Bool
    public var mirrorReflections: Bool
    public var mirrorRefreshHz: Int
    public var trafficDensity: Float
    public var weatherParticles: Bool
    public var drawDistanceMeters: Float
    public var antialiasingSamples: Int

    public static func profile(for preset: GraphicsQualityPreset, device: DeviceClass) -> QualityProfile {
        switch (preset, device) {
        case (.batterySaver, _):
            return QualityProfile(
                preset: .batterySaver, renderScale: 0.70, shadowMapSize: 512,
                dynamicShadows: false, mirrorReflections: false, mirrorRefreshHz: 15,
                trafficDensity: 0.30, weatherParticles: false, drawDistanceMeters: 380,
                antialiasingSamples: 1
            )
        case (.balanced, .macIntel), (.balanced, .iPhone):
            return QualityProfile(
                preset: .balanced, renderScale: 0.85, shadowMapSize: 1024,
                dynamicShadows: true, mirrorReflections: true, mirrorRefreshHz: 20,
                trafficDensity: 0.55, weatherParticles: true, drawDistanceMeters: 550,
                antialiasingSamples: 2
            )
        case (.balanced, _):
            return QualityProfile(
                preset: .balanced, renderScale: 1.0, shadowMapSize: 1024,
                dynamicShadows: true, mirrorReflections: true, mirrorRefreshHz: 30,
                trafficDensity: 0.70, weatherParticles: true, drawDistanceMeters: 650,
                antialiasingSamples: 2
            )
        case (.high, .macIntel):
            return QualityProfile(
                preset: .high, renderScale: 1.0, shadowMapSize: 1536,
                dynamicShadows: true, mirrorReflections: true, mirrorRefreshHz: 30,
                trafficDensity: 0.75, weatherParticles: true, drawDistanceMeters: 750,
                antialiasingSamples: 2
            )
        case (.high, _):
            return QualityProfile(
                preset: .high, renderScale: 1.0, shadowMapSize: 2048,
                dynamicShadows: true, mirrorReflections: true, mirrorRefreshHz: 30,
                trafficDensity: 0.85, weatherParticles: true, drawDistanceMeters: 900,
                antialiasingSamples: 4
            )
        case (.ultra, _):
            return QualityProfile(
                preset: .ultra, renderScale: 1.0, shadowMapSize: 2048,
                dynamicShadows: true, mirrorReflections: true, mirrorRefreshHz: 60,
                trafficDensity: 1.0, weatherParticles: true, drawDistanceMeters: 1200,
                antialiasingSamples: 4
            )
        }
    }

    public func thermallyScaled(thermalLevel: Int) -> QualityProfile {
        guard thermalLevel >= 2 else { return self }
        var copy = self
        copy.renderScale = max(0.65, copy.renderScale - 0.15)
        copy.weatherParticles = false
        copy.mirrorRefreshHz = 15
        copy.trafficDensity = min(copy.trafficDensity, 0.35)
        if thermalLevel >= 3 {
            copy.dynamicShadows = false
            copy.mirrorReflections = false
        }
        return copy
    }
}

public struct SimSettings: Codable, Equatable, Sendable {
    public var steeringMode: SteeringControlMode
    public var steeringSensitivity: Float       // 0.3 ... 2.0
    public var steeringDeadzone: Float          // 0.0 ... 0.15
    public var steeringAssist: Float            // 0.0 ... 1.0
    public var returnToCenterStrength: Float    // 0.3 ... 1.5
    public var gyroMaxTiltDegrees: Float        // 20 ... 65
    public var absEnabled: Bool
    public var tractionControlEnabled: Bool
    public var stabilityControlEnabled: Bool
    public var transmission: TransmissionPreference
    public var cameraSensitivity: Float
    public var cockpitFOV: Float                // 55 ... 95
    public var graphicsPreset: GraphicsQualityPreset
    public var targetFPS: TargetFrameRate
    public var masterVolume: Float
    public var engineVolume: Float
    public var effectsVolume: Float
    public var hapticsEnabled: Bool
    public var hudLayout: HUDLayoutPreset
    public var unitMetricKmh: Bool
    public var trafficDensity: Float            // 0.0 ... 1.0
    public var languageCode: String
    public var keyBindings: KeyBindings

    public init(
        steeringMode: SteeringControlMode = {
            #if os(iOS)
            return .virtualWheel
            #else
            return .keyboardMouse
            #endif
        }(),
        steeringSensitivity: Float = 1.0,
        steeringDeadzone: Float = 0.02,
        steeringAssist: Float = 0.25,
        returnToCenterStrength: Float = 1.0,
        gyroMaxTiltDegrees: Float = 40.0,
        absEnabled: Bool = true,
        tractionControlEnabled: Bool = true,
        stabilityControlEnabled: Bool = true,
        transmission: TransmissionPreference = .automatic,
        cameraSensitivity: Float = 1.0,
        cockpitFOV: Float = 72.0,
        graphicsPreset: GraphicsQualityPreset = .balanced,
        targetFPS: TargetFrameRate = .fps60,
        masterVolume: Float = 0.85,
        engineVolume: Float = 0.9,
        effectsVolume: Float = 0.85,
        hapticsEnabled: Bool = true,
        hudLayout: HUDLayoutPreset = {
            #if os(iOS)
            return .compactMobile
            #else
            return .standard
            #endif
        }(),
        unitMetricKmh: Bool = true,
        trafficDensity: Float = 0.6,
        languageCode: String = "en",
        keyBindings: KeyBindings = .default
    ) {
        self.steeringMode = steeringMode
        self.steeringSensitivity = steeringSensitivity
        self.steeringDeadzone = steeringDeadzone
        self.steeringAssist = steeringAssist
        self.returnToCenterStrength = returnToCenterStrength
        self.gyroMaxTiltDegrees = gyroMaxTiltDegrees
        self.absEnabled = absEnabled
        self.tractionControlEnabled = tractionControlEnabled
        self.stabilityControlEnabled = stabilityControlEnabled
        self.transmission = transmission
        self.cameraSensitivity = cameraSensitivity
        self.cockpitFOV = cockpitFOV
        self.graphicsPreset = graphicsPreset
        self.targetFPS = targetFPS
        self.masterVolume = masterVolume
        self.engineVolume = engineVolume
        self.effectsVolume = effectsVolume
        self.hapticsEnabled = hapticsEnabled
        self.hudLayout = hudLayout
        self.unitMetricKmh = unitMetricKmh
        self.trafficDensity = trafficDensity
        self.languageCode = languageCode
        self.keyBindings = keyBindings
    }
}

public struct KeyBindings: Codable, Equatable, Sendable {
    public var throttle: String
    public var brake: String
    public var steerLeft: String
    public var steerRight: String
    public var handbrake: String
    public var shiftUp: String
    public var shiftDown: String
    public var clutch: String
    public var ignition: String
    public var headlights: String
    public var highBeams: String
    public var leftIndicator: String
    public var rightIndicator: String
    public var hazards: String
    public var wipers: String
    public var horn: String
    public var cameraCycle: String
    public var seatbelt: String

    public static let `default` = KeyBindings(
        throttle: "W",
        brake: "S",
        steerLeft: "A",
        steerRight: "D",
        handbrake: "Space",
        shiftUp: "E",
        shiftDown: "Q",
        clutch: "C",
        ignition: "I",
        headlights: "L",
        highBeams: "K",
        leftIndicator: "[",
        rightIndicator: "]",
        hazards: "H",
        wipers: "P",
        horn: "G",
        cameraCycle: "V",
        seatbelt: "B"
    )
}

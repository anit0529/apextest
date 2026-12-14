import Foundation
import DriveSimCore

public enum VehicleCategory: String, Codable, CaseIterable, Sendable {
    case hatchback = "Hatchbacks"
    case sedan = "Sedans"
    case sportsSedan = "Sports Sedans"
    case coupe = "Coupes"
    case supercar = "Supercars"
    case hypercar = "Hypercars"
    case suv = "SUVs"
    case luxurySUV = "Luxury SUVs"
    case offRoad = "Off-Road Vehicles"
    case pickupTruck = "Pickup Trucks"
    case muscleCar = "Muscle Cars"
    case electric = "Electric Vehicles"
    case classic = "Classic Cars"
    case performance = "Performance Cars"
    case trackFocused = "Track-Focused Cars"
}

public enum DrivetrainType: String, Codable, CaseIterable, Sendable {
    case fwd = "FWD"
    case rwd = "RWD"
    case awd = "AWD"
    case fourWD = "4WD"
}

public enum ForcedInductionType: String, Codable, CaseIterable, Sendable {
    case naturallyAspirated = "Naturally Aspirated"
    case turbocharged = "Turbocharged"
    case twinTurbo = "Twin-Turbo"
    case supercharged = "Supercharged"
    case electricMotor = "Electric"
}

public struct TorquePoint: Codable, Equatable, Sendable {
    public var rpm: Float
    public var torqueNm: Float

    public init(rpm: Float, torqueNm: Float) {
        self.rpm = rpm
        self.torqueNm = torqueNm
    }
}

public struct EngineSpec: Codable, Equatable, Sendable {
    public var configurationName: String // e.g. "2.0L Turbo I4", "5.2L V10"
    public var cylinderCount: Int
    public var displacementLiters: Float
    public var induction: ForcedInductionType
    public var idleRPM: Float
    public var redlineRPM: Float
    public var maxRPM: Float
    public var engineBrakingFactor: Float // 0.15 ... 0.65
    public var flywheelInertiaKgM2: Float // 0.12 ... 0.45
    public var maxBoostBar: Float         // 0.0 for NA/EV, 0.5...2.2 for FI
    public var turboSpoolRate: Float      // 1.0 ... 6.0 (lag responsiveness)
    public var optimalTempCelsius: Float  // ~90
    public var overheatTempCelsius: Float // ~118
    public var fuelTankLiters: Float
    public var baseFuelBurnLitersPer100Km: Float
    public var torqueCurve: [TorquePoint]

    public init(
        configurationName: String,
        cylinderCount: Int,
        displacementLiters: Float,
        induction: ForcedInductionType,
        idleRPM: Float,
        redlineRPM: Float,
        maxRPM: Float,
        engineBrakingFactor: Float,
        flywheelInertiaKgM2: Float,
        maxBoostBar: Float,
        turboSpoolRate: Float,
        optimalTempCelsius: Float = 90,
        overheatTempCelsius: Float = 118,
        fuelTankLiters: Float = 55,
        baseFuelBurnLitersPer100Km: Float = 8.5,
        torqueCurve: [TorquePoint]
    ) {
        self.configurationName = configurationName
        self.cylinderCount = cylinderCount
        self.displacementLiters = displacementLiters
        self.induction = induction
        self.idleRPM = idleRPM
        self.redlineRPM = redlineRPM
        self.maxRPM = maxRPM
        self.engineBrakingFactor = engineBrakingFactor
        self.flywheelInertiaKgM2 = flywheelInertiaKgM2
        self.maxBoostBar = maxBoostBar
        self.turboSpoolRate = turboSpoolRate
        self.optimalTempCelsius = optimalTempCelsius
        self.overheatTempCelsius = overheatTempCelsius
        self.fuelTankLiters = fuelTankLiters
        self.baseFuelBurnLitersPer100Km = baseFuelBurnLitersPer100Km
        self.torqueCurve = torqueCurve
    }
}

public struct TransmissionSpec: Codable, Equatable, Sendable {
    public var gearRatios: [Float] // Forward gears 1..N
    public var reverseRatio: Float // Positive magnitude e.g. 3.45
    public var finalDriveRatio: Float
    public var shiftDurationSeconds: Float
    public var hasPaddleShifters: Bool
    public var drivetrain: DrivetrainType
    public var awdFrontSplit: Float // 0.0 (RWD) ... 1.0 (FWD), e.g. 0.35 for AWD
    public var lsdLockingFactor: Float // 0.0 (open) ... 0.85 (race LSD)

    public init(
        gearRatios: [Float],
        reverseRatio: Float,
        finalDriveRatio: Float,
        shiftDurationSeconds: Float,
        hasPaddleShifters: Bool,
        drivetrain: DrivetrainType,
        awdFrontSplit: Float,
        lsdLockingFactor: Float
    ) {
        self.gearRatios = gearRatios
        self.reverseRatio = reverseRatio
        self.finalDriveRatio = finalDriveRatio
        self.shiftDurationSeconds = shiftDurationSeconds
        self.hasPaddleShifters = hasPaddleShifters
        self.drivetrain = drivetrain
        self.awdFrontSplit = awdFrontSplit
        self.lsdLockingFactor = lsdLockingFactor
    }
}

public struct SuspensionSpec: Codable, Equatable, Sendable {
    public var frontSpringStiffnessNm: Float // e.g. 28000 ... 95000
    public var rearSpringStiffnessNm: Float
    public var frontDamperNsM: Float         // e.g. 2200 ... 6500
    public var rearDamperNsM: Float
    public var antiRollStiffnessFront: Float // e.g. 6000 ... 28000
    public var antiRollStiffnessRear: Float
    public var restLengthMeters: Float       // 0.20 ... 0.42
    public var maxTravelMeters: Float        // 0.10 ... 0.28
    public var groundClearanceMeters: Float  // 0.09 ... 0.28

    public init(
        frontSpringStiffnessNm: Float,
        rearSpringStiffnessNm: Float,
        frontDamperNsM: Float,
        rearDamperNsM: Float,
        antiRollStiffnessFront: Float,
        antiRollStiffnessRear: Float,
        restLengthMeters: Float,
        maxTravelMeters: Float,
        groundClearanceMeters: Float
    ) {
        self.frontSpringStiffnessNm = frontSpringStiffnessNm
        self.rearSpringStiffnessNm = rearSpringStiffnessNm
        self.frontDamperNsM = frontDamperNsM
        self.rearDamperNsM = rearDamperNsM
        self.antiRollStiffnessFront = antiRollStiffnessFront
        self.antiRollStiffnessRear = antiRollStiffnessRear
        self.restLengthMeters = restLengthMeters
        self.maxTravelMeters = maxTravelMeters
        self.groundClearanceMeters = groundClearanceMeters
    }
}

public struct TyreSpec: Codable, Equatable, Sendable {
    public var wheelRadiusMeters: Float
    public var tyreWidthMeters: Float
    public var defaultCompound: TyreCompoundType
    public var peakGripCoefficient: Float // ~0.90 economy .. 1.38 semi-slick
    public var optimalTempCelsius: Float  // ~75

    public init(
        wheelRadiusMeters: Float,
        tyreWidthMeters: Float,
        defaultCompound: TyreCompoundType,
        peakGripCoefficient: Float,
        optimalTempCelsius: Float = 75
    ) {
        self.wheelRadiusMeters = wheelRadiusMeters
        self.tyreWidthMeters = tyreWidthMeters
        self.defaultCompound = defaultCompound
        self.peakGripCoefficient = peakGripCoefficient
        self.optimalTempCelsius = optimalTempCelsius
    }
}

public struct BrakeSpec: Codable, Equatable, Sendable {
    public var maxBrakeTorqueNm: Float // 3500 ... 11000
    public var defaultFrontBias: Float // 0.55 ... 0.72
    public var coolingRate: Float      // 0.3 ... 1.2
    public var handbrakeTorqueNm: Float

    public init(
        maxBrakeTorqueNm: Float,
        defaultFrontBias: Float = 0.63,
        coolingRate: Float = 0.65,
        handbrakeTorqueNm: Float = 4200
    ) {
        self.maxBrakeTorqueNm = maxBrakeTorqueNm
        self.defaultFrontBias = defaultFrontBias
        self.coolingRate = coolingRate
        self.handbrakeTorqueNm = handbrakeTorqueNm
    }
}

public struct AeroSpec: Codable, Equatable, Sendable {
    public var dragCoefficientCd: Float // 0.22 ... 0.44
    public var frontalAreaM2: Float     // 1.85 ... 3.10
    public var downforceCoefficientCl: Float // 0.0 ... 1.6

    public init(dragCoefficientCd: Float, frontalAreaM2: Float, downforceCoefficientCl: Float) {
        self.dragCoefficientCd = dragCoefficientCd
        self.frontalAreaM2 = frontalAreaM2
        self.downforceCoefficientCl = downforceCoefficientCl
    }
}

public struct DimensionsSpec: Codable, Equatable, Sendable {
    public var massKg: Float
    public var lengthMeters: Float
    public var widthMeters: Float
    public var heightMeters: Float
    public var wheelbaseMeters: Float
    public var frontTrackMeters: Float
    public var rearTrackMeters: Float
    public var cogHeightMeters: Float       // 0.36 ... 0.78
    public var frontWeightBias: Float       // 0.40 ... 0.63

    public init(
        massKg: Float,
        lengthMeters: Float,
        widthMeters: Float,
        heightMeters: Float,
        wheelbaseMeters: Float,
        frontTrackMeters: Float,
        rearTrackMeters: Float,
        cogHeightMeters: Float,
        frontWeightBias: Float
    ) {
        self.massKg = massKg
        self.lengthMeters = lengthMeters
        self.widthMeters = widthMeters
        self.heightMeters = heightMeters
        self.wheelbaseMeters = wheelbaseMeters
        self.frontTrackMeters = frontTrackMeters
        self.rearTrackMeters = rearTrackMeters
        self.cogHeightMeters = cogHeightMeters
        self.frontWeightBias = frontWeightBias
    }
}

public struct SteeringSpec: Codable, Equatable, Sendable {
    public var maxWheelSteerAngleDegrees: Float // 28 ... 42 road wheel
    public var steeringRatio: Float             // 11.5 ... 17.5 (wheel lock = maxSteer * ratio)
    public var ackermannFactor: Float           // 0.4 ... 1.0
    public var speedSensitivity: Float          // 0.15 ... 0.65

    public init(
        maxWheelSteerAngleDegrees: Float,
        steeringRatio: Float,
        ackermannFactor: Float = 0.75,
        speedSensitivity: Float = 0.35
    ) {
        self.maxWheelSteerAngleDegrees = maxWheelSteerAngleDegrees
        self.steeringRatio = steeringRatio
        self.ackermannFactor = ackermannFactor
        self.speedSensitivity = speedSensitivity
    }
}

public struct AudioProfileSpec: Codable, Equatable, Sendable {
    public var baseNoteHz: Float
    public var harmonicRichness: Float // 0.1 (EV) ... 1.0 (V8/V10)
    public var exhaustDepth: Float     // 0.1 ... 1.0
    public var turboWhineGain: Float   // 0.0 ... 1.0
    public var hasExhaustPops: Bool

    public init(
        baseNoteHz: Float,
        harmonicRichness: Float,
        exhaustDepth: Float,
        turboWhineGain: Float,
        hasExhaustPops: Bool
    ) {
        self.baseNoteHz = baseNoteHz
        self.harmonicRichness = harmonicRichness
        self.exhaustDepth = exhaustDepth
        self.turboWhineGain = turboWhineGain
        self.hasExhaustPops = hasExhaustPops
    }
}

public struct VehicleAssetPaths: Codable, Equatable, Sendable {
    public var exteriorModel: String? // Optional external .usdz/.scn path relative to package
    public var interiorModel: String?
    public var wheelModel: String?
    public var engineAudioSample: String?
    public var diffuseTexture: String?

    public init(
        exteriorModel: String? = nil,
        interiorModel: String? = nil,
        wheelModel: String? = nil,
        engineAudioSample: String? = nil,
        diffuseTexture: String? = nil
    ) {
        self.exteriorModel = exteriorModel
        self.interiorModel = interiorModel
        self.wheelModel = wheelModel
        self.engineAudioSample = engineAudioSample
        self.diffuseTexture = diffuseTexture
    }
}

public struct VehiclePackageManifest: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var manufacturer: String
    public var year: Int
    public var category: VehicleCategory
    public var description: String
    public var priceCredits: Int
    public var defaultPaint: RGBColor
    public var defaultFinish: PaintFinish
    public var engine: EngineSpec
    public var transmission: TransmissionSpec
    public var suspension: SuspensionSpec
    public var tyres: TyreSpec
    public var brakes: BrakeSpec
    public var aero: AeroSpec
    public var dimensions: DimensionsSpec
    public var steering: SteeringSpec
    public var audio: AudioProfileSpec
    public var supportsBodyKits: Bool
    public var supportsForcedInductionUpgrade: Bool
    public var assets: VehicleAssetPaths

    public init(
        id: String,
        name: String,
        manufacturer: String,
        year: Int,
        category: VehicleCategory,
        description: String,
        priceCredits: Int,
        defaultPaint: RGBColor,
        defaultFinish: PaintFinish = .metallic,
        engine: EngineSpec,
        transmission: TransmissionSpec,
        suspension: SuspensionSpec,
        tyres: TyreSpec,
        brakes: BrakeSpec,
        aero: AeroSpec,
        dimensions: DimensionsSpec,
        steering: SteeringSpec,
        audio: AudioProfileSpec,
        supportsBodyKits: Bool = true,
        supportsForcedInductionUpgrade: Bool = true,
        assets: VehicleAssetPaths = VehicleAssetPaths()
    ) {
        self.id = id
        self.name = name
        self.manufacturer = manufacturer
        self.year = year
        self.category = category
        self.description = description
        self.priceCredits = priceCredits
        self.defaultPaint = defaultPaint
        self.defaultFinish = defaultFinish
        self.engine = engine
        self.transmission = transmission
        self.suspension = suspension
        self.tyres = tyres
        self.brakes = brakes
        self.aero = aero
        self.dimensions = dimensions
        self.steering = steering
        self.audio = audio
        self.supportsBodyKits = supportsBodyKits
        self.supportsForcedInductionUpgrade = supportsForcedInductionUpgrade
        self.assets = assets
    }

    public var peakHorsepower: Float {
        var maxKW: Float = 0
        for pt in engine.torqueCurve {
            let kw = (pt.torqueNm * pt.rpm) / 9549.0
            if kw > maxKW { maxKW = kw }
        }
        return maxKW * 1.34102
    }

    public var peakTorqueNm: Float {
        engine.torqueCurve.map(\.torqueNm).max() ?? 0
    }
}

/// Concrete physics spec after applying upgrades & customisation.
/// Every upgrade and setup choice changes real numbers here.
public struct ResolvedVehicleSpec: Equatable, Sendable {
    public var manifest: VehiclePackageManifest
    public var customisation: VehicleCustomisation
    public var upgrades: VehicleUpgrades
    public var effectiveMassKg: Float
    public var effectiveTorqueMultiplier: Float
    public var effectiveRedlineBonusRPM: Float
    public var effectiveMaxBoostBar: Float
    public var effectiveSpoolRate: Float
    public var effectivePeakGrip: Float
    public var effectiveBrakeTorqueNm: Float
    public var effectiveBrakeCooling: Float
    public var effectiveBrakeFrontBias: Float
    public var effectiveFrontSpringNm: Float
    public var effectiveRearSpringNm: Float
    public var effectiveFrontDamperNsM: Float
    public var effectiveRearDamperNsM: Float
    public var effectiveGroundClearanceM: Float
    public var effectiveFinalDrive: Float
    public var effectiveShiftDuration: Float
    public var effectiveLSDLock: Float
    public var effectiveDownforceCl: Float
    public var effectiveDragCd: Float

    public init(
        manifest: VehiclePackageManifest,
        customisation: VehicleCustomisation,
        upgrades: VehicleUpgrades
    ) {
        self.manifest = manifest
        self.customisation = customisation
        self.upgrades = upgrades

        let isEV = manifest.engine.induction == .electricMotor
        let ecuFactor: Float = 1.0 + Float(upgrades.ecuStage) * 0.065
        let internalsFactor: Float = isEV ? 1.0 : (1.0 + Float(upgrades.engineInternalsStage) * 0.075)
        let intakeFactor: Float = isEV ? 1.0 : (1.0 + Float(upgrades.intakeStage) * 0.035)
        let exhaustFactor: Float = isEV ? 1.0 : (1.0 + Float(upgrades.exhaustStage) * 0.04)

        var boost = manifest.engine.maxBoostBar
        var spool = manifest.engine.turboSpoolRate
        var fiTorqueFactor: Float = 1.0
        if manifest.supportsForcedInductionUpgrade && !isEV {
            switch upgrades.forcedInductionStage {
            case 1:
                boost = max(boost, 0.9) + 0.35
                spool *= 1.15
                fiTorqueFactor = 1.12
            case 2:
                boost = max(boost, 1.2) + 0.70
                spool *= 0.85 // bigger turbo = slightly more lag
                fiTorqueFactor = 1.26
            case 3: // Supercharger: instant low-end response
                boost = max(boost, 0.85) + 0.30
                spool = 9.0
                fiTorqueFactor = 1.18
            default:
                break
            }
        }
        let intercoolerEfficiency: Float = 1.0 + Float(upgrades.intercoolerStage) * 0.025

        self.effectiveTorqueMultiplier = ecuFactor * internalsFactor * intakeFactor * exhaustFactor * fiTorqueFactor * intercoolerEfficiency
        self.effectiveRedlineBonusRPM = isEV ? Float(upgrades.ecuStage) * 500 : Float(upgrades.engineInternalsStage) * 450 + Float(upgrades.ecuStage) * 200
        self.effectiveMaxBoostBar = boost
        self.effectiveSpoolRate = spool

        let weightCutRatio: Float = [0.0, 0.045, 0.095, 0.145][min(3, max(0, upgrades.weightReductionStage))]
        let rollCageOrAeroMass: Float = Float(customisation.rearSpoilerLevel) * 4.5 + Float(customisation.frontSplitterLevel) * 3.0
        self.effectiveMassKg = max(650, manifest.dimensions.massKg * (1.0 - weightCutRatio) + rollCageOrAeroMass)

        let compoundGrip: Float
        switch customisation.tyreCompound {
        case .ecoAllSeason: compoundGrip = 0.88
        case .sportStreet: compoundGrip = 1.00
        case .semiSlickTrack: compoundGrip = 1.18
        case .wetRain: compoundGrip = 0.95
        case .offroadAllTerrain: compoundGrip = 0.90
        }
        let widthGripBonus = 1.0 + (customisation.tyreWidthScale - 1.0) * 0.38
        let camberPenalty = abs(customisation.frontCamberDegrees + 1.5) * 0.006
        self.effectivePeakGrip = manifest.tyres.peakGripCoefficient * compoundGrip * widthGripBonus * (1.0 - camberPenalty)

        let brakeScale: Float = [1.0, 1.18, 1.38][min(2, max(0, upgrades.brakeStage))]
        let coolingScale: Float = [1.0, 1.25, 1.55][min(2, max(0, upgrades.brakeStage))]
        self.effectiveBrakeTorqueNm = manifest.brakes.maxBrakeTorqueNm * brakeScale
        self.effectiveBrakeCooling = manifest.brakes.coolingRate * coolingScale
        self.effectiveBrakeFrontBias = min(0.80, max(0.45, upgrades.brakeBiasFront))

        let suspSpringScale: Float = [1.0, 1.18, 1.36, 0.92][min(3, max(0, upgrades.suspensionStage))]
        let suspDamperScale: Float = [1.0, 1.15, 1.32, 1.08][min(3, max(0, upgrades.suspensionStage))]
        let suspRideLift: Float = upgrades.suspensionStage == 3 ? 0.055 : (upgrades.suspensionStage == 2 ? -0.020 : 0.0)
        self.effectiveFrontSpringNm = manifest.suspension.frontSpringStiffnessNm * suspSpringScale * upgrades.springStiffnessMultiplier
        self.effectiveRearSpringNm = manifest.suspension.rearSpringStiffnessNm * suspSpringScale * upgrades.springStiffnessMultiplier
        self.effectiveFrontDamperNsM = manifest.suspension.frontDamperNsM * suspDamperScale * upgrades.damperStiffnessMultiplier
        self.effectiveRearDamperNsM = manifest.suspension.rearDamperNsM * suspDamperScale * upgrades.damperStiffnessMultiplier
        self.effectiveGroundClearanceM = max(0.055, manifest.suspension.groundClearanceMeters + suspRideLift + customisation.rideHeightOffsetMeters)

        let ratioScale: Float = upgrades.transmissionStage == 1 ? 1.06 : 1.0
        self.effectiveFinalDrive = manifest.transmission.finalDriveRatio * upgrades.finalDriveMultiplier * ratioScale
        self.effectiveShiftDuration = [1.0, 0.68, 0.38][min(2, max(0, upgrades.transmissionStage))] * manifest.transmission.shiftDurationSeconds
        self.effectiveLSDLock = min(0.95, max(manifest.transmission.lsdLockingFactor, [0.0, 0.45, 0.80][min(2, max(0, upgrades.differentialStage))]))

        let spoilerCl = Float(customisation.rearSpoilerLevel) * 0.22 + Float(customisation.frontSplitterLevel) * 0.14
        let aeroDragPenalty = Float(customisation.rearSpoilerLevel) * 0.018 + Float(customisation.frontSplitterLevel) * 0.008
        self.effectiveDownforceCl = manifest.aero.downforceCoefficientCl + spoilerCl
        self.effectiveDragCd = manifest.aero.dragCoefficientCd + aeroDragPenalty
    }

    public var estimatedHorsepower: Float {
        manifest.peakHorsepower * effectiveTorqueMultiplier
    }
}

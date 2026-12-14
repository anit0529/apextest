import Foundation

public enum PaintFinish: String, Codable, CaseIterable, Sendable {
    case gloss
    case metallic
    case matte
    case pearl
}

public struct RGBColor: Codable, Equatable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float

    public init(r: Float, g: Float, b: Float) {
        self.r = min(1, max(0, r))
        self.g = min(1, max(0, g))
        self.b = min(1, max(0, b))
    }

    public static let obsidianBlack = RGBColor(r: 0.08, g: 0.09, b: 0.11)
    public static let alpineWhite = RGBColor(r: 0.94, g: 0.95, b: 0.96)
    public static let corsaRed = RGBColor(r: 0.78, g: 0.09, b: 0.12)
    public static let midnightBlue = RGBColor(r: 0.08, g: 0.21, b: 0.45)
    public static let britishRacingGreen = RGBColor(r: 0.06, g: 0.27, b: 0.16)
    public static let gunmetalSilver = RGBColor(r: 0.48, g: 0.51, b: 0.55)
    public static let solarYellow = RGBColor(r: 0.92, g: 0.72, b: 0.09)
}

public enum WheelStyle: String, Codable, CaseIterable, Sendable {
    case stockFiveSpoke
    case forgedMesh
    case deepDishTrack
    case aeroTurbine
    case offroadBeadlock
    case classicWire
}

public enum TyreCompoundType: String, Codable, CaseIterable, Sendable {
    case ecoAllSeason
    case sportStreet
    case semiSlickTrack
    case wetRain
    case offroadAllTerrain
}

public enum SteeringWheelStyle: String, Codable, CaseIterable, Sendable {
    case factoryLeather
    case sportAlcantara
    case gtCarbonFlatBottom
    case classicWoodRim
}

public enum SeatDesign: String, Codable, CaseIterable, Sendable {
    case comfortTouring
    case sportBolstered
    case carbonBucket
}

public enum SeatMaterial: String, Codable, CaseIterable, Sendable {
    case cloth
    case leather
    case alcantara
}

public struct VehicleCustomisation: Codable, Equatable, Sendable {
    public var paintColor: RGBColor
    public var paintFinish: PaintFinish
    public var racingStripes: Bool
    public var stripeColor: RGBColor
    public var frontSplitterLevel: Int       // 0...2
    public var rearSpoilerLevel: Int         // 0...3 (0=stock, 1=lip, 2=ducktail, 3=gt wing)
    public var sideSkirtLevel: Int           // 0...2
    public var bonnetStyle: Int              // 0=stock, 1=vented, 2=carbon
    public var grilleStyle: Int              // 0=stock, 1=blackout, 2=mesh
    public var headlightTint: Float          // 0...0.6
    public var windowTint: Float             // 0...0.85
    public var licensePlateText: String
    public var wheelStyle: WheelStyle
    public var wheelSizeInches: Float        // 15...22
    public var rimColor: RGBColor
    public var tyreCompound: TyreCompoundType
    public var tyreWidthScale: Float         // 0.9...1.25
    public var frontCamberDegrees: Float     // -5.0...0.0
    public var rearCamberDegrees: Float      // -5.0...0.0
    public var rideHeightOffsetMeters: Float // -0.05...+0.06
    public var wheelSpacerMeters: Float      // 0.0...0.03
    public var steeringWheelStyle: SteeringWheelStyle
    public var seatDesign: SeatDesign
    public var seatMaterial: SeatMaterial
    public var interiorColor: RGBColor
    public var ambientLightColor: RGBColor
    public var ambientLightIntensity: Float

    public init(
        paintColor: RGBColor = .gunmetalSilver,
        paintFinish: PaintFinish = .metallic,
        racingStripes: Bool = false,
        stripeColor: RGBColor = .alpineWhite,
        frontSplitterLevel: Int = 0,
        rearSpoilerLevel: Int = 0,
        sideSkirtLevel: Int = 0,
        bonnetStyle: Int = 0,
        grilleStyle: Int = 0,
        headlightTint: Float = 0,
        windowTint: Float = 0.2,
        licensePlateText: String = "APEX 01",
        wheelStyle: WheelStyle = .stockFiveSpoke,
        wheelSizeInches: Float = 18,
        rimColor: RGBColor = RGBColor(r: 0.72, g: 0.74, b: 0.78),
        tyreCompound: TyreCompoundType = .sportStreet,
        tyreWidthScale: Float = 1.0,
        frontCamberDegrees: Float = -1.2,
        rearCamberDegrees: Float = -1.0,
        rideHeightOffsetMeters: Float = 0.0,
        wheelSpacerMeters: Float = 0.0,
        steeringWheelStyle: SteeringWheelStyle = .factoryLeather,
        seatDesign: SeatDesign = .sportBolstered,
        seatMaterial: SeatMaterial = .leather,
        interiorColor: RGBColor = .obsidianBlack,
        ambientLightColor: RGBColor = RGBColor(r: 0.25, g: 0.65, b: 1.0),
        ambientLightIntensity: Float = 0.5
    ) {
        self.paintColor = paintColor
        self.paintFinish = paintFinish
        self.racingStripes = racingStripes
        self.stripeColor = stripeColor
        self.frontSplitterLevel = frontSplitterLevel
        self.rearSpoilerLevel = rearSpoilerLevel
        self.sideSkirtLevel = sideSkirtLevel
        self.bonnetStyle = bonnetStyle
        self.grilleStyle = grilleStyle
        self.headlightTint = headlightTint
        self.windowTint = windowTint
        self.licensePlateText = licensePlateText
        self.wheelStyle = wheelStyle
        self.wheelSizeInches = wheelSizeInches
        self.rimColor = rimColor
        self.tyreCompound = tyreCompound
        self.tyreWidthScale = tyreWidthScale
        self.frontCamberDegrees = frontCamberDegrees
        self.rearCamberDegrees = rearCamberDegrees
        self.rideHeightOffsetMeters = rideHeightOffsetMeters
        self.wheelSpacerMeters = wheelSpacerMeters
        self.steeringWheelStyle = steeringWheelStyle
        self.seatDesign = seatDesign
        self.seatMaterial = seatMaterial
        self.interiorColor = interiorColor
        self.ambientLightColor = ambientLightColor
        self.ambientLightIntensity = ambientLightIntensity
    }
}

public struct VehicleUpgrades: Codable, Equatable, Sendable {
    public var ecuStage: Int                 // 0...3
    public var engineInternalsStage: Int     // 0...3
    public var forcedInductionStage: Int     // 0=stock, 1=sport turbo, 2=twin/big turbo, 3=supercharger
    public var intakeStage: Int              // 0...2
    public var exhaustStage: Int             // 0...3
    public var intercoolerStage: Int         // 0...2
    public var suspensionStage: Int          // 0=stock, 1=sport, 2=coilover, 3=lifted offroad
    public var brakeStage: Int               // 0=stock, 1=slotted, 2=carbon-ceramic
    public var transmissionStage: Int        // 0=stock, 1=close-ratio, 2=sequential fast-shift
    public var differentialStage: Int        // 0=open/stock, 1=sport LSD, 2=race 2-way LSD
    public var weightReductionStage: Int     // 0...3
    // Fine tuning offsets
    public var finalDriveMultiplier: Float   // 0.80...1.25
    public var brakeBiasFront: Float         // 0.45...0.78
    public var springStiffnessMultiplier: Float // 0.75...1.45
    public var damperStiffnessMultiplier: Float // 0.75...1.45

    public init(
        ecuStage: Int = 0,
        engineInternalsStage: Int = 0,
        forcedInductionStage: Int = 0,
        intakeStage: Int = 0,
        exhaustStage: Int = 0,
        intercoolerStage: Int = 0,
        suspensionStage: Int = 0,
        brakeStage: Int = 0,
        transmissionStage: Int = 0,
        differentialStage: Int = 0,
        weightReductionStage: Int = 0,
        finalDriveMultiplier: Float = 1.0,
        brakeBiasFront: Float = 0.62,
        springStiffnessMultiplier: Float = 1.0,
        damperStiffnessMultiplier: Float = 1.0
    ) {
        self.ecuStage = ecuStage
        self.engineInternalsStage = engineInternalsStage
        self.forcedInductionStage = forcedInductionStage
        self.intakeStage = intakeStage
        self.exhaustStage = exhaustStage
        self.intercoolerStage = intercoolerStage
        self.suspensionStage = suspensionStage
        self.brakeStage = brakeStage
        self.transmissionStage = transmissionStage
        self.differentialStage = differentialStage
        self.weightReductionStage = weightReductionStage
        self.finalDriveMultiplier = finalDriveMultiplier
        self.brakeBiasFront = brakeBiasFront
        self.springStiffnessMultiplier = springStiffnessMultiplier
        self.damperStiffnessMultiplier = damperStiffnessMultiplier
    }
}

public struct VehicleSaveRecord: Codable, Equatable, Sendable {
    public var vehicleID: String
    public var customisation: VehicleCustomisation
    public var upgrades: VehicleUpgrades
    public var odometerKm: Double

    public init(
        vehicleID: String,
        customisation: VehicleCustomisation = VehicleCustomisation(),
        upgrades: VehicleUpgrades = VehicleUpgrades(),
        odometerKm: Double = 0
    ) {
        self.vehicleID = vehicleID
        self.customisation = customisation
        self.upgrades = upgrades
        self.odometerKm = odometerKm
    }
}

public struct PlayerSaveData: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var credits: Int
    public var selectedVehicleID: String
    public var unlockedVehicleIDs: Set<String>
    public var ownedVehicles: [String: VehicleSaveRecord]
    public var completedLessons: Set<String>
    public var bestLapTimesSeconds: [String: Double]
    public var parkingBestScores: [String: Int]
    public var totalDistanceKm: Double
    public var settings: SimSettings

    public init(
        schemaVersion: Int = 1,
        credits: Int = 250_000,
        selectedVehicleID: String = "kuroda_civis_rs",
        unlockedVehicleIDs: Set<String> = [
            "kuroda_civis_rs",
            "valerion_strada_320",
            "takeda_brz_coupe",
            "nordvik_terra_4x4",
            "voltara_e_pulse"
        ],
        ownedVehicles: [String: VehicleSaveRecord] = [:],
        completedLessons: Set<String> = [],
        bestLapTimesSeconds: [String: Double] = [:],
        parkingBestScores: [String: Int] = [:],
        totalDistanceKm: Double = 0,
        settings: SimSettings = SimSettings()
    ) {
        self.schemaVersion = schemaVersion
        self.credits = credits
        self.selectedVehicleID = selectedVehicleID
        self.unlockedVehicleIDs = unlockedVehicleIDs
        self.ownedVehicles = ownedVehicles
        self.completedLessons = completedLessons
        self.bestLapTimesSeconds = bestLapTimesSeconds
        self.parkingBestScores = parkingBestScores
        self.totalDistanceKm = totalDistanceKm
        self.settings = settings
    }
}

public final class SaveStore {
    public let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directory: URL? = nil, fileName: String = "apexdrive_save.json") {
        let baseDir: URL
        if let directory {
            baseDir = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            baseDir = appSupport.appendingPathComponent("ApexDriveSim", isDirectory: true)
        }
        self.fileURL = baseDir.appendingPathComponent(fileName)
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.decoder = JSONDecoder()
    }

    public func load() throws -> PlayerSaveData {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return PlayerSaveData()
        }
        do {
            let data = try Data(contentsOf: fileURL)
            return try decoder.decode(PlayerSaveData.self, from: data)
        } catch {
            SimLogger.shared.log(.error, "SaveStore", "Failed to decode save: \(error.localizedDescription)")
            throw SimError.saveCorrupted(error.localizedDescription)
        }
    }

    public func save(_ data: PlayerSaveData) throws {
        let dir = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoded = try encoder.encode(data)
            try encoded.write(to: fileURL, options: .atomic)
        } catch {
            SimLogger.shared.log(.error, "SaveStore", "Failed to save: \(error.localizedDescription)")
            throw SimError.ioFailure(error.localizedDescription)
        }
    }
}

public enum L10n {
    public static func string(_ key: String, language: String = "en") -> String {
        let table = strings[language] ?? strings["en"] ?? [:]
        return table[key] ?? key
    }

    private static let strings: [String: [String: String]] = [
        "en": [
            "menu.drive": "Drive",
            "menu.garage": "Garage",
            "menu.collection": "Car Collection",
            "menu.customisation": "Customisation",
            "menu.tuning": "Tuning",
            "menu.maps": "Maps & Modes",
            "menu.school": "Driving School",
            "menu.settings": "Settings"
        ]
    ]
}

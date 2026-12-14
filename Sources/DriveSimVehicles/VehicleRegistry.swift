import Foundation
import DriveSimCore

public final class VehicleRegistry: @unchecked Sendable {
    public static let shared = VehicleRegistry()

    private let lock = NSLock()
    private var vehiclesByID: [String: VehiclePackageManifest] = [:]
    private var orderedIDs: [String] = []

    private init() {
        for manifest in Self.builtInStarterFleet() {
            try? register(manifest: manifest, packageDirectory: nil)
        }
    }

    public func allVehicles() -> [VehiclePackageManifest] {
        lock.lock()
        defer { lock.unlock() }
        return orderedIDs.compactMap { vehiclesByID[$0] }
    }

    public func vehicles(in category: VehicleCategory) -> [VehiclePackageManifest] {
        allVehicles().filter { $0.category == category }
    }

    public func vehicle(id: String) -> VehiclePackageManifest? {
        lock.lock()
        defer { lock.unlock() }
        return vehiclesByID[id]
    }

    public func register(manifest: VehiclePackageManifest, packageDirectory: URL?) throws {
        try validate(manifest, packageDirectory: packageDirectory)
        lock.lock()
        if vehiclesByID[manifest.id] == nil {
            orderedIDs.append(manifest.id)
        }
        vehiclesByID[manifest.id] = manifest
        lock.unlock()
        SimLogger.shared.log(.info, "VehicleRegistry", "Registered vehicle: \(manifest.manufacturer) \(manifest.name) [\(manifest.id)]")
    }

    public func loadExternalPackages(from directory: URL) async throws -> Int {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else { return 0 }
        let items = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey])
        let decoder = JSONDecoder()
        var loadedCount = 0
        for item in items {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue else { continue }
            let manifestURL = item.appendingPathComponent("manifest.json")
            guard fm.fileExists(atPath: manifestURL.path) else { continue }
            let data = try Data(contentsOf: manifestURL)
            let manifest = try decoder.decode(VehiclePackageManifest.self, from: data)
            try register(manifest: manifest, packageDirectory: item)
            loadedCount += 1
        }
        return loadedCount
    }

    public func validate(_ m: VehiclePackageManifest, packageDirectory: URL?) throws {
        guard !m.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SimError.invalidVehiclePackage("Vehicle id cannot be empty")
        }
        guard !m.name.isEmpty, !m.manufacturer.isEmpty else {
            throw SimError.invalidVehiclePackage("\(m.id): name and manufacturer required")
        }
        guard m.engine.idleRPM >= 0, m.engine.idleRPM < m.engine.redlineRPM, m.engine.redlineRPM <= m.engine.maxRPM else {
            throw SimError.invalidVehiclePackage("\(m.id): invalid RPM bounds")
        }
        guard m.engine.torqueCurve.count >= 3 else {
            throw SimError.invalidVehiclePackage("\(m.id): torqueCurve needs at least 3 points")
        }
        for i in 1..<m.engine.torqueCurve.count {
            if m.engine.torqueCurve[i].rpm <= m.engine.torqueCurve[i - 1].rpm {
                throw SimError.invalidVehiclePackage("\(m.id): torqueCurve RPMs must strictly increase")
            }
        }
        guard !m.transmission.gearRatios.isEmpty, m.transmission.gearRatios.allSatisfy({ $0 > 0 }) else {
            throw SimError.invalidVehiclePackage("\(m.id): gearRatios must be positive and non-empty")
        }
        guard m.transmission.finalDriveRatio > 0, m.transmission.reverseRatio > 0 else {
            throw SimError.invalidVehiclePackage("\(m.id): finalDriveRatio and reverseRatio must be positive")
        }
        guard m.dimensions.massKg >= 400, m.dimensions.wheelbaseMeters >= 1.5, m.dimensions.frontTrackMeters >= 1.0 else {
            throw SimError.invalidVehiclePackage("\(m.id): invalid vehicle dimensions/mass")
        }
        guard m.tyres.wheelRadiusMeters > 0.15, m.tyres.peakGripCoefficient > 0.3 else {
            throw SimError.invalidVehiclePackage("\(m.id): invalid tyre configuration")
        }
        guard m.steering.maxWheelSteerAngleDegrees >= 15, m.steering.steeringRatio >= 8 else {
            throw SimError.invalidVehiclePackage("\(m.id): invalid steering ratio or steer angle")
        }

        if let dir = packageDirectory {
            let paths = [
                m.assets.exteriorModel,
                m.assets.interiorModel,
                m.assets.wheelModel,
                m.assets.engineAudioSample,
                m.assets.diffuseTexture
            ].compactMap { $0 }
            for rel in paths where !rel.isEmpty {
                let target = dir.appendingPathComponent(rel)
                if !FileManager.default.fileExists(atPath: target.path) {
                    throw SimError.missingAsset("\(m.id): missing \(rel)")
                }
            }
        }
    }

    // MARK: - Starter Fleet covering distinct automotive categories & drivetrains
    public static func builtInStarterFleet() -> [VehiclePackageManifest] {
        [
            // 1. Hot Hatchback (FWD, light, snappy steering, turbo I4)
            VehiclePackageManifest(
                id: "kuroda_civis_rs",
                name: "Civis RS 2.0",
                manufacturer: "Kuroda",
                year: 2025,
                category: .hatchback,
                description: "Sharp front-wheel-drive hot hatch with a rev-happy turbocharged inline-4 and helical limited-slip differential.",
                priceCredits: 32_000,
                defaultPaint: RGBColor(r: 0.88, g: 0.22, b: 0.14),
                defaultFinish: .gloss,
                engine: EngineSpec(
                    configurationName: "2.0L VTEC-Turbo I4",
                    cylinderCount: 4,
                    displacementLiters: 2.0,
                    induction: .turbocharged,
                    idleRPM: 820,
                    redlineRPM: 7000,
                    maxRPM: 7400,
                    engineBrakingFactor: 0.32,
                    flywheelInertiaKgM2: 0.18,
                    maxBoostBar: 1.25,
                    turboSpoolRate: 3.4,
                    fuelTankLiters: 47,
                    baseFuelBurnLitersPer100Km: 7.8,
                    torqueCurve: [
                        TorquePoint(rpm: 800, torqueNm: 145),
                        TorquePoint(rpm: 2000, torqueNm: 260),
                        TorquePoint(rpm: 3200, torqueNm: 395),
                        TorquePoint(rpm: 5000, torqueNm: 400),
                        TorquePoint(rpm: 6500, torqueNm: 345),
                        TorquePoint(rpm: 7400, torqueNm: 280)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [3.26, 2.13, 1.52, 1.15, 0.91, 0.74],
                    reverseRatio: 3.58,
                    finalDriveRatio: 4.11,
                    shiftDurationSeconds: 0.22,
                    hasPaddleShifters: false,
                    drivetrain: .fwd,
                    awdFrontSplit: 1.0,
                    lsdLockingFactor: 0.40
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 36000,
                    rearSpringStiffnessNm: 32000,
                    frontDamperNsM: 2900,
                    rearDamperNsM: 2650,
                    antiRollStiffnessFront: 14000,
                    antiRollStiffnessRear: 13500,
                    restLengthMeters: 0.26,
                    maxTravelMeters: 0.14,
                    groundClearanceMeters: 0.135
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.325, tyreWidthMeters: 0.245, defaultCompound: .sportStreet, peakGripCoefficient: 1.08),
                brakes: BrakeSpec(maxBrakeTorqueNm: 5400, defaultFrontBias: 0.67, coolingRate: 0.75, handbrakeTorqueNm: 4600),
                aero: AeroSpec(dragCoefficientCd: 0.31, frontalAreaM2: 2.22, downforceCoefficientCl: 0.12),
                dimensions: DimensionsSpec(massKg: 1365, lengthMeters: 4.39, widthMeters: 1.87, heightMeters: 1.41, wheelbaseMeters: 2.70, frontTrackMeters: 1.59, rearTrackMeters: 1.58, cogHeightMeters: 0.48, frontWeightBias: 0.61),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 37, steeringRatio: 13.2, ackermannFactor: 0.80, speedSensitivity: 0.32),
                audio: AudioProfileSpec(baseNoteHz: 32, harmonicRichness: 0.65, exhaustDepth: 0.55, turboWhineGain: 0.65, hasExhaustPops: true)
            ),

            // 2. Sports Coupe (RWD, balanced 52/48, agile driftable NA flat-4 / I6)
            VehiclePackageManifest(
                id: "takeda_brz_coupe",
                name: "Akira GT-86R",
                manufacturer: "Takeda",
                year: 2024,
                category: .coupe,
                description: "Lightweight rear-wheel-drive purist coupe engineered for crisp turn-in, progressive slip, and tactile steering feel.",
                priceCredits: 38_000,
                defaultPaint: RGBColor(r: 0.10, g: 0.32, b: 0.74),
                defaultFinish: .pearl,
                engine: EngineSpec(
                    configurationName: "2.4L Boxer NA",
                    cylinderCount: 4,
                    displacementLiters: 2.4,
                    induction: .naturallyAspirated,
                    idleRPM: 780,
                    redlineRPM: 7500,
                    maxRPM: 7800,
                    engineBrakingFactor: 0.38,
                    flywheelInertiaKgM2: 0.15,
                    maxBoostBar: 0.0,
                    turboSpoolRate: 0.0,
                    fuelTankLiters: 50,
                    baseFuelBurnLitersPer100Km: 8.4,
                    torqueCurve: [
                        TorquePoint(rpm: 800, torqueNm: 135),
                        TorquePoint(rpm: 2400, torqueNm: 215),
                        TorquePoint(rpm: 3800, torqueNm: 255),
                        TorquePoint(rpm: 5800, torqueNm: 248),
                        TorquePoint(rpm: 7200, torqueNm: 225),
                        TorquePoint(rpm: 7800, torqueNm: 190)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [3.62, 2.18, 1.54, 1.21, 1.00, 0.76],
                    reverseRatio: 3.43,
                    finalDriveRatio: 4.30,
                    shiftDurationSeconds: 0.20,
                    hasPaddleShifters: true,
                    drivetrain: .rwd,
                    awdFrontSplit: 0.0,
                    lsdLockingFactor: 0.55
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 38000,
                    rearSpringStiffnessNm: 37000,
                    frontDamperNsM: 3100,
                    rearDamperNsM: 3000,
                    antiRollStiffnessFront: 16500,
                    antiRollStiffnessRear: 15000,
                    restLengthMeters: 0.23,
                    maxTravelMeters: 0.13,
                    groundClearanceMeters: 0.125
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.315, tyreWidthMeters: 0.235, defaultCompound: .sportStreet, peakGripCoefficient: 1.06),
                brakes: BrakeSpec(maxBrakeTorqueNm: 5800, defaultFrontBias: 0.62, coolingRate: 0.80, handbrakeTorqueNm: 5200),
                aero: AeroSpec(dragCoefficientCd: 0.28, frontalAreaM2: 2.04, downforceCoefficientCl: 0.15),
                dimensions: DimensionsSpec(massKg: 1275, lengthMeters: 4.26, widthMeters: 1.78, heightMeters: 1.31, wheelbaseMeters: 2.58, frontTrackMeters: 1.52, rearTrackMeters: 1.55, cogHeightMeters: 0.42, frontWeightBias: 0.53),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 40, steeringRatio: 12.6, ackermannFactor: 0.72, speedSensitivity: 0.28),
                audio: AudioProfileSpec(baseNoteHz: 35, harmonicRichness: 0.78, exhaustDepth: 0.68, turboWhineGain: 0.0, hasExhaustPops: false)
            ),

            // 3. Sports Sedan (AWD Twin-Turbo I6, refined all-weather rocket)
            VehiclePackageManifest(
                id: "valerion_strada_320",
                name: "Strada M340 xDrive",
                manufacturer: "Valerion",
                year: 2025,
                category: .sportsSedan,
                description: "Executive German-inspired sports sedan with a silky twin-scroll inline-6 and rear-biased all-wheel drive.",
                priceCredits: 64_000,
                defaultPaint: RGBColor(r: 0.16, g: 0.20, b: 0.24),
                defaultFinish: .metallic,
                engine: EngineSpec(
                    configurationName: "3.0L Twin-Scroll I6",
                    cylinderCount: 6,
                    displacementLiters: 3.0,
                    induction: .turbocharged,
                    idleRPM: 700,
                    redlineRPM: 7000,
                    maxRPM: 7300,
                    engineBrakingFactor: 0.30,
                    flywheelInertiaKgM2: 0.22,
                    maxBoostBar: 1.35,
                    turboSpoolRate: 4.2,
                    fuelTankLiters: 59,
                    baseFuelBurnLitersPer100Km: 9.2,
                    torqueCurve: [
                        TorquePoint(rpm: 700, torqueNm: 240),
                        TorquePoint(rpm: 1800, torqueNm: 470),
                        TorquePoint(rpm: 3000, torqueNm: 530),
                        TorquePoint(rpm: 5200, torqueNm: 515),
                        TorquePoint(rpm: 6500, torqueNm: 445),
                        TorquePoint(rpm: 7300, torqueNm: 360)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [4.71, 3.14, 2.11, 1.67, 1.29, 1.00, 0.84, 0.67],
                    reverseRatio: 3.30,
                    finalDriveRatio: 3.15,
                    shiftDurationSeconds: 0.14,
                    hasPaddleShifters: true,
                    drivetrain: .awd,
                    awdFrontSplit: 0.32,
                    lsdLockingFactor: 0.50
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 42000,
                    rearSpringStiffnessNm: 44000,
                    frontDamperNsM: 3400,
                    rearDamperNsM: 3500,
                    antiRollStiffnessFront: 17000,
                    antiRollStiffnessRear: 16000,
                    restLengthMeters: 0.26,
                    maxTravelMeters: 0.15,
                    groundClearanceMeters: 0.135
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.335, tyreWidthMeters: 0.255, defaultCompound: .sportStreet, peakGripCoefficient: 1.12),
                brakes: BrakeSpec(maxBrakeTorqueNm: 6800, defaultFrontBias: 0.62, coolingRate: 0.85, handbrakeTorqueNm: 4800),
                aero: AeroSpec(dragCoefficientCd: 0.27, frontalAreaM2: 2.30, downforceCoefficientCl: 0.14),
                dimensions: DimensionsSpec(massKg: 1720, lengthMeters: 4.71, widthMeters: 1.84, heightMeters: 1.44, wheelbaseMeters: 2.85, frontTrackMeters: 1.58, rearTrackMeters: 1.60, cogHeightMeters: 0.49, frontWeightBias: 0.52),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 36, steeringRatio: 13.8, ackermannFactor: 0.78, speedSensitivity: 0.38),
                audio: AudioProfileSpec(baseNoteHz: 30, harmonicRichness: 0.84, exhaustDepth: 0.76, turboWhineGain: 0.45, hasExhaustPops: true)
            ),

            // 4. Mid-Engine Supercar (RWD V10, razor-sharp, high downforce)
            VehiclePackageManifest(
                id: "corsa_bellini_v10",
                name: "Bellini GT10 Evo",
                manufacturer: "Corsa",
                year: 2025,
                category: .supercar,
                description: "Screaming naturally-aspirated 5.2L V10 mid-engine supercar with carbon-ceramic brakes and razor-sharp chassis balance.",
                priceCredits: 235_000,
                defaultPaint: RGBColor(r: 0.84, g: 0.07, b: 0.11),
                defaultFinish: .metallic,
                engine: EngineSpec(
                    configurationName: "5.2L NA V10",
                    cylinderCount: 10,
                    displacementLiters: 5.2,
                    induction: .naturallyAspirated,
                    idleRPM: 900,
                    redlineRPM: 8500,
                    maxRPM: 8900,
                    engineBrakingFactor: 0.44,
                    flywheelInertiaKgM2: 0.14,
                    maxBoostBar: 0.0,
                    turboSpoolRate: 0.0,
                    fuelTankLiters: 73,
                    baseFuelBurnLitersPer100Km: 14.5,
                    torqueCurve: [
                        TorquePoint(rpm: 900, torqueNm: 260),
                        TorquePoint(rpm: 3000, torqueNm: 455),
                        TorquePoint(rpm: 5000, torqueNm: 540),
                        TorquePoint(rpm: 6800, torqueNm: 585),
                        TorquePoint(rpm: 8200, torqueNm: 560),
                        TorquePoint(rpm: 8900, torqueNm: 495)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [3.13, 2.25, 1.72, 1.38, 1.13, 0.94, 0.78],
                    reverseRatio: 2.95,
                    finalDriveRatio: 4.10,
                    shiftDurationSeconds: 0.09,
                    hasPaddleShifters: true,
                    drivetrain: .rwd,
                    awdFrontSplit: 0.0,
                    lsdLockingFactor: 0.65
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 72000,
                    rearSpringStiffnessNm: 78000,
                    frontDamperNsM: 4800,
                    rearDamperNsM: 5200,
                    antiRollStiffnessFront: 24000,
                    antiRollStiffnessRear: 25000,
                    restLengthMeters: 0.20,
                    maxTravelMeters: 0.10,
                    groundClearanceMeters: 0.105
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.34, tyreWidthMeters: 0.305, defaultCompound: .semiSlickTrack, peakGripCoefficient: 1.28),
                brakes: BrakeSpec(maxBrakeTorqueNm: 9200, defaultFrontBias: 0.60, coolingRate: 1.15, handbrakeTorqueNm: 5500),
                aero: AeroSpec(dragCoefficientCd: 0.34, frontalAreaM2: 1.98, downforceCoefficientCl: 0.72),
                dimensions: DimensionsSpec(massKg: 1435, lengthMeters: 4.52, widthMeters: 1.96, heightMeters: 1.17, wheelbaseMeters: 2.65, frontTrackMeters: 1.66, rearTrackMeters: 1.64, cogHeightMeters: 0.37, frontWeightBias: 0.42),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 33, steeringRatio: 11.8, ackermannFactor: 0.68, speedSensitivity: 0.42),
                audio: AudioProfileSpec(baseNoteHz: 46, harmonicRichness: 0.96, exhaustDepth: 0.85, turboWhineGain: 0.0, hasExhaustPops: true)
            ),

            // 5. Heavy 4WD Off-Roader / SUV (High CoG, soft long-travel suspension, heavy body roll)
            VehiclePackageManifest(
                id: "nordvik_terra_4x4",
                name: "Terra Expedition 4x4",
                manufacturer: "Nordvik",
                year: 2024,
                category: .offRoad,
                description: "Body-on-frame 4x4 overland SUV with long-travel suspension, high ground clearance, and low-end V6 torque.",
                priceCredits: 52_000,
                defaultPaint: RGBColor(r: 0.18, g: 0.27, b: 0.20),
                defaultFinish: .matte,
                engine: EngineSpec(
                    configurationName: "3.5L Twin-Turbo V6",
                    cylinderCount: 6,
                    displacementLiters: 3.5,
                    induction: .twinTurbo,
                    idleRPM: 650,
                    redlineRPM: 5800,
                    maxRPM: 6100,
                    engineBrakingFactor: 0.36,
                    flywheelInertiaKgM2: 0.34,
                    maxBoostBar: 1.15,
                    turboSpoolRate: 2.9,
                    fuelTankLiters: 90,
                    baseFuelBurnLitersPer100Km: 13.5,
                    torqueCurve: [
                        TorquePoint(rpm: 650, torqueNm: 340),
                        TorquePoint(rpm: 1800, torqueNm: 610),
                        TorquePoint(rpm: 3200, torqueNm: 650),
                        TorquePoint(rpm: 4600, torqueNm: 590),
                        TorquePoint(rpm: 5800, torqueNm: 470),
                        TorquePoint(rpm: 6100, torqueNm: 410)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [4.69, 2.98, 2.15, 1.77, 1.52, 1.28, 1.00, 0.85],
                    reverseRatio: 4.50,
                    finalDriveRatio: 3.73,
                    shiftDurationSeconds: 0.30,
                    hasPaddleShifters: false,
                    drivetrain: .fourWD,
                    awdFrontSplit: 0.50,
                    lsdLockingFactor: 0.85
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 29000,
                    rearSpringStiffnessNm: 31000,
                    frontDamperNsM: 2500,
                    rearDamperNsM: 2600,
                    antiRollStiffnessFront: 8500,
                    antiRollStiffnessRear: 8000,
                    restLengthMeters: 0.38,
                    maxTravelMeters: 0.25,
                    groundClearanceMeters: 0.255
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.405, tyreWidthMeters: 0.285, defaultCompound: .offroadAllTerrain, peakGripCoefficient: 0.91),
                brakes: BrakeSpec(maxBrakeTorqueNm: 6200, defaultFrontBias: 0.66, coolingRate: 0.58, handbrakeTorqueNm: 5000),
                aero: AeroSpec(dragCoefficientCd: 0.42, frontalAreaM2: 3.05, downforceCoefficientCl: 0.0),
                dimensions: DimensionsSpec(massKg: 2480, lengthMeters: 4.92, widthMeters: 1.98, heightMeters: 1.93, wheelbaseMeters: 2.88, frontTrackMeters: 1.66, rearTrackMeters: 1.66, cogHeightMeters: 0.74, frontWeightBias: 0.54),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 38, steeringRatio: 16.4, ackermannFactor: 0.84, speedSensitivity: 0.48),
                audio: AudioProfileSpec(baseNoteHz: 26, harmonicRichness: 0.70, exhaustDepth: 0.88, turboWhineGain: 0.30, hasExhaustPops: false)
            ),

            // 6. Electric Performance Sedan (Instant flat torque, single-speed/2-speed, heavy low CoG)
            VehiclePackageManifest(
                id: "voltara_e_pulse",
                name: "Pulse Dual-Motor GT",
                manufacturer: "Voltara",
                year: 2026,
                category: .electric,
                description: "Dual-motor AWD electric grand tourer with instant 850 Nm launch torque, zero shift interruption, and whisper-quiet whine.",
                priceCredits: 89_000,
                defaultPaint: RGBColor(r: 0.90, g: 0.92, b: 0.94),
                defaultFinish: .pearl,
                engine: EngineSpec(
                    configurationName: "Dual Permanent-Magnet EV",
                    cylinderCount: 0,
                    displacementLiters: 0.0,
                    induction: .electricMotor,
                    idleRPM: 0,
                    redlineRPM: 16500,
                    maxRPM: 17500,
                    engineBrakingFactor: 0.52, // Regenerative braking feel
                    flywheelInertiaKgM2: 0.10,
                    maxBoostBar: 0.0,
                    turboSpoolRate: 0.0,
                    optimalTempCelsius: 45,
                    overheatTempCelsius: 85,
                    fuelTankLiters: 95, // kWh equivalent energy gauge
                    baseFuelBurnLitersPer100Km: 18.0,
                    torqueCurve: [
                        TorquePoint(rpm: 0, torqueNm: 850),
                        TorquePoint(rpm: 4000, torqueNm: 850),
                        TorquePoint(rpm: 7500, torqueNm: 790),
                        TorquePoint(rpm: 11500, torqueNm: 610),
                        TorquePoint(rpm: 15000, torqueNm: 450),
                        TorquePoint(rpm: 17500, torqueNm: 340)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [9.0, 5.2], // 2-speed EV reduction gearbox
                    reverseRatio: 9.0,
                    finalDriveRatio: 1.0,
                    shiftDurationSeconds: 0.07,
                    hasPaddleShifters: false,
                    drivetrain: .awd,
                    awdFrontSplit: 0.44,
                    lsdLockingFactor: 0.60
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 48000,
                    rearSpringStiffnessNm: 52000,
                    frontDamperNsM: 3800,
                    rearDamperNsM: 4000,
                    antiRollStiffnessFront: 19000,
                    antiRollStiffnessRear: 18500,
                    restLengthMeters: 0.24,
                    maxTravelMeters: 0.13,
                    groundClearanceMeters: 0.125
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.35, tyreWidthMeters: 0.275, defaultCompound: .sportStreet, peakGripCoefficient: 1.15),
                brakes: BrakeSpec(maxBrakeTorqueNm: 8000, defaultFrontBias: 0.61, coolingRate: 0.90, handbrakeTorqueNm: 5000),
                aero: AeroSpec(dragCoefficientCd: 0.22, frontalAreaM2: 2.28, downforceCoefficientCl: 0.18),
                dimensions: DimensionsSpec(massKg: 2140, lengthMeters: 4.96, widthMeters: 1.96, heightMeters: 1.38, wheelbaseMeters: 2.90, frontTrackMeters: 1.66, rearTrackMeters: 1.65, cogHeightMeters: 0.40, frontWeightBias: 0.49),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 35, steeringRatio: 13.5, ackermannFactor: 0.76, speedSensitivity: 0.36),
                audio: AudioProfileSpec(baseNoteHz: 85, harmonicRichness: 0.16, exhaustDepth: 0.05, turboWhineGain: 0.80, hasExhaustPops: false),
                supportsBodyKits: true,
                supportsForcedInductionUpgrade: false
            ),

            // 7. Muscle Car (RWD Supercharged V8, huge torque, tail-happy)
            VehiclePackageManifest(
                id: "ironworks_vanguard_v8",
                name: "Vanguard Hellcat 6.2",
                manufacturer: "Ironworks",
                year: 2024,
                category: .muscleCar,
                description: "Brutal supercharged 6.2L pushrod V8 muscle coupe delivering ferocious rear-wheel burnout torque and rumble.",
                priceCredits: 74_000,
                defaultPaint: RGBColor(r: 0.09, g: 0.09, b: 0.11),
                defaultFinish: .gloss,
                engine: EngineSpec(
                    configurationName: "6.2L Supercharged V8",
                    cylinderCount: 8,
                    displacementLiters: 6.2,
                    induction: .supercharged,
                    idleRPM: 680,
                    redlineRPM: 6500,
                    maxRPM: 6800,
                    engineBrakingFactor: 0.35,
                    flywheelInertiaKgM2: 0.30,
                    maxBoostBar: 0.85,
                    turboSpoolRate: 9.0,
                    fuelTankLiters: 70,
                    baseFuelBurnLitersPer100Km: 16.2,
                    torqueCurve: [
                        TorquePoint(rpm: 680, torqueNm: 420),
                        TorquePoint(rpm: 2000, torqueNm: 740),
                        TorquePoint(rpm: 4000, torqueNm: 865),
                        TorquePoint(rpm: 5200, torqueNm: 840),
                        TorquePoint(rpm: 6300, torqueNm: 710),
                        TorquePoint(rpm: 6800, torqueNm: 610)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [3.01, 2.07, 1.43, 1.00, 0.84, 0.57],
                    reverseRatio: 3.28,
                    finalDriveRatio: 3.70,
                    shiftDurationSeconds: 0.21,
                    hasPaddleShifters: true,
                    drivetrain: .rwd,
                    awdFrontSplit: 0.0,
                    lsdLockingFactor: 0.62
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 44000,
                    rearSpringStiffnessNm: 41000,
                    frontDamperNsM: 3200,
                    rearDamperNsM: 3100,
                    antiRollStiffnessFront: 16000,
                    antiRollStiffnessRear: 13000,
                    restLengthMeters: 0.25,
                    maxTravelMeters: 0.14,
                    groundClearanceMeters: 0.135
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.345, tyreWidthMeters: 0.295, defaultCompound: .sportStreet, peakGripCoefficient: 1.09),
                brakes: BrakeSpec(maxBrakeTorqueNm: 7600, defaultFrontBias: 0.64, coolingRate: 0.78, handbrakeTorqueNm: 5400),
                aero: AeroSpec(dragCoefficientCd: 0.36, frontalAreaM2: 2.38, downforceCoefficientCl: 0.08),
                dimensions: DimensionsSpec(massKg: 1920, lengthMeters: 4.89, widthMeters: 1.94, heightMeters: 1.38, wheelbaseMeters: 2.91, frontTrackMeters: 1.62, rearTrackMeters: 1.63, cogHeightMeters: 0.50, frontWeightBias: 0.56),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 37, steeringRatio: 14.4, ackermannFactor: 0.76, speedSensitivity: 0.34),
                audio: AudioProfileSpec(baseNoteHz: 24, harmonicRichness: 0.92, exhaustDepth: 0.96, turboWhineGain: 0.55, hasExhaustPops: true)
            ),

            // 8. Hypercar (AWD Hybrid Twin-Turbo V8, 1000+ HP, extreme aero)
            VehiclePackageManifest(
                id: "aether_valkyr_hv",
                name: "Valkyr Hyperion",
                manufacturer: "Aether",
                year: 2026,
                category: .hypercar,
                description: "Carbon-monocoque twin-turbo V8 hypercar generating massive active downforce and blistering 350+ km/h acceleration.",
                priceCredits: 1_250_000,
                defaultPaint: RGBColor(r: 0.94, g: 0.52, b: 0.06),
                defaultFinish: .pearl,
                engine: EngineSpec(
                    configurationName: "4.0L Twin-Turbo V8",
                    cylinderCount: 8,
                    displacementLiters: 4.0,
                    induction: .twinTurbo,
                    idleRPM: 950,
                    redlineRPM: 8800,
                    maxRPM: 9200,
                    engineBrakingFactor: 0.42,
                    flywheelInertiaKgM2: 0.13,
                    maxBoostBar: 1.75,
                    turboSpoolRate: 4.8,
                    fuelTankLiters: 78,
                    baseFuelBurnLitersPer100Km: 17.8,
                    torqueCurve: [
                        TorquePoint(rpm: 950, torqueNm: 380),
                        TorquePoint(rpm: 3000, torqueNm: 760),
                        TorquePoint(rpm: 5500, torqueNm: 960),
                        TorquePoint(rpm: 7500, torqueNm: 930),
                        TorquePoint(rpm: 8600, torqueNm: 840),
                        TorquePoint(rpm: 9200, torqueNm: 720)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [3.20, 2.34, 1.78, 1.41, 1.16, 0.96, 0.79],
                    reverseRatio: 3.10,
                    finalDriveRatio: 3.55,
                    shiftDurationSeconds: 0.06,
                    hasPaddleShifters: true,
                    drivetrain: .awd,
                    awdFrontSplit: 0.28,
                    lsdLockingFactor: 0.78
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 88000,
                    rearSpringStiffnessNm: 92000,
                    frontDamperNsM: 5600,
                    rearDamperNsM: 5800,
                    antiRollStiffnessFront: 27000,
                    antiRollStiffnessRear: 27000,
                    restLengthMeters: 0.18,
                    maxTravelMeters: 0.09,
                    groundClearanceMeters: 0.092
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.345, tyreWidthMeters: 0.325, defaultCompound: .semiSlickTrack, peakGripCoefficient: 1.36),
                brakes: BrakeSpec(maxBrakeTorqueNm: 10800, defaultFrontBias: 0.59, coolingRate: 1.30, handbrakeTorqueNm: 5800),
                aero: AeroSpec(dragCoefficientCd: 0.35, frontalAreaM2: 1.94, downforceCoefficientCl: 1.35),
                dimensions: DimensionsSpec(massKg: 1340, lengthMeters: 4.58, widthMeters: 2.02, heightMeters: 1.12, wheelbaseMeters: 2.70, frontTrackMeters: 1.70, rearTrackMeters: 1.68, cogHeightMeters: 0.35, frontWeightBias: 0.43),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 31, steeringRatio: 11.4, ackermannFactor: 0.64, speedSensitivity: 0.44),
                audio: AudioProfileSpec(baseNoteHz: 42, harmonicRichness: 0.95, exhaustDepth: 0.88, turboWhineGain: 0.62, hasExhaustPops: true)
            ),

            // 9. Classic Car (1972 RWD mechanical feel, soft chassis, skinny tyres)
            VehiclePackageManifest(
                id: "britannia_heritage_gt",
                name: "Monarch 3.0 GT (1973)",
                manufacturer: "Britannia",
                year: 1973,
                category: .classic,
                description: "Analog 1970s grand tourer with carbureted straight-6 character, long steering ratio, and communicative body roll.",
                priceCredits: 58_000,
                defaultPaint: .britishRacingGreen,
                defaultFinish: .gloss,
                engine: EngineSpec(
                    configurationName: "3.0L Carbureted I6",
                    cylinderCount: 6,
                    displacementLiters: 3.0,
                    induction: .naturallyAspirated,
                    idleRPM: 850,
                    redlineRPM: 6400,
                    maxRPM: 6700,
                    engineBrakingFactor: 0.28,
                    flywheelInertiaKgM2: 0.24,
                    maxBoostBar: 0.0,
                    turboSpoolRate: 0.0,
                    fuelTankLiters: 65,
                    baseFuelBurnLitersPer100Km: 12.2,
                    torqueCurve: [
                        TorquePoint(rpm: 850, torqueNm: 145),
                        TorquePoint(rpm: 2200, torqueNm: 230),
                        TorquePoint(rpm: 4000, torqueNm: 265),
                        TorquePoint(rpm: 5600, torqueNm: 250),
                        TorquePoint(rpm: 6700, torqueNm: 205)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [3.36, 2.10, 1.38, 1.00, 0.82],
                    reverseRatio: 3.40,
                    finalDriveRatio: 3.64,
                    shiftDurationSeconds: 0.34,
                    hasPaddleShifters: false,
                    drivetrain: .rwd,
                    awdFrontSplit: 0.0,
                    lsdLockingFactor: 0.20
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 24000,
                    rearSpringStiffnessNm: 23000,
                    frontDamperNsM: 1950,
                    rearDamperNsM: 1900,
                    antiRollStiffnessFront: 8000,
                    antiRollStiffnessRear: 7000,
                    restLengthMeters: 0.29,
                    maxTravelMeters: 0.16,
                    groundClearanceMeters: 0.15
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.32, tyreWidthMeters: 0.195, defaultCompound: .ecoAllSeason, peakGripCoefficient: 0.89),
                brakes: BrakeSpec(maxBrakeTorqueNm: 4100, defaultFrontBias: 0.65, coolingRate: 0.50, handbrakeTorqueNm: 3800),
                aero: AeroSpec(dragCoefficientCd: 0.39, frontalAreaM2: 1.98, downforceCoefficientCl: 0.0),
                dimensions: DimensionsSpec(massKg: 1180, lengthMeters: 4.35, widthMeters: 1.72, heightMeters: 1.33, wheelbaseMeters: 2.52, frontTrackMeters: 1.44, rearTrackMeters: 1.43, cogHeightMeters: 0.47, frontWeightBias: 0.53),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 41, steeringRatio: 17.2, ackermannFactor: 0.82, speedSensitivity: 0.22),
                audio: AudioProfileSpec(baseNoteHz: 29, harmonicRichness: 0.88, exhaustDepth: 0.78, turboWhineGain: 0.0, hasExhaustPops: true)
            ),

            // 10. Pickup Truck (4WD Heavy Utility)
            VehiclePackageManifest(
                id: "ironworks_ridgeback_4wd",
                name: "Ridgeback Raptor V6",
                manufacturer: "Ironworks",
                year: 2025,
                category: .pickupTruck,
                description: "Baja-bred 4WD performance pickup truck built to soak up ruts, gravel, and heavy loads with ease.",
                priceCredits: 68_000,
                defaultPaint: RGBColor(r: 0.24, g: 0.34, b: 0.48),
                defaultFinish: .metallic,
                engine: EngineSpec(
                    configurationName: "3.5L EcoBoost V6",
                    cylinderCount: 6,
                    displacementLiters: 3.5,
                    induction: .twinTurbo,
                    idleRPM: 680,
                    redlineRPM: 6000,
                    maxRPM: 6300,
                    engineBrakingFactor: 0.33,
                    flywheelInertiaKgM2: 0.32,
                    maxBoostBar: 1.30,
                    turboSpoolRate: 3.2,
                    fuelTankLiters: 110,
                    baseFuelBurnLitersPer100Km: 15.0,
                    torqueCurve: [
                        TorquePoint(rpm: 680, torqueNm: 350),
                        TorquePoint(rpm: 2000, torqueNm: 630),
                        TorquePoint(rpm: 3500, torqueNm: 690),
                        TorquePoint(rpm: 5000, torqueNm: 615),
                        TorquePoint(rpm: 6300, torqueNm: 450)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [4.70, 2.99, 2.15, 1.77, 1.52, 1.28, 1.00, 0.85],
                    reverseRatio: 4.86,
                    finalDriveRatio: 4.10,
                    shiftDurationSeconds: 0.26,
                    hasPaddleShifters: true,
                    drivetrain: .fourWD,
                    awdFrontSplit: 0.45,
                    lsdLockingFactor: 0.80
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 32000,
                    rearSpringStiffnessNm: 34000,
                    frontDamperNsM: 2800,
                    rearDamperNsM: 2900,
                    antiRollStiffnessFront: 9500,
                    antiRollStiffnessRear: 8500,
                    restLengthMeters: 0.40,
                    maxTravelMeters: 0.26,
                    groundClearanceMeters: 0.28
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.43, tyreWidthMeters: 0.315, defaultCompound: .offroadAllTerrain, peakGripCoefficient: 0.93),
                brakes: BrakeSpec(maxBrakeTorqueNm: 6800, defaultFrontBias: 0.68, coolingRate: 0.65, handbrakeTorqueNm: 5400),
                aero: AeroSpec(dragCoefficientCd: 0.43, frontalAreaM2: 3.10, downforceCoefficientCl: 0.0),
                dimensions: DimensionsSpec(massKg: 2620, lengthMeters: 5.55, widthMeters: 2.08, heightMeters: 1.98, wheelbaseMeters: 3.35, frontTrackMeters: 1.78, rearTrackMeters: 1.78, cogHeightMeters: 0.72, frontWeightBias: 0.58),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 36, steeringRatio: 16.8, ackermannFactor: 0.86, speedSensitivity: 0.45),
                audio: AudioProfileSpec(baseNoteHz: 25, harmonicRichness: 0.74, exhaustDepth: 0.86, turboWhineGain: 0.40, hasExhaustPops: false)
            ),

            // 11. Track-Focused Car
            VehiclePackageManifest(
                id: "takeda_apex_gt3",
                name: "Apex GT3 RS",
                manufacturer: "Takeda",
                year: 2025,
                category: .trackFocused,
                description: "9,000 RPM track weapon with swan-neck aero, stiff coilovers, and telepathic steering feedback.",
                priceCredits: 295_000,
                defaultPaint: RGBColor(r: 0.92, g: 0.74, b: 0.12),
                defaultFinish: .gloss,
                engine: EngineSpec(
                    configurationName: "4.0L Flat-6 Motorsport",
                    cylinderCount: 6,
                    displacementLiters: 4.0,
                    induction: .naturallyAspirated,
                    idleRPM: 1000,
                    redlineRPM: 8900,
                    maxRPM: 9100,
                    engineBrakingFactor: 0.46,
                    flywheelInertiaKgM2: 0.12,
                    maxBoostBar: 0.0,
                    turboSpoolRate: 0.0,
                    fuelTankLiters: 64,
                    baseFuelBurnLitersPer100Km: 15.0,
                    torqueCurve: [
                        TorquePoint(rpm: 1000, torqueNm: 220),
                        TorquePoint(rpm: 3500, torqueNm: 385),
                        TorquePoint(rpm: 6250, torqueNm: 470),
                        TorquePoint(rpm: 8200, torqueNm: 455),
                        TorquePoint(rpm: 9100, torqueNm: 410)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [3.75, 2.38, 1.72, 1.34, 1.11, 0.94, 0.81],
                    reverseRatio: 3.30,
                    finalDriveRatio: 4.19,
                    shiftDurationSeconds: 0.055,
                    hasPaddleShifters: true,
                    drivetrain: .rwd,
                    awdFrontSplit: 0.0,
                    lsdLockingFactor: 0.75
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 85000,
                    rearSpringStiffnessNm: 90000,
                    frontDamperNsM: 5400,
                    rearDamperNsM: 5600,
                    antiRollStiffnessFront: 26000,
                    antiRollStiffnessRear: 25500,
                    restLengthMeters: 0.19,
                    maxTravelMeters: 0.095,
                    groundClearanceMeters: 0.095
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.34, tyreWidthMeters: 0.315, defaultCompound: .semiSlickTrack, peakGripCoefficient: 1.35),
                brakes: BrakeSpec(maxBrakeTorqueNm: 9800, defaultFrontBias: 0.61, coolingRate: 1.25, handbrakeTorqueNm: 5400),
                aero: AeroSpec(dragCoefficientCd: 0.37, frontalAreaM2: 2.02, downforceCoefficientCl: 1.25),
                dimensions: DimensionsSpec(massKg: 1380, lengthMeters: 4.57, widthMeters: 1.90, heightMeters: 1.28, wheelbaseMeters: 2.46, frontTrackMeters: 1.60, rearTrackMeters: 1.58, cogHeightMeters: 0.38, frontWeightBias: 0.39),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 34, steeringRatio: 11.6, ackermannFactor: 0.65, speedSensitivity: 0.40),
                audio: AudioProfileSpec(baseNoteHz: 44, harmonicRichness: 0.94, exhaustDepth: 0.82, turboWhineGain: 0.0, hasExhaustPops: true)
            ),

            // 12. Luxury SUV
            VehiclePackageManifest(
                id: "valerion_sovereign_v8",
                name: "Sovereign V8 Autobiography",
                manufacturer: "Valerion",
                year: 2025,
                category: .luxurySUV,
                description: "Plush twin-turbo V8 flagship SUV combining effortless highway poise with air-suspension body control.",
                priceCredits: 128_000,
                defaultPaint: RGBColor(r: 0.11, g: 0.14, b: 0.22),
                defaultFinish: .metallic,
                engine: EngineSpec(
                    configurationName: "4.4L Twin-Turbo V8",
                    cylinderCount: 8,
                    displacementLiters: 4.4,
                    induction: .twinTurbo,
                    idleRPM: 620,
                    redlineRPM: 6400,
                    maxRPM: 6700,
                    engineBrakingFactor: 0.26,
                    flywheelInertiaKgM2: 0.31,
                    maxBoostBar: 1.20,
                    turboSpoolRate: 3.8,
                    fuelTankLiters: 90,
                    baseFuelBurnLitersPer100Km: 13.8,
                    torqueCurve: [
                        TorquePoint(rpm: 620, torqueNm: 380),
                        TorquePoint(rpm: 1800, torqueNm: 750),
                        TorquePoint(rpm: 4000, torqueNm: 760),
                        TorquePoint(rpm: 5600, torqueNm: 680),
                        TorquePoint(rpm: 6700, torqueNm: 520)
                    ]
                ),
                transmission: TransmissionSpec(
                    gearRatios: [4.71, 3.14, 2.11, 1.67, 1.29, 1.00, 0.84, 0.67],
                    reverseRatio: 3.30,
                    finalDriveRatio: 3.31,
                    shiftDurationSeconds: 0.18,
                    hasPaddleShifters: true,
                    drivetrain: .awd,
                    awdFrontSplit: 0.45,
                    lsdLockingFactor: 0.45
                ),
                suspension: SuspensionSpec(
                    frontSpringStiffnessNm: 35000,
                    rearSpringStiffnessNm: 36000,
                    frontDamperNsM: 3200,
                    rearDamperNsM: 3300,
                    antiRollStiffnessFront: 14500,
                    antiRollStiffnessRear: 14000,
                    restLengthMeters: 0.34,
                    maxTravelMeters: 0.20,
                    groundClearanceMeters: 0.21
                ),
                tyres: TyreSpec(wheelRadiusMeters: 0.395, tyreWidthMeters: 0.285, defaultCompound: .sportStreet, peakGripCoefficient: 1.02),
                brakes: BrakeSpec(maxBrakeTorqueNm: 7800, defaultFrontBias: 0.65, coolingRate: 0.72, handbrakeTorqueNm: 5000),
                aero: AeroSpec(dragCoefficientCd: 0.35, frontalAreaM2: 2.95, downforceCoefficientCl: 0.04),
                dimensions: DimensionsSpec(massKg: 2560, lengthMeters: 5.05, widthMeters: 2.04, heightMeters: 1.87, wheelbaseMeters: 3.00, frontTrackMeters: 1.70, rearTrackMeters: 1.71, cogHeightMeters: 0.68, frontWeightBias: 0.53),
                steering: SteeringSpec(maxWheelSteerAngleDegrees: 38, steeringRatio: 15.2, ackermannFactor: 0.80, speedSensitivity: 0.44),
                audio: AudioProfileSpec(baseNoteHz: 23, harmonicRichness: 0.72, exhaustDepth: 0.82, turboWhineGain: 0.25, hasExhaustPops: false)
            )
        ]
    }
}

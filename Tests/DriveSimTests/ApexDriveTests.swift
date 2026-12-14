#if canImport(XCTest)
import XCTest
import simd
@testable import DriveSimCore
@testable import DriveSimVehicles
@testable import DriveSimPhysics
@testable import DriveSimInput
@testable import DriveSimRender

final class ApexDriveTests: XCTestCase {

    func testStarterFleetAndCategories() throws {
        let fleet = VehicleRegistry.shared.allVehicles()
        XCTAssertGreaterThanOrEqual(fleet.count, 10)
        XCTAssertNotNil(VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs"))
        XCTAssertNotNil(VehicleRegistry.shared.vehicle(id: "corsa_bellini_v10"))
        XCTAssertNotNil(VehicleRegistry.shared.vehicle(id: "nordvik_terra_4x4"))
        XCTAssertNotNil(VehicleRegistry.shared.vehicle(id: "voltara_e_pulse"))
        for v in fleet {
            try VehicleRegistry.shared.validate(v, packageDirectory: nil)
        }
    }

    func testExternalVehiclePackageValidationAndLoading() async throws {
        let cwdVehicles = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Vehicles")
        let loaded = try await VehicleRegistry.shared.loadExternalPackages(from: cwdVehicles)
        XCTAssertGreaterThanOrEqual(loaded, 1)
        XCTAssertNotNil(VehicleRegistry.shared.vehicle(id: "solaris_vx_sedan"))

        // Verify validator rejects broken RPM order
        var broken = VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs")!
        broken.engine.idleRPM = 8000
        XCTAssertThrowsError(try VehicleRegistry.shared.validate(broken, packageDirectory: nil))

        // Verify validator rejects missing external asset path
        var missingAsset = VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs")!
        missingAsset.assets.exteriorModel = "non_existent_car.usdz"
        XCTAssertThrowsError(try VehicleRegistry.shared.validate(missingAsset, packageDirectory: cwdVehicles))
    }

    func testUpgradesActuallyModifyPhysicsSpecs() {
        let baseManifest = VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs")!
        let stock = ResolvedVehicleSpec(manifest: baseManifest, customisation: VehicleCustomisation(), upgrades: VehicleUpgrades())

        var custom = VehicleCustomisation()
        custom.tyreCompound = .semiSlickTrack
        custom.tyreWidthScale = 1.20
        custom.rearSpoilerLevel = 3
        custom.rideHeightOffsetMeters = -0.03

        var upg = VehicleUpgrades()
        upg.ecuStage = 3
        upg.forcedInductionStage = 2
        upg.weightReductionStage = 3
        upg.brakeStage = 2

        let tuned = ResolvedVehicleSpec(manifest: baseManifest, customisation: custom, upgrades: upg)

        XCTAssertGreaterThan(tuned.estimatedHorsepower, stock.estimatedHorsepower * 1.35)
        XCTAssertLessThan(tuned.effectiveMassKg, stock.effectiveMassKg * 0.90)
        XCTAssertGreaterThan(tuned.effectivePeakGrip, stock.effectivePeakGrip * 1.15)
        XCTAssertGreaterThan(tuned.effectiveBrakeTorqueNm, stock.effectiveBrakeTorqueNm * 1.30)
        XCTAssertGreaterThan(tuned.effectiveDownforceCl, stock.effectiveDownforceCl + 0.5)
        XCTAssertLessThan(tuned.effectiveGroundClearanceM, stock.effectiveGroundClearanceM)
    }

    func testAccelerationAndAutomaticShifting() {
        let manifest = VehicleRegistry.shared.vehicle(id: "valerion_strada_320")!
        let spec = ResolvedVehicleSpec(manifest: manifest, customisation: VehicleCustomisation(), upgrades: VehicleUpgrades())
        let engine = VehicleDynamicsEngine(spec: spec)
        engine.accessories.parkingBrakeOn = false
        let settings = SimSettings()
        let surface = FlatTestSurface(surface: .dryAsphalt)

        var controls = VehicleControlInputs()
        controls.throttle = 1.0

        for _ in 0..<(120 * 6) {
            engine.step(dt: 1.0 / 120.0, controls: controls, steeringNormalized: 0, steeringWheelAngleDeg: 0, settings: settings, world: surface, weatherWetness: 0)
        }

        XCTAssertGreaterThan(engine.telemetry.speedKmh, 95.0, "Sports sedan should exceed 95 km/h in 6s")
        XCTAssertGreaterThanOrEqual(engine.telemetry.currentGear, 2, "Automatic transmission should upshift")
        XCTAssertGreaterThan(engine.telemetry.boostBar, 0.2, "Turbocharged engine should build boost")
        XCTAssertLessThan(engine.telemetry.fuelLiters, manifest.engine.fuelTankLiters, "Fuel should be consumed")
    }

    func testDrivetrainAndCategoryHandlingDifferences() {
        let suv = VehicleRegistry.shared.vehicle(id: "nordvik_terra_4x4")!
        let supercar = VehicleRegistry.shared.vehicle(id: "corsa_bellini_v10")!

        let suvEngine = VehicleDynamicsEngine(spec: ResolvedVehicleSpec(manifest: suv, customisation: VehicleCustomisation(), upgrades: VehicleUpgrades()))
        let superEngine = VehicleDynamicsEngine(spec: ResolvedVehicleSpec(manifest: supercar, customisation: VehicleCustomisation(), upgrades: VehicleUpgrades()))
        suvEngine.accessories.parkingBrakeOn = false
        superEngine.accessories.parkingBrakeOn = false

        let settings = SimSettings()
        let surface = FlatTestSurface(surface: .dryAsphalt)
        var controls = VehicleControlInputs()
        controls.throttle = 0.75

        // Accelerate and turn simultaneously to compare body roll & acceleration
        for _ in 0..<(120 * 3) {
            suvEngine.step(dt: 1.0 / 120.0, controls: controls, steeringNormalized: 0.45, steeringWheelAngleDeg: 180, settings: settings, world: surface, weatherWetness: 0)
            superEngine.step(dt: 1.0 / 120.0, controls: controls, steeringNormalized: 0.45, steeringWheelAngleDeg: 180, settings: settings, world: surface, weatherWetness: 0)
        }

        XCTAssertGreaterThan(abs(suvEngine.telemetry.rollRadians), abs(superEngine.telemetry.rollRadians), "Heavy tall SUV must roll noticeably more than a stiff low supercar")
        XCTAssertGreaterThan(superEngine.telemetry.speedKmh, suvEngine.telemetry.speedKmh, "Supercar must out-accelerate heavy SUV")
    }

    func testABSPreventsLockupAndWetRoadIncreasesStoppingDistance() {
        func measureStopDistance(absEnabled: Bool, wetness: Float) -> Float {
            let manifest = VehicleRegistry.shared.vehicle(id: "takeda_brz_coupe")!
            let engine = VehicleDynamicsEngine(spec: ResolvedVehicleSpec(manifest: manifest, customisation: VehicleCustomisation(), upgrades: VehicleUpgrades()))
            engine.accessories.parkingBrakeOn = false
            var settings = SimSettings()
            settings.absEnabled = absEnabled
            let surface = FlatTestSurface(surface: .dryAsphalt)

            var accel = VehicleControlInputs()
            accel.throttle = 1.0
            while engine.telemetry.speedKmh < 85.0 {
                engine.step(dt: 1.0 / 120.0, controls: accel, steeringNormalized: 0, steeringWheelAngleDeg: 0, settings: settings, world: surface, weatherWetness: 0)
            }

            let startZ = engine.position.z
            var brake = VehicleControlInputs()
            brake.brake = 1.0
            var sawLock = false
            var sawABS = false
            for _ in 0..<(120 * 7) {
                engine.step(dt: 1.0 / 120.0, controls: brake, steeringNormalized: 0, steeringWheelAngleDeg: 0, settings: settings, world: surface, weatherWetness: wetness)
                if engine.wheels.contains(where: { $0.isLocked }) { sawLock = true }
                if engine.telemetry.absActive { sawABS = true }
                if engine.telemetry.speedMps < 0.4 { break }
            }
            if absEnabled && wetness == 0 {
                XCTAssertTrue(sawABS, "ABS should activate under full panic braking")
            }
            if !absEnabled && wetness == 0 {
                XCTAssertTrue(sawLock, "Wheels should lock under full braking when ABS is disabled")
            }
            return engine.position.z - startZ
        }

        let dryABSDist = measureStopDistance(absEnabled: true, wetness: 0)
        _ = measureStopDistance(absEnabled: false, wetness: 0)
        let wetABSDist = measureStopDistance(absEnabled: true, wetness: 1.0)
        XCTAssertGreaterThan(wetABSDist, dryABSDist * 1.15, "Wet road must significantly increase braking distance")
    }

    func testContinuousSteeringWheelUnwrapAndReturnToCenter() {
        var steer = SteeringController()
        let spec = VehicleRegistry.shared.vehicle(id: "takeda_brz_coupe")!.steering
        let settings = SimSettings()

        // Drag continuously past -pi/+pi boundary (360+ degrees clockwise)
        steer.beginWheelGrab(dxFromCenter: 0, dyFromCenter: -80)
        for step in 1...48 {
            let theta = -Float.pi * 0.5 - Float(step) * (2.0 * Float.pi / 32.0) // 1.5 full turns
            steer.updateWheelGrab(
                dxFromCenter: cos(theta) * 80,
                dyFromCenter: sin(theta) * 80,
                spec: spec,
                sensitivity: 1.0,
                dt: 1.0 / 60.0
            )
        }
        let turnedAngle = steer.wheelAngleDegrees
        XCTAssertGreaterThan(abs(turnedAngle), 360.0, "Virtual steering wheel must support smooth multi-turn lock beyond 360 deg without wrapping")

        steer.endWheelGrab()
        for _ in 0..<(60 * 3) {
            steer.step(
                dt: 1.0 / 60.0,
                mode: .virtualWheel,
                digitalLeft: false,
                digitalRight: false,
                analogAxis: 0,
                vehicleSpeedMps: 18.0,
                frontSlipRatio: 0,
                rearSlipAngleRad: 0,
                onKerbOrRough: false,
                collisionImpulse: 0,
                spec: spec,
                settings: settings
            )
        }
        XCTAssertLessThan(abs(steer.wheelAngleDegrees), 5.0, "Steering wheel should smoothly return to center at driving speed")
    }

    func testSaveLoadRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ApexDriveSaveTest-\(UUID().uuidString)")
        let store = SaveStore(directory: tmpDir)
        var save = PlayerSaveData()
        save.credits = 999_000
        save.selectedVehicleID = "corsa_bellini_v10"
        save.unlockedVehicleIDs.insert("corsa_bellini_v10")
        save.settings.absEnabled = false
        try store.save(save)

        let loaded = try store.load()
        XCTAssertEqual(loaded, save)
        try? FileManager.default.removeItem(at: tmpDir)
    }

    func testWorldTrafficAndSignals() {
        let world = DrivingWorld()
        XCTAssertFalse(world.trafficAgents.isEmpty)
        let initialPos = world.trafficAgents[0].position
        for _ in 0..<120 {
            world.step(dt: 1.0 / 60.0, playerPosition: SIMD3<Float>(500, 0, 500), trafficDensity: 0.6)
        }
        XCTAssertNotEqual(world.trafficAgents[0].position, initialPos)
    }
}
#endif

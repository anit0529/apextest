import Foundation
import simd
import DriveSimCore
import DriveSimVehicles
import DriveSimPhysics
import DriveSimInput
import DriveSimRender

struct QAFailure: Error, CustomStringConvertible {
    let description: String
}

func check(_ condition: Bool, _ message: String) throws {
    if !condition {
        throw QAFailure(description: message)
    }
}

@main
struct ApexDriveQARunner {
    static func main() async {
        var passed = 0
        var failed = 0

        func run(_ name: String, _ block: () async throws -> Void) async {
            do {
                try await block()
                print("PASS: \(name)")
                passed += 1
            } catch {
                print("FAIL: \(name) -> \(error)")
                failed += 1
            }
        }

        await run("Starter Fleet & Category Validation") {
            let fleet = VehicleRegistry.shared.allVehicles()
            try check(fleet.count >= 10, "Expected >= 10 vehicles, got \(fleet.count)")
            try check(VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs") != nil, "Missing kuroda_civis_rs")
            try check(VehicleRegistry.shared.vehicle(id: "corsa_bellini_v10") != nil, "Missing corsa_bellini_v10")
            try check(VehicleRegistry.shared.vehicle(id: "nordvik_terra_4x4") != nil, "Missing nordvik_terra_4x4")
            try check(VehicleRegistry.shared.vehicle(id: "voltara_e_pulse") != nil, "Missing voltara_e_pulse")
            for v in fleet {
                try VehicleRegistry.shared.validate(v, packageDirectory: nil)
            }
        }

        await run("External Vehicle Package Loading & Strict Validation") {
            let cwdVehicles = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Vehicles")
            let loaded = try await VehicleRegistry.shared.loadExternalPackages(from: cwdVehicles)
            try check(loaded >= 1, "Expected >= 1 external vehicle package")
            try check(VehicleRegistry.shared.vehicle(id: "solaris_vx_sedan") != nil, "Missing solaris_vx_sedan")

            var broken = VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs")!
            broken.engine.idleRPM = 8000
            do {
                try VehicleRegistry.shared.validate(broken, packageDirectory: nil)
                throw QAFailure(description: "Validator should reject invalid RPM bounds")
            } catch SimError.invalidVehiclePackage {}

            var missingAsset = VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs")!
            missingAsset.assets.exteriorModel = "non_existent_car.usdz"
            do {
                try VehicleRegistry.shared.validate(missingAsset, packageDirectory: cwdVehicles)
                throw QAFailure(description: "Validator should reject missing external assets")
            } catch SimError.missingAsset {}
        }

        await run("Upgrades & Customisation Physics Consequences") {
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
            try check(tuned.estimatedHorsepower > stock.estimatedHorsepower * 1.35, "Expected >35% HP gain")
            try check(tuned.effectiveMassKg < stock.effectiveMassKg * 0.90, "Expected >10% weight reduction")
            try check(tuned.effectivePeakGrip > stock.effectivePeakGrip * 1.15, "Expected grip gain")
            try check(tuned.effectiveBrakeTorqueNm > stock.effectiveBrakeTorqueNm * 1.30, "Expected brake torque gain")
            try check(tuned.effectiveDownforceCl > stock.effectiveDownforceCl + 0.5, "Expected aero downforce gain")
            try check(tuned.effectiveGroundClearanceM < stock.effectiveGroundClearanceM, "Expected lower ride height")
        }

        await run("Engine Torque, Boost, Fuel & Automatic Shifting") {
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
            try check(engine.telemetry.speedKmh > 95.0, "Expected >95 km/h, got \(engine.telemetry.speedKmh)")
            try check(engine.telemetry.currentGear >= 2, "Expected upshift >= 2")
            try check(engine.telemetry.boostBar > 0.2, "Expected boost > 0.2 bar")
            try check(engine.telemetry.fuelLiters < manifest.engine.fuelTankLiters, "Expected fuel consumption")
        }

        await run("SUV vs Supercar Physics Differentiation") {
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
            for _ in 0..<(120 * 3) {
                suvEngine.step(dt: 1.0 / 120.0, controls: controls, steeringNormalized: 0.45, steeringWheelAngleDeg: 180, settings: settings, world: surface, weatherWetness: 0)
                superEngine.step(dt: 1.0 / 120.0, controls: controls, steeringNormalized: 0.45, steeringWheelAngleDeg: 180, settings: settings, world: surface, weatherWetness: 0)
            }
            try check(abs(suvEngine.telemetry.rollRadians) > abs(superEngine.telemetry.rollRadians), "SUV must roll more than supercar")
            try check(superEngine.telemetry.speedKmh > suvEngine.telemetry.speedKmh, "Supercar must out-accelerate heavy SUV")
        }

        await run("ABS Lockup Prevention & Wet Braking Distance") {
            func stopDist(absEnabled: Bool, wetness: Float) throws -> Float {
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
                    try check(sawABS, "ABS should activate under full panic braking")
                }
                if !absEnabled && wetness == 0 {
                    try check(sawLock, "Wheels should lock when ABS is disabled")
                }
                return engine.position.z - startZ
            }

            let dryDist = try stopDist(absEnabled: true, wetness: 0)
            _ = try stopDist(absEnabled: false, wetness: 0)
            let wetDist = try stopDist(absEnabled: true, wetness: 1.0)
            try check(wetDist > dryDist * 1.15, "Wet road must increase braking distance (dry=\(dryDist), wet=\(wetDist))")
        }

        await run("Continuous Steering Wheel Multi-Turn Unwrap & Return-to-Center") {
            var steer = SteeringController()
            let spec = VehicleRegistry.shared.vehicle(id: "takeda_brz_coupe")!.steering
            let settings = SimSettings()

            steer.beginWheelGrab(dxFromCenter: 0, dyFromCenter: -80)
            for step in 1...48 {
                let theta = -Float.pi * 0.5 - Float(step) * (2.0 * Float.pi / 32.0)
                steer.updateWheelGrab(
                    dxFromCenter: cos(theta) * 80,
                    dyFromCenter: sin(theta) * 80,
                    spec: spec,
                    sensitivity: 1.0,
                    dt: 1.0 / 60.0
                )
            }
            try check(abs(steer.wheelAngleDegrees) > 360.0, "Wheel should rotate smoothly beyond 360 deg without wrap flip")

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
            try check(abs(steer.wheelAngleDegrees) < 5.0, "Wheel should return smoothly to center at speed")
        }

        await run("Save & Load Persistence Round-Trip") {
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("ApexDriveSaveTest-\(UUID().uuidString)")
            let store = SaveStore(directory: tmpDir)
            var save = PlayerSaveData()
            save.credits = 999_000
            save.selectedVehicleID = "corsa_bellini_v10"
            save.unlockedVehicleIDs.insert("corsa_bellini_v10")
            save.settings.absEnabled = false
            try store.save(save)
            let loaded = try store.load()
            try check(loaded == save, "Loaded save did not match saved state")
            try? FileManager.default.removeItem(at: tmpDir)
        }

        await run("World Traffic, Signals, Hills & Weather Wetness") {
            let world = DrivingWorld()
            try check(!world.trafficAgents.isEmpty, "Traffic should spawn")
            let initialPos = world.trafficAgents[0].position
            world.weather = .rain
            for _ in 0..<120 {
                world.step(dt: 1.0 / 60.0, playerPosition: SIMD3<Float>(500, 0, 500), trafficDensity: 0.6)
            }
            try check(world.trafficAgents[0].position != initialPos, "Traffic vehicles should move")
            try check(world.roadWetness > 0.05, "Rain should wet the road surface")
            let mtnSample = world.sampleGround(atXZ: world.mountainCenterXZ, weatherWetness: 0)
            try check(mtnSample.height > 10.0, "Mountain peak should have real elevation")
        }

        await run("Manual Clutch Stall & FWD vs RWD Wheel Torque") {
            let fwdCar = VehicleRegistry.shared.vehicle(id: "kuroda_civis_rs")!
            let rwdCar = VehicleRegistry.shared.vehicle(id: "takeda_brz_coupe")!
            let fwdEng = VehicleDynamicsEngine(spec: ResolvedVehicleSpec(manifest: fwdCar, customisation: VehicleCustomisation(), upgrades: VehicleUpgrades()))
            let rwdEng = VehicleDynamicsEngine(spec: ResolvedVehicleSpec(manifest: rwdCar, customisation: VehicleCustomisation(), upgrades: VehicleUpgrades()))
            fwdEng.accessories.parkingBrakeOn = false
            rwdEng.accessories.parkingBrakeOn = false

            var manualSettings = SimSettings()
            manualSettings.transmission = .manualWithClutch
            manualSettings.tractionControlEnabled = false
            let surface = FlatTestSurface(surface: .dryAsphalt)

            var c = VehicleControlInputs()
            c.throttle = 1.0
            c.clutch = 0.0
            for _ in 0..<24 {
                fwdEng.step(dt: 1.0 / 120.0, controls: c, steeringNormalized: 0, steeringWheelAngleDeg: 0, settings: manualSettings, world: surface, weatherWetness: 0)
                rwdEng.step(dt: 1.0 / 120.0, controls: c, steeringNormalized: 0, steeringWheelAngleDeg: 0, settings: manualSettings, world: surface, weatherWetness: 0)
            }
            // FWD front wheels spin faster than rear; RWD rear wheels spin faster than front
            try check(fwdEng.wheels[0].angularVelocityRadPerSec > fwdEng.wheels[2].angularVelocityRadPerSec, "FWD should drive front wheels")
            try check(rwdEng.wheels[2].angularVelocityRadPerSec > rwdEng.wheels[0].angularVelocityRadPerSec, "RWD should drive rear wheels")
        }

        print("SUMMARY: \(passed) passed, \(failed) failed")
        if failed > 0 {
            exit(1)
        }
    }
}

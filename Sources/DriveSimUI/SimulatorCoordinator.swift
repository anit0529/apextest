import Foundation
import Combine
import simd
#if os(iOS)
import QuartzCore
#endif
import DriveSimCore
import DriveSimVehicles
import DriveSimPhysics
import DriveSimInput
import DriveSimAudio
import DriveSimRender

public enum AppScreen: String, CaseIterable, Sendable {
    case mainMenu
    case driving
    case garage
    case collection
    case customisation
    case tuning
    case mapsAndModes
    case drivingSchool
    case settings
}

@MainActor
public final class SimulatorCoordinator: ObservableObject {
    @Published public var currentScreen: AppScreen = .mainMenu
    @Published public var saveData: PlayerSaveData
    @Published public var activeMode: GameModeType = .freeRoam
    @Published public var activeLesson: DrivingLesson?
    @Published public var telemetry = VehicleTelemetry()
    @Published public var accessories = VehicleAccessoryState()
    @Published public var ffb = FFBFeedback.zero
    @Published public var cameraMode: CameraMode = .thirdPersonChase
    @Published public var weather: WeatherCondition = .clear
    @Published public var timeOfDayHours: Float = 14.5
    @Published public var autoTimeCycle: Bool = true
    @Published public var statusBanner: String?
    @Published public var challengeTimerSeconds: Double = 0
    @Published public var currentLapTimeSeconds: Double = 0
    @Published public var lastLapTimeSeconds: Double?
    @Published public var availableVehicles: [VehiclePackageManifest] = []
    @Published public var activeQualityProfile: QualityProfile = QualityProfile.profile(for: .balanced, device: DeviceClass.current)

    public let saveStore: SaveStore
    public let registry = VehicleRegistry.shared
    public let inputManager = InputManager()
    public let audioEngine = ProceduralAudioEngine()
    public let world = DrivingWorld()
    public let sceneController = SimulatorSceneController()
    public private(set) var physicsEngine: VehicleDynamicsEngine
    public var steeringController = SteeringController()

    private var timer: Timer?
    #if os(iOS)
    private var displayLink: CADisplayLink?
    #endif
    private var lastFrameDate = Date()
    private var lastThermalCheckDate = Date()
    private var physicsAccumulator: Float = 0
    private let fixedPhysicsDt: Float = 1.0 / 120.0
    private var lastTrackHalfSign: Float = 1.0
    private var bannerClearDate: Date?

    public init(saveStore: SaveStore = SaveStore()) {
        self.saveStore = saveStore
        let loaded = (try? saveStore.load()) ?? PlayerSaveData()
        self.saveData = loaded

        let initialVehicles = registry.allVehicles()
        self.availableVehicles = initialVehicles
        let selectedManifest = registry.vehicle(id: loaded.selectedVehicleID) ?? initialVehicles[0]
        let record = loaded.ownedVehicles[selectedManifest.id] ?? VehicleSaveRecord(
            vehicleID: selectedManifest.id,
            customisation: VehicleCustomisation(
                paintColor: selectedManifest.defaultPaint,
                paintFinish: selectedManifest.defaultFinish,
                tyreCompound: selectedManifest.tyres.defaultCompound
            )
        )
        let resolved = ResolvedVehicleSpec(manifest: selectedManifest, customisation: record.customisation, upgrades: record.upgrades)
        self.physicsEngine = VehicleDynamicsEngine(spec: resolved)
        let initialProfile = QualityProfile.profile(for: loaded.settings.graphicsPreset, device: DeviceClass.current)
            .thermallyScaled(thermalLevel: DeviceHealth.thermalLevel)
        self.activeQualityProfile = initialProfile
        self.sceneController.rebuildVehicle(spec: resolved)
        self.sceneController.applyQualityProfile(initialProfile)
        self.world.rebuildTraffic(density: loaded.settings.trafficDensity)
        self.telemetry = physicsEngine.telemetry
        self.accessories = physicsEngine.accessories

        // Load optional external packages from workspace or app bundle Vehicles/ folder
        let cwdVehicles = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Vehicles")
        let bundleVehicles = Bundle.main.resourceURL?.appendingPathComponent("Vehicles")
        Task { [weak self] in
            _ = try? await VehicleRegistry.shared.loadExternalPackages(from: cwdVehicles)
            if let bundleVehicles {
                _ = try? await VehicleRegistry.shared.loadExternalPackages(from: bundleVehicles)
            }
            await MainActor.run {
                self?.refreshVehiclesList()
            }
        }
        startLoop()
    }

    public func refreshVehiclesList() {
        availableVehicles = registry.allVehicles()
    }

    public var currentManifest: VehiclePackageManifest {
        registry.vehicle(id: saveData.selectedVehicleID) ?? availableVehicles.first!
    }

    public var currentRecord: VehicleSaveRecord {
        if let rec = saveData.ownedVehicles[currentManifest.id] {
            return rec
        }
        return VehicleSaveRecord(
            vehicleID: currentManifest.id,
            customisation: VehicleCustomisation(
                paintColor: currentManifest.defaultPaint,
                paintFinish: currentManifest.defaultFinish,
                tyreCompound: currentManifest.tyres.defaultCompound
            )
        )
    }

    public var currentResolvedSpec: ResolvedVehicleSpec {
        ResolvedVehicleSpec(
            manifest: currentManifest,
            customisation: currentRecord.customisation,
            upgrades: currentRecord.upgrades
        )
    }

    // MARK: - Selection, Purchase, Customisation & Tuning
    public func selectVehicle(_ id: String) {
        guard let manifest = registry.vehicle(id: id) else { return }
        if !saveData.unlockedVehicleIDs.contains(id) {
            if saveData.credits >= manifest.priceCredits {
                saveData.credits -= manifest.priceCredits
                saveData.unlockedVehicleIDs.insert(id)
                showBanner("Purchased \(manifest.manufacturer) \(manifest.name)!")
            } else {
                showBanner("Need \(manifest.priceCredits) CR to unlock \(manifest.name)")
                return
            }
        }
        saveData.selectedVehicleID = id
        if saveData.ownedVehicles[id] == nil {
            saveData.ownedVehicles[id] = VehicleSaveRecord(
                vehicleID: id,
                customisation: VehicleCustomisation(
                    paintColor: manifest.defaultPaint,
                    paintFinish: manifest.defaultFinish,
                    tyreCompound: manifest.tyres.defaultCompound
                )
            )
        }
        rebuildActiveVehicle(resetPose: true)
        persistSave()
    }

    public func updateCustomisation(_ transform: (inout VehicleCustomisation) -> Void) {
        var rec = currentRecord
        transform(&rec.customisation)
        saveData.ownedVehicles[currentManifest.id] = rec
        rebuildActiveVehicle(resetPose: false)
        persistSave()
    }

    public func updateUpgrades(_ transform: (inout VehicleUpgrades) -> Void) {
        var rec = currentRecord
        transform(&rec.upgrades)
        saveData.ownedVehicles[currentManifest.id] = rec
        let updated = currentResolvedSpec
        physicsEngine.applyUpdatedSpec(updated)
        persistSave()
    }

    public func updateSettings(_ transform: (inout SimSettings) -> Void) {
        let prevFPS = saveData.settings.targetFPS
        transform(&saveData.settings)
        applyAdaptiveQuality()
        if prevFPS != saveData.settings.targetFPS {
            restartLoop()
        }
        inputManager.startMotionIfNeeded(mode: saveData.settings.steeringMode)
        world.rebuildTraffic(density: saveData.settings.trafficDensity)
        persistSave()
    }

    private func applyAdaptiveQuality() {
        var profile = QualityProfile.profile(for: saveData.settings.graphicsPreset, device: DeviceClass.current)
        if DeviceHealth.isLowPowerMode {
            profile = profile.thermallyScaled(thermalLevel: max(2, DeviceHealth.thermalLevel))
        } else {
            profile = profile.thermallyScaled(thermalLevel: DeviceHealth.thermalLevel)
        }
        if profile != activeQualityProfile {
            activeQualityProfile = profile
            sceneController.applyQualityProfile(profile)
        }
    }

    public func persistSave() {
        try? saveStore.save(saveData)
    }

    private func rebuildActiveVehicle(resetPose: Bool) {
        let resolved = currentResolvedSpec
        if resetPose {
            let (pos, yaw) = world.spawnPoint(for: activeMode)
            physicsEngine = VehicleDynamicsEngine(spec: resolved, spawnPosition: pos, spawnYawRad: yaw)
            steeringController.reset()
        } else {
            physicsEngine.applyUpdatedSpec(resolved)
        }
        sceneController.rebuildVehicle(spec: resolved)
        telemetry = physicsEngine.telemetry
        accessories = physicsEngine.accessories
    }

    // MARK: - Navigation & Mode Launch
    public func enterGarage(screen: AppScreen = .garage) {
        sceneController.isGarageMode = true
        physicsEngine.reset(position: SIMD3<Float>(0, 0.4, 0), yawRad: 0.35, engineRunning: false)
        currentScreen = screen
    }

    public func startDriving(mode: GameModeType, lesson: DrivingLesson? = nil) {
        activeMode = mode
        activeLesson = lesson
        sceneController.isGarageMode = false
        let (pos, yaw) = lesson.map { ($0.spawnPosition, $0.spawnYaw) } ?? world.spawnPoint(for: mode)
        if let lesson {
            weather = lesson.weather
            world.weather = lesson.weather
        } else if mode == .offRoad {
            weather = .overcast
            world.weather = .overcast
        }
        physicsEngine.reset(position: pos, yawRad: yaw, engineRunning: true)
        physicsEngine.accessories.parkingBrakeOn = false
        steeringController.reset()
        challengeTimerSeconds = 0
        currentLapTimeSeconds = 0
        lastTrackHalfSign = 1.0
        currentScreen = .driving
        audioEngine.start()
        inputManager.prepareHaptics()
        inputManager.startMotionIfNeeded(mode: saveData.settings.steeringMode)
        showBanner(lesson?.title ?? "\(mode.rawValue) — Ignition On")
    }

    public func toggleGarageDoorLeft() { physicsEngine.accessories.doorLeftOpen.toggle(); accessories = physicsEngine.accessories }
    public func toggleGarageDoorRight() { physicsEngine.accessories.doorRightOpen.toggle(); accessories = physicsEngine.accessories }
    public func toggleGarageHood() { physicsEngine.accessories.hoodOpen.toggle(); accessories = physicsEngine.accessories }
    public func toggleGarageTrunk() { physicsEngine.accessories.trunkOpen.toggle(); accessories = physicsEngine.accessories }

    public func cycleCamera() {
        let next = (cameraMode.rawValue + 1) % CameraMode.allCases.count
        cameraMode = CameraMode(rawValue: next) ?? .thirdPersonChase
        sceneController.cameraMode = cameraMode
        sceneController.cockpitLookYawDeg = 0
        sceneController.cockpitLookPitchDeg = 0
    }

    public func showBanner(_ text: String, duration: TimeInterval = 3.2) {
        statusBanner = text
        bannerClearDate = Date().addingTimeInterval(duration)
    }

    // MARK: - Simulation Loop (120Hz Physics + 30/60/120fps ProMotion Display Pacing)
    private func startLoop() {
        lastFrameDate = Date()
        let preferredHz = saveData.settings.targetFPS.rawValue
        #if os(iOS)
        let link = CADisplayLink(target: DisplayLinkProxy { [weak self] in
            Task { @MainActor [weak self] in
                self?.tickFrame()
            }
        }, selector: #selector(DisplayLinkProxy.step))
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: 30,
            maximum: 120,
            preferred: Float(preferredHz)
        )
        link.add(to: .main, forMode: .common)
        displayLink = link
        #else
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / Double(preferredHz), repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickFrame()
            }
        }
        #endif
    }

    private func restartLoop() {
        timer?.invalidate()
        timer = nil
        #if os(iOS)
        displayLink?.invalidate()
        displayLink = nil
        #endif
        startLoop()
    }

    private func tickFrame() {
        let now = Date()
        let rawDt = Float(now.timeIntervalSince(lastFrameDate))
        lastFrameDate = now
        let frameDt = min(0.05, max(0.001, rawDt))

        if now.timeIntervalSince(lastThermalCheckDate) > 2.0 {
            lastThermalCheckDate = now
            applyAdaptiveQuality()
        }

        if let clearDate = bannerClearDate, now >= clearDate {
            statusBanner = nil
            bannerClearDate = nil
        }

        world.weather = weather
        world.autoTimeCycle = autoTimeCycle
        if !autoTimeCycle {
            world.timeOfDayHours = timeOfDayHours
        } else {
            timeOfDayHours = world.timeOfDayHours
        }

        if currentScreen == .driving {
            let polled = inputManager.poll(settings: saveData.settings)
            if polled.cycleCamera { cycleCamera() }
            if polled.toggleLights { physicsEngine.accessories.headlightsOn.toggle() }
            if polled.toggleHighBeams { physicsEngine.accessories.highBeamsOn.toggle() }
            if polled.toggleLeftIndicator {
                physicsEngine.accessories.leftIndicatorOn.toggle()
                physicsEngine.accessories.rightIndicatorOn = false
            }
            if polled.toggleRightIndicator {
                physicsEngine.accessories.rightIndicatorOn.toggle()
                physicsEngine.accessories.leftIndicatorOn = false
            }
            if polled.toggleHazards { physicsEngine.accessories.hazardsOn.toggle() }
            if polled.cycleWipers { physicsEngine.accessories.wipersSpeed = (physicsEngine.accessories.wipersSpeed + 1) % 3 }
            if polled.toggleParkingBrake { physicsEngine.accessories.parkingBrakeOn.toggle() }
            if polled.toggleSeatbelt { physicsEngine.accessories.seatbeltFastened.toggle() }
            physicsEngine.accessories.hornPlaying = polled.controls.hornActive

            physicsAccumulator += frameDt
            var subControls = polled.controls
            while physicsAccumulator >= fixedPhysicsDt {
                let frontSlip = max(abs(physicsEngine.wheels[0].longitudinalSlip), abs(physicsEngine.wheels[1].longitudinalSlip))
                let rearSlipAngle = (abs(physicsEngine.wheels[2].lateralSlipAngleRad) + abs(physicsEngine.wheels[3].lateralSlipAngleRad)) * 0.5
                steeringController.step(
                    dt: fixedPhysicsDt,
                    mode: saveData.settings.steeringMode,
                    digitalLeft: polled.digitalLeft,
                    digitalRight: polled.digitalRight,
                    analogAxis: polled.analogSteerAxis,
                    vehicleSpeedMps: physicsEngine.telemetry.speedMps,
                    frontSlipRatio: frontSlip,
                    rearSlipAngleRad: rearSlipAngle,
                    onKerbOrRough: physicsEngine.telemetry.onKerbOrRough,
                    collisionImpulse: physicsEngine.telemetry.lastCollisionImpulse,
                    spec: currentManifest.steering,
                    settings: saveData.settings
                )

                physicsEngine.step(
                    dt: fixedPhysicsDt,
                    controls: subControls,
                    steeringNormalized: steeringController.normalizedOutput,
                    steeringWheelAngleDeg: steeringController.wheelAngleDegrees + steeringController.ffb.wheelVibrationOffsetDeg,
                    settings: saveData.settings,
                    world: world,
                    weatherWetness: world.roadWetness
                )
                // Edge-triggered shifts/ignition only once per frame
                subControls.requestedShiftUp = false
                subControls.requestedShiftDown = false
                subControls.toggleIgnition = false
                physicsAccumulator -= fixedPhysicsDt
            }

            world.step(dt: frameDt, playerPosition: physicsEngine.position, trafficDensity: saveData.settings.trafficDensity)
            evaluateStationsAndModes(dt: frameDt)
            inputManager.triggerHaptic(ffb: steeringController.ffb, enabled: saveData.settings.hapticsEnabled)

            audioEngine.update(
                telemetry: physicsEngine.telemetry,
                spec: currentResolvedSpec,
                throttle: polled.controls.throttle,
                accessories: physicsEngine.accessories,
                isInteriorView: cameraMode.isInterior,
                settings: saveData.settings
            )

            // Accumulate odometer
            let deltaKm = Double(physicsEngine.telemetry.speedMps * frameDt) / 1000.0
            saveData.totalDistanceKm += deltaKm
            if var rec = saveData.ownedVehicles[currentManifest.id] {
                rec.odometerKm += deltaKm
                saveData.ownedVehicles[currentManifest.id] = rec
            }
        }

        sceneController.syncFrame(engine: physicsEngine, world: world, settings: saveData.settings, dt: frameDt)
        telemetry = physicsEngine.telemetry
        accessories = physicsEngine.accessories
        ffb = steeringController.ffb
    }

    private func evaluateStationsAndModes(dt: Float) {
        let pXZ = SIMD2<Float>(physicsEngine.position.x, physicsEngine.position.z)

        // Fuel & Repair stations when stopped or very slow inside canopy
        if telemetry.speedKmh < 6.0 {
            for st in world.stations {
                if simd_length(pXZ - st.centerXZ) <= st.radiusMeters {
                    if st.kind == .fuel && telemetry.fuelLiters < telemetry.fuelCapacityLiters - 0.5 {
                        physicsEngine.refuelFull()
                        showBanner("Refuelled to 100%")
                    } else if st.kind == .repair && (telemetry.bodyDamage > 0.01 || telemetry.engineDamage > 0.01) {
                        physicsEngine.repairAll()
                        showBanner("Vehicle Repaired & Tyres Replaced")
                    }
                }
            }
        }

        challengeTimerSeconds += Double(dt)

        // Driving School & Parking Challenge evaluation
        if let lesson = activeLesson {
            let d = simd_length(pXZ - SIMD2<Float>(lesson.targetPosition.x, lesson.targetPosition.z))
            if d <= lesson.targetRadius && telemetry.speedKmh < 2.0 {
                if !saveData.completedLessons.contains(lesson.id) {
                    saveData.completedLessons.insert(lesson.id)
                    saveData.credits += 15_000
                    persistSave()
                }
                showBanner("Lesson Passed: \(lesson.title) (+15,000 CR)")
                activeLesson = nil
            }
        } else if activeMode == .parkingChallenge {
            let d = simd_length(pXZ - world.parkingBayCenterXZ)
            if d < 2.6 && telemetry.speedKmh < 1.5 && physicsEngine.accessories.parkingBrakeOn {
                let score = max(60, min(100, Int(100 - d * 12)))
                let prev = saveData.parkingBestScores["bay_1"] ?? 0
                if score > prev {
                    saveData.parkingBestScores["bay_1"] = score
                    saveData.credits += 5_000
                    persistSave()
                }
                showBanner("Parked! Precision Score: \(score)% (+5,000 CR)")
            }
        } else if activeMode == .timeTrial || activeMode == .testTrack {
            currentLapTimeSeconds += Double(dt)
            let relZ = physicsEngine.position.z - world.trackCenterXZ.y
            let relX = physicsEngine.position.x - world.trackCenterXZ.x
            if relX < 0 && lastTrackHalfSign < 0 && relZ >= 0 && currentLapTimeSeconds > 8.0 {
                lastLapTimeSeconds = currentLapTimeSeconds
                let best = saveData.bestLapTimesSeconds["circuit_main"] ?? Double.greatestFiniteMagnitude
                if currentLapTimeSeconds < best {
                    saveData.bestLapTimesSeconds["circuit_main"] = currentLapTimeSeconds
                    saveData.credits += 8_000
                    persistSave()
                }
                showBanner(String(format: "Lap Completed: %.2fs", currentLapTimeSeconds))
                currentLapTimeSeconds = 0
            }
            lastTrackHalfSign = relZ >= 0 ? 1.0 : -1.0
        }
    }
}

#if os(iOS)
private final class DisplayLinkProxy: NSObject {
    let onTick: () -> Void
    init(onTick: @escaping () -> Void) { self.onTick = onTick }
    @objc func step() { onTick() }
}
#endif

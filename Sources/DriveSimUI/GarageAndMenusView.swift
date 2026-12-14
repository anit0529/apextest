import SwiftUI
import DriveSimCore
import DriveSimVehicles
import DriveSimPhysics
import DriveSimRender

public struct GarageAndMenusView: View {
    @ObservedObject var coordinator: SimulatorCoordinator
    @State private var selectedCategory: VehicleCategory? = nil

    public init(coordinator: SimulatorCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        switch coordinator.currentScreen {
        case .mainMenu:
            mainMenu
        case .garage:
            garageView
        case .collection:
            collectionView
        case .customisation:
            customisationView
        case .tuning:
            tuningView
        case .mapsAndModes:
            mapsAndModesView
        case .drivingSchool:
            drivingSchoolView
        case .settings:
            settingsView
        case .driving:
            EmptyView()
        }
    }

    private var mainMenu: some View {
        ZStack {
            SceneKitViewport(sceneController: coordinator.sceneController)
                .opacity(0.45)
            LinearGradient(
                colors: [Color.black.opacity(0.88), Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.82)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ).ignoresSafeArea()

            HStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("APEXDRIVE")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                    Text("REALISTIC AUTOMOTIVE SIMULATOR")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(.cyan)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(coordinator.currentManifest.manufacturer) \(coordinator.currentManifest.name)")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                        Text(String(format: "%.0f HP • %.0f kg • %@ • %@",
                                    coordinator.currentResolvedSpec.estimatedHorsepower,
                                    coordinator.currentResolvedSpec.effectiveMassKg,
                                    coordinator.currentManifest.transmission.drivetrain.rawValue,
                                    coordinator.currentManifest.category.rawValue))
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.75))
                        Text("Credits: \(coordinator.saveData.credits) CR   •   Odometer: \(String(format: "%.1f", coordinator.saveData.totalDistanceKm)) km")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.yellow)
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

                    Spacer()
                }
                .frame(maxWidth: 360, alignment: .leading)

                VStack(spacing: 10) {
                    menuButton(L10n.string("menu.drive"), icon: "steeringwheel", accent: .cyan) {
                        coordinator.startDriving(mode: coordinator.activeMode)
                    }
                    menuButton(L10n.string("menu.garage"), icon: "car.2.fill", accent: .blue) {
                        coordinator.enterGarage(screen: .garage)
                    }
                    menuButton(L10n.string("menu.collection"), icon: "square.grid.2x2", accent: .indigo) {
                        coordinator.currentScreen = .collection
                    }
                    menuButton(L10n.string("menu.customisation"), icon: "paintbrush.fill", accent: .purple) {
                        coordinator.enterGarage(screen: .customisation)
                    }
                    menuButton(L10n.string("menu.tuning"), icon: "wrench.and.screwdriver.fill", accent: .orange) {
                        coordinator.enterGarage(screen: .tuning)
                    }
                    menuButton(L10n.string("menu.maps"), icon: "map.fill", accent: .green) {
                        coordinator.currentScreen = .mapsAndModes
                    }
                    menuButton(L10n.string("menu.school"), icon: "graduationcap.fill", accent: .yellow) {
                        coordinator.currentScreen = .drivingSchool
                    }
                    menuButton(L10n.string("menu.settings"), icon: "gearshape.fill", accent: .gray) {
                        coordinator.currentScreen = .settings
                    }
                }
                .frame(maxWidth: 320)
            }
            .padding(28)
        }
    }

    private var garageView: some View {
        ZStack {
            SceneKitViewport(sceneController: coordinator.sceneController)
                .gesture(
                    DragGesture().onChanged { val in
                        coordinator.sceneController.garageOrbitAngleDeg -= Float(val.translation.width * 0.15)
                        coordinator.sceneController.garageOrbitPitchDeg = max(6, min(55, coordinator.sceneController.garageOrbitPitchDeg + Float(val.translation.height * 0.08)))
                    }
                )

            VStack {
                headerBar(title: "360° Garage & Inspection")
                Spacer()
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(coordinator.currentManifest.manufacturer) \(coordinator.currentManifest.name)")
                            .font(.title3.bold()).foregroundColor(.white)
                        Text(coordinator.currentManifest.description)
                            .font(.caption).foregroundColor(.white.opacity(0.8)).frame(maxWidth: 360, alignment: .leading)
                        Text(String(format: "Engine: %@ | %.0f HP | %.0f Nm | %.0f kg | %@",
                                    coordinator.currentManifest.engine.configurationName,
                                    coordinator.currentResolvedSpec.estimatedHorsepower,
                                    coordinator.currentManifest.peakTorqueNm * coordinator.currentResolvedSpec.effectiveTorqueMultiplier,
                                    coordinator.currentResolvedSpec.effectiveMassKg,
                                    coordinator.currentManifest.transmission.drivetrain.rawValue))
                            .font(.caption.monospaced()).foregroundColor(.cyan)
                    }
                    .padding(12)
                    .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 12))

                    Spacer()

                    HStack(spacing: 8) {
                        Button("L Door") { coordinator.toggleGarageDoorLeft() }
                        Button("R Door") { coordinator.toggleGarageDoorRight() }
                        Button("Hood") { coordinator.toggleGarageHood() }
                        Button("Trunk") { coordinator.toggleGarageTrunk() }
                        Button("Drive") { coordinator.startDriving(mode: coordinator.activeMode) }
                            .buttonStyle(.borderedProminent)
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                    .padding(10)
                    .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(16)
        }
    }

    private var collectionView: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar(title: "Car Collection (\(coordinator.availableVehicles.count) Vehicles)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button("All") { selectedCategory = nil }
                        .buttonStyle(.borderedProminent)
                        .tint(selectedCategory == nil ? .cyan : .gray)
                    ForEach(VehicleCategory.allCases, id: \.self) { cat in
                        Button(cat.rawValue) { selectedCategory = cat }
                            .buttonStyle(.bordered)
                            .tint(selectedCategory == cat ? .cyan : .white)
                    }
                }
            }

            let filtered = selectedCategory == nil
                ? coordinator.availableVehicles
                : coordinator.availableVehicles.filter { $0.category == selectedCategory }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) {
                    ForEach(filtered) { car in
                        let unlocked = coordinator.saveData.unlockedVehicleIDs.contains(car.id)
                        let selected = coordinator.saveData.selectedVehicleID == car.id
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(car.category.rawValue)
                                    .font(.caption2.bold())
                                    .foregroundColor(.cyan)
                                Spacer()
                                Text(car.transmission.drivetrain.rawValue)
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.orange)
                            }
                            Text("\(car.manufacturer) \(car.name)")
                                .font(.headline).foregroundColor(.white)
                            Text(car.engine.configurationName)
                                .font(.caption).foregroundColor(.white.opacity(0.75))
                            Text(String(format: "%.0f HP • %.0f Nm • %.0f kg", car.peakHorsepower, car.peakTorqueNm, car.dimensions.massKg))
                                .font(.caption.monospaced()).foregroundColor(.white.opacity(0.85))
                            Button(selected ? "Selected" : (unlocked ? "Select" : "Buy \(car.priceCredits) CR")) {
                                coordinator.selectVehicle(car.id)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selected ? .green : (unlocked ? .blue : .orange))
                        }
                        .padding(12)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
        .padding(18)
        .background(Color(red: 0.06, green: 0.08, blue: 0.12).ignoresSafeArea())
    }

    private var customisationView: some View {
        HStack(spacing: 16) {
            SceneKitViewport(sceneController: coordinator.sceneController)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .gesture(
                    DragGesture().onChanged { val in
                        coordinator.sceneController.garageOrbitAngleDeg -= Float(val.translation.width * 0.15)
                    }
                )

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    headerBar(title: "Customisation")

                    Group {
                        Text("Paint & Finish").font(.headline).foregroundColor(.cyan)
                        HStack {
                            ForEach([
                                ("Black", RGBColor.obsidianBlack),
                                ("White", RGBColor.alpineWhite),
                                ("Red", RGBColor.corsaRed),
                                ("Blue", RGBColor.midnightBlue),
                                ("Green", RGBColor.britishRacingGreen),
                                ("Silver", RGBColor.gunmetalSilver),
                                ("Yellow", RGBColor.solarYellow)
                            ], id: \.0) { name, rgb in
                                Button(name) {
                                    coordinator.updateCustomisation { $0.paintColor = rgb }
                                }
                                .buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                        Picker("Finish", selection: Binding(
                            get: { coordinator.currentRecord.customisation.paintFinish },
                            set: { val in coordinator.updateCustomisation { $0.paintFinish = val } }
                        )) {
                            ForEach(PaintFinish.allCases, id: \.self) { f in Text(f.rawValue.capitalized).tag(f) }
                        }.pickerStyle(.segmented)

                        Toggle("Racing Stripes", isOn: Binding(
                            get: { coordinator.currentRecord.customisation.racingStripes },
                            set: { val in coordinator.updateCustomisation { $0.racingStripes = val } }
                        )).foregroundColor(.white)
                    }

                    Group {
                        Text("Aero & Body Kit").font(.headline).foregroundColor(.cyan)
                        Stepper("Front Splitter: Level \(coordinator.currentRecord.customisation.frontSplitterLevel)",
                                value: Binding(
                                    get: { coordinator.currentRecord.customisation.frontSplitterLevel },
                                    set: { v in coordinator.updateCustomisation { $0.frontSplitterLevel = max(0, min(2, v)) } }
                                ), in: 0...2).foregroundColor(.white)
                        Stepper("Rear Spoiler: Level \(coordinator.currentRecord.customisation.rearSpoilerLevel)",
                                value: Binding(
                                    get: { coordinator.currentRecord.customisation.rearSpoilerLevel },
                                    set: { v in coordinator.updateCustomisation { $0.rearSpoilerLevel = max(0, min(3, v)) } }
                                ), in: 0...3).foregroundColor(.white)
                        Stepper("Side Skirts: Level \(coordinator.currentRecord.customisation.sideSkirtLevel)",
                                value: Binding(
                                    get: { coordinator.currentRecord.customisation.sideSkirtLevel },
                                    set: { v in coordinator.updateCustomisation { $0.sideSkirtLevel = max(0, min(2, v)) } }
                                ), in: 0...2).foregroundColor(.white)
                    }

                    Group {
                        Text("Wheels, Stance & Tyres").font(.headline).foregroundColor(.cyan)
                        Picker("Tyre Compound", selection: Binding(
                            get: { coordinator.currentRecord.customisation.tyreCompound },
                            set: { v in coordinator.updateCustomisation { $0.tyreCompound = v } }
                        )) {
                            ForEach(TyreCompoundType.allCases, id: \.self) { t in Text(t.rawValue).tag(t) }
                        }
                        sliderRow("Tyre Width", value: Binding(
                            get: { coordinator.currentRecord.customisation.tyreWidthScale },
                            set: { v in coordinator.updateCustomisation { $0.tyreWidthScale = v } }
                        ), range: 0.9...1.25)
                        sliderRow("Ride Height Offset", value: Binding(
                            get: { coordinator.currentRecord.customisation.rideHeightOffsetMeters },
                            set: { v in coordinator.updateCustomisation { $0.rideHeightOffsetMeters = v } }
                        ), range: -0.045...0.055)
                        sliderRow("Front Camber", value: Binding(
                            get: { coordinator.currentRecord.customisation.frontCamberDegrees },
                            set: { v in coordinator.updateCustomisation { $0.frontCamberDegrees = v } }
                        ), range: -4.5...0.0)
                    }

                    Group {
                        Text("Interior & Cockpit").font(.headline).foregroundColor(.cyan)
                        Picker("Steering Wheel", selection: Binding(
                            get: { coordinator.currentRecord.customisation.steeringWheelStyle },
                            set: { v in coordinator.updateCustomisation { $0.steeringWheelStyle = v } }
                        )) {
                            ForEach(SteeringWheelStyle.allCases, id: \.self) { s in Text(s.rawValue).tag(s) }
                        }
                        Picker("Seat Design", selection: Binding(
                            get: { coordinator.currentRecord.customisation.seatDesign },
                            set: { v in coordinator.updateCustomisation { $0.seatDesign = v } }
                        )) {
                            ForEach(SeatDesign.allCases, id: \.self) { s in Text(s.rawValue).tag(s) }
                        }
                    }
                }
                .padding(12)
            }
            .frame(maxWidth: 420)
        }
        .padding(16)
        .background(Color(red: 0.06, green: 0.08, blue: 0.12).ignoresSafeArea())
    }

    private var tuningView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerBar(title: "Performance Upgrades & Physics Tuning")
                let spec = coordinator.currentResolvedSpec
                Text(String(format: "Live Output: %.0f HP • Mass: %.0f kg • Grip: %.2f μ • Brake: %.0f Nm • Clearance: %.1f cm",
                            spec.estimatedHorsepower, spec.effectiveMassKg, spec.effectivePeakGrip,
                            spec.effectiveBrakeTorqueNm, spec.effectiveGroundClearanceM * 100))
                    .font(.subheadline.monospaced())
                    .foregroundColor(.cyan)

                Group {
                    Stepper("ECU Tune Stage: \(coordinator.currentRecord.upgrades.ecuStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.ecuStage },
                        set: { v in coordinator.updateUpgrades { $0.ecuStage = v } }
                    ), in: 0...3)
                    Stepper("Engine Internals Stage: \(coordinator.currentRecord.upgrades.engineInternalsStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.engineInternalsStage },
                        set: { v in coordinator.updateUpgrades { $0.engineInternalsStage = v } }
                    ), in: 0...3)
                    Stepper("Forced Induction (0=Stock, 1=Turbo, 2=BigTurbo, 3=Supercharger): \(coordinator.currentRecord.upgrades.forcedInductionStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.forcedInductionStage },
                        set: { v in coordinator.updateUpgrades { $0.forcedInductionStage = v } }
                    ), in: 0...3)
                    Stepper("Suspension Kit (0=Stock, 1=Sport, 2=Coilover, 3=Offroad Lift): \(coordinator.currentRecord.upgrades.suspensionStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.suspensionStage },
                        set: { v in coordinator.updateUpgrades { $0.suspensionStage = v } }
                    ), in: 0...3)
                    Stepper("Brakes (0=Stock, 1=Slotted, 2=Carbon-Ceramic): \(coordinator.currentRecord.upgrades.brakeStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.brakeStage },
                        set: { v in coordinator.updateUpgrades { $0.brakeStage = v } }
                    ), in: 0...2)
                    Stepper("Transmission Stage: \(coordinator.currentRecord.upgrades.transmissionStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.transmissionStage },
                        set: { v in coordinator.updateUpgrades { $0.transmissionStage = v } }
                    ), in: 0...2)
                    Stepper("Differential Stage (Open / Sport LSD / 2-Way Race): \(coordinator.currentRecord.upgrades.differentialStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.differentialStage },
                        set: { v in coordinator.updateUpgrades { $0.differentialStage = v } }
                    ), in: 0...2)
                    Stepper("Weight Reduction Stage: \(coordinator.currentRecord.upgrades.weightReductionStage)", value: Binding(
                        get: { coordinator.currentRecord.upgrades.weightReductionStage },
                        set: { v in coordinator.updateUpgrades { $0.weightReductionStage = v } }
                    ), in: 0...3)
                }
                .foregroundColor(.white)

                sliderRow("Final Drive Multiplier", value: Binding(
                    get: { coordinator.currentRecord.upgrades.finalDriveMultiplier },
                    set: { v in coordinator.updateUpgrades { $0.finalDriveMultiplier = v } }
                ), range: 0.80...1.25)
                sliderRow("Brake Bias (Front)", value: Binding(
                    get: { coordinator.currentRecord.upgrades.brakeBiasFront },
                    set: { v in coordinator.updateUpgrades { $0.brakeBiasFront = v } }
                ), range: 0.45...0.78)
                sliderRow("Spring Stiffness", value: Binding(
                    get: { coordinator.currentRecord.upgrades.springStiffnessMultiplier },
                    set: { v in coordinator.updateUpgrades { $0.springStiffnessMultiplier = v } }
                ), range: 0.75...1.45)
            }
            .padding(20)
        }
        .background(Color(red: 0.06, green: 0.08, blue: 0.12).ignoresSafeArea())
    }

    private var mapsAndModesView: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerBar(title: "Environments, Weather & Game Modes")
            HStack {
                Picker("Weather", selection: $coordinator.weather) {
                    ForEach(WeatherCondition.allCases, id: \.self) { w in Text(w.rawValue).tag(w) }
                }.pickerStyle(.segmented)
                Toggle("Auto Day/Night", isOn: $coordinator.autoTimeCycle).foregroundColor(.white)
            }
            sliderRow("Time of Day (Hours)", value: $coordinator.timeOfDayHours, range: 0...23.9)

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12)], spacing: 12) {
                    ForEach(GameModeType.allCases, id: \.self) { mode in
                        Button {
                            coordinator.startDriving(mode: mode)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(mode.rawValue).font(.headline).foregroundColor(.white)
                                Text("Launch directly in \(mode.rawValue) zone")
                                    .font(.caption).foregroundColor(.white.opacity(0.7))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
        .padding(20)
        .background(Color(red: 0.06, green: 0.08, blue: 0.12).ignoresSafeArea())
    }

    private var drivingSchoolView: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerBar(title: "Driving School & Scenarios")
            ForEach(coordinator.world.lessons) { lesson in
                let done = coordinator.saveData.completedLessons.contains(lesson.id)
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(lesson.title).font(.headline).foregroundColor(.white)
                            if done {
                                Image(systemName: "checkmark.seal.fill").foregroundColor(.green)
                            }
                        }
                        Text(lesson.objective).font(.caption).foregroundColor(.white.opacity(0.75))
                    }
                    Spacer()
                    Button("Start") {
                        coordinator.startDriving(mode: .drivingSchool, lesson: lesson)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer()
        }
        .padding(20)
        .background(Color(red: 0.06, green: 0.08, blue: 0.12).ignoresSafeArea())
    }

    private var settingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                headerBar(title: "Settings & Accessibility")
                Picker("Steering Mode", selection: Binding(
                    get: { coordinator.saveData.settings.steeringMode },
                    set: { v in coordinator.updateSettings { $0.steeringMode = v } }
                )) {
                    ForEach(SteeringControlMode.allCases, id: \.self) { m in Text(m.rawValue).tag(m) }
                }.foregroundColor(.white)

                Picker("Transmission", selection: Binding(
                    get: { coordinator.saveData.settings.transmission },
                    set: { v in coordinator.updateSettings { $0.transmission = v } }
                )) {
                    ForEach(TransmissionPreference.allCases, id: \.self) { t in Text(t.rawValue).tag(t) }
                }.pickerStyle(.segmented)

                Picker("Graphics Preset", selection: Binding(
                    get: { coordinator.saveData.settings.graphicsPreset },
                    set: { v in coordinator.updateSettings { $0.graphicsPreset = v } }
                )) {
                    ForEach(GraphicsQualityPreset.allCases, id: \.self) { g in Text(g.rawValue).tag(g) }
                }.pickerStyle(.segmented)

                Picker("Frame Rate Target", selection: Binding(
                    get: { coordinator.saveData.settings.targetFPS },
                    set: { v in coordinator.updateSettings { $0.targetFPS = v } }
                )) {
                    ForEach(TargetFrameRate.allCases, id: \.self) { f in Text("\(f.rawValue) FPS").tag(f) }
                }.pickerStyle(.segmented)

                Group {
                    Toggle("ABS (Anti-Lock Braking)", isOn: Binding(
                        get: { coordinator.saveData.settings.absEnabled },
                        set: { v in coordinator.updateSettings { $0.absEnabled = v } }
                    ))
                    Toggle("Traction Control (TCS)", isOn: Binding(
                        get: { coordinator.saveData.settings.tractionControlEnabled },
                        set: { v in coordinator.updateSettings { $0.tractionControlEnabled = v } }
                    ))
                    Toggle("Stability Control (ESC)", isOn: Binding(
                        get: { coordinator.saveData.settings.stabilityControlEnabled },
                        set: { v in coordinator.updateSettings { $0.stabilityControlEnabled = v } }
                    ))
                    Toggle("Haptic Feedback", isOn: Binding(
                        get: { coordinator.saveData.settings.hapticsEnabled },
                        set: { v in coordinator.updateSettings { $0.hapticsEnabled = v } }
                    ))
                    Toggle("Metric Units (KM/H)", isOn: Binding(
                        get: { coordinator.saveData.settings.unitMetricKmh },
                        set: { v in coordinator.updateSettings { $0.unitMetricKmh = v } }
                    ))
                }.foregroundColor(.white)

                sliderRow("Steering Sensitivity", value: Binding(
                    get: { coordinator.saveData.settings.steeringSensitivity },
                    set: { v in coordinator.updateSettings { $0.steeringSensitivity = v } }
                ), range: 0.3...2.0)
                sliderRow("Steering Assist", value: Binding(
                    get: { coordinator.saveData.settings.steeringAssist },
                    set: { v in coordinator.updateSettings { $0.steeringAssist = v } }
                ), range: 0.0...1.0)
                sliderRow("Cockpit FOV", value: Binding(
                    get: { coordinator.saveData.settings.cockpitFOV },
                    set: { v in coordinator.updateSettings { $0.cockpitFOV = v } }
                ), range: 55...95)
                sliderRow("Traffic Density", value: Binding(
                    get: { coordinator.saveData.settings.trafficDensity },
                    set: { v in coordinator.updateSettings { $0.trafficDensity = v } }
                ), range: 0.0...1.0)
                sliderRow("Master Volume", value: Binding(
                    get: { coordinator.saveData.settings.masterVolume },
                    set: { v in coordinator.updateSettings { $0.masterVolume = v } }
                ), range: 0.0...1.0)
            }
            .padding(20)
        }
        .background(Color(red: 0.06, green: 0.08, blue: 0.12).ignoresSafeArea())
    }

    private func headerBar(title: String) -> some View {
        HStack {
            Button {
                coordinator.sceneController.isGarageMode = false
                coordinator.currentScreen = .mainMenu
            } label: {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(.bordered).tint(.white)
            Text(title).font(.title2.bold()).foregroundColor(.white)
            Spacer()
        }
    }

    private func menuButton(_ title: String, icon: String, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).foregroundColor(accent).frame(width: 24)
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.white.opacity(0.4))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func sliderRow(_ label: String, value: Binding<Float>, range: ClosedRange<Float>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(.caption).foregroundColor(.white)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue)).font(.caption.monospaced()).foregroundColor(.cyan)
            }
            Slider(value: value, in: range)
        }
    }
}

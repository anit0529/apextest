import SwiftUI
import SceneKit
import DriveSimCore
import DriveSimPhysics
import DriveSimRender

#if os(iOS)
import UIKit

public struct SceneKitViewport: UIViewRepresentable {
    public let sceneController: SimulatorSceneController
    public var targetFPS: Int = 60
    public var renderScale: Float = 1.0
    public var antialiasingSamples: Int = 2

    public init(
        sceneController: SimulatorSceneController,
        targetFPS: Int = 60,
        renderScale: Float = 1.0,
        antialiasingSamples: Int = 2
    ) {
        self.sceneController = sceneController
        self.targetFPS = targetFPS
        self.renderScale = renderScale
        self.antialiasingSamples = antialiasingSamples
    }

    public func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = sceneController.scene
        view.pointOfView = sceneController.cameraNode
        view.rendersContinuously = true
        view.isMultipleTouchEnabled = true
        view.autoenablesDefaultLighting = false
        applyConfig(to: view)
        return view
    }

    public func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.pointOfView = sceneController.cameraNode
        applyConfig(to: uiView)
    }

    private func applyConfig(to view: SCNView) {
        view.preferredFramesPerSecond = targetFPS
        let native = UIScreen.main.nativeScale
        view.contentScaleFactor = max(1.0, native * CGFloat(renderScale))
        view.antialiasingMode = antialiasingSamples >= 4 ? .multisampling4X : (antialiasingSamples >= 2 ? .multisampling2X : .none)
    }
}

private struct MultiTouchHoldPad: UIViewRepresentable {
    let onChange: (Bool) -> Void

    func makeUIView(context: Context) -> HoldTouchUIView {
        let v = HoldTouchUIView()
        v.onChange = onChange
        return v
    }

    func updateUIView(_ uiView: HoldTouchUIView, context: Context) {
        uiView.onChange = onChange
    }

    final class HoldTouchUIView: UIView {
        var onChange: ((Bool) -> Void)?
        private var activeTouches: Set<UITouch> = []

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            backgroundColor = .clear
        }
        required init?(coder: NSCoder) { fatalError() }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let wasEmpty = activeTouches.isEmpty
            activeTouches.formUnion(touches)
            if wasEmpty && !activeTouches.isEmpty { onChange?(true) }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            activeTouches.subtract(touches)
            if activeTouches.isEmpty { onChange?(false) }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            activeTouches.subtract(touches)
            if activeTouches.isEmpty { onChange?(false) }
        }
    }
}
#else
import AppKit

public struct SceneKitViewport: NSViewRepresentable {
    public let sceneController: SimulatorSceneController
    public var targetFPS: Int = 60
    public var renderScale: Float = 1.0
    public var antialiasingSamples: Int = 2

    public init(
        sceneController: SimulatorSceneController,
        targetFPS: Int = 60,
        renderScale: Float = 1.0,
        antialiasingSamples: Int = 2
    ) {
        self.sceneController = sceneController
        self.targetFPS = targetFPS
        self.renderScale = renderScale
        self.antialiasingSamples = antialiasingSamples
    }

    public func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = sceneController.scene
        view.pointOfView = sceneController.cameraNode
        view.rendersContinuously = true
        view.autoenablesDefaultLighting = false
        applyConfig(to: view)
        return view
    }

    public func updateNSView(_ nsView: SCNView, context: Context) {
        nsView.pointOfView = sceneController.cameraNode
        applyConfig(to: nsView)
    }

    private func applyConfig(to view: SCNView) {
        view.preferredFramesPerSecond = targetFPS
        view.antialiasingMode = antialiasingSamples >= 4 ? .multisampling4X : (antialiasingSamples >= 2 ? .multisampling2X : .none)
    }
}
#endif

public struct DrivingHUDView: View {
    @ObservedObject var coordinator: SimulatorCoordinator
    @State private var showQuickControls = false

    public init(coordinator: SimulatorCoordinator) {
        self.coordinator = coordinator
    }

    private var isMetric: Bool { coordinator.saveData.settings.unitMetricKmh }

    private var speedString: String {
        let v = isMetric ? coordinator.telemetry.speedKmh : coordinator.telemetry.speedMph
        return String(format: "%.0f", v)
    }

    private var gearString: String {
        switch coordinator.telemetry.currentGear {
        case -1: return "R"
        case 0: return "N"
        default: return "\(coordinator.telemetry.currentGear)"
        }
    }

    public var body: some View {
        ZStack {
            SceneKitViewport(
                sceneController: coordinator.sceneController,
                targetFPS: coordinator.saveData.settings.targetFPS.rawValue,
                renderScale: coordinator.activeQualityProfile.renderScale,
                antialiasingSamples: coordinator.activeQualityProfile.antialiasingSamples
            )
            .ignoresSafeArea()
            .gesture(
                    DragGesture()
                        .onChanged { val in
                            if coordinator.cameraMode.isInterior {
                                coordinator.sceneController.cockpitLookYawDeg = Float(val.translation.width * 0.25)
                                coordinator.sceneController.cockpitLookPitchDeg = Float(-val.translation.height * 0.18)
                            }
                        }
                        .onEnded { _ in
                            coordinator.sceneController.cockpitLookYawDeg = 0
                            coordinator.sceneController.cockpitLookPitchDeg = 0
                        }
                )

            VStack(spacing: 0) {
                topBar
                if let banner = coordinator.statusBanner {
                    Text(banner)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.top, 8)
                }
                if let lesson = coordinator.activeLesson {
                    lessonBanner(lesson)
                }
                Spacer()
                bottomControls
            }
            .padding(14)
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                coordinator.currentScreen = .mainMenu
                coordinator.audioEngine.stop()
            } label: {
                Label("Menu", systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .tint(.white)

            // Vehicle & Mode badge
            VStack(alignment: .leading, spacing: 2) {
                Text("\(coordinator.currentManifest.manufacturer) \(coordinator.currentManifest.name)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                Text("\(coordinator.activeMode.rawValue) • \(coordinator.cameraMode.displayName)")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.75))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.black.opacity(0.50), in: RoundedRectangle(cornerRadius: 10))

            Spacer()

            // Warning & Indicator Tell-tales
            HStack(spacing: 8) {
                indicatorPill("◀", active: coordinator.accessories.leftIndicatorOn || coordinator.accessories.hazardsOn, color: .orange)
                indicatorPill("▶", active: coordinator.accessories.rightIndicatorOn || coordinator.accessories.hazardsOn, color: .orange)
                indicatorPill("ABS", active: coordinator.telemetry.absActive, color: .yellow)
                indicatorPill("TCS", active: coordinator.telemetry.tcsActive, color: .yellow)
                indicatorPill("P", active: coordinator.accessories.parkingBrakeOn, color: .red)
                indicatorPill("TEMP", active: coordinator.telemetry.engineOverheating, color: .red)
                if !coordinator.accessories.seatbeltFastened {
                    indicatorPill("BELT", active: true, color: .red)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.black.opacity(0.50), in: RoundedRectangle(cornerRadius: 10))

            Button {
                coordinator.cycleCamera()
            } label: {
                Image(systemName: "camera.rotate")
                    .font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .tint(.white)

            Button {
                showQuickControls.toggle()
            } label: {
                Image(systemName: "car.side")
                    .font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .tint(.white)
        }
    }

    private func lessonBanner(_ lesson: DrivingLesson) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(lesson.title)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.yellow)
            Text(lesson.objective)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.9))
        }
        .padding(10)
        .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
        .padding(.top, 6)
    }

    private var bottomControls: some View {
        HStack(alignment: .bottom, spacing: 14) {
            // Left: Virtual Steering Wheel or Steering Buttons
            VStack(alignment: .leading, spacing: 8) {
                if showQuickControls {
                    quickCarPanel
                }
                if coordinator.saveData.settings.steeringMode == .touchButtons {
                    HStack(spacing: 12) {
                        holdButton(title: "◀", width: 72, height: 64) { pressed in
                            coordinator.inputManager.touchSteerLeft = pressed
                        }
                        holdButton(title: "▶", width: 72, height: 64) { pressed in
                            coordinator.inputManager.touchSteerRight = pressed
                        }
                    }
                } else {
                    InteractiveSteeringWheelView(
                        coordinator: coordinator,
                        diameter: coordinator.saveData.settings.hudLayout == .compactMobile ? 156 : 184
                    )
                }
            }

            Spacer()

            // Center: Automotive Instrument Cluster HUD
            instrumentCluster

            Spacer()

            // Right: Shifter + Pedals (Brake, Handbrake, Throttle)
            VStack(alignment: .trailing, spacing: 8) {
                HStack(spacing: 6) {
                    Button("-") { coordinator.inputManager.queueShiftDown() }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    Button("+") { coordinator.inputManager.queueShiftUp() }
                        .buttonStyle(.bordered)
                        .tint(.white)
                    Button(coordinator.telemetry.engineRunning ? "STOP" : "START") {
                        coordinator.inputManager.queueToggleIgnition()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(coordinator.telemetry.engineRunning ? .green : .red)
                }

                HStack(alignment: .bottom, spacing: 10) {
                    if coordinator.saveData.settings.transmission == .manualWithClutch {
                        holdButton(title: "CLUTCH", width: 54, height: 78, tint: .blue) { pressed in
                            coordinator.inputManager.touchClutch = pressed ? 1 : 0
                        }
                    }
                    holdButton(title: "HB", width: 48, height: 66, tint: .orange) { pressed in
                        coordinator.inputManager.touchHandbrake = pressed ? 1 : 0
                    }
                    holdButton(title: "BRAKE", width: 66, height: 92, tint: .red) { pressed in
                        coordinator.inputManager.touchBrake = pressed ? 1 : 0
                    }
                    holdButton(title: "GAS", width: 72, height: 118, tint: .green) { pressed in
                        coordinator.inputManager.touchThrottle = pressed ? 1 : 0
                    }
                }
            }
        }
    }

    private var instrumentCluster: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                VStack(spacing: 1) {
                    Text(speedString)
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text(isMetric ? "KM/H" : "MPH")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.65))
                }

                Text(gearString)
                    .font(.system(size: 26, weight: .heavy, design: .monospaced))
                    .foregroundColor(coordinator.telemetry.currentGear == -1 ? .orange : .cyan)
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .trailing, spacing: 2) {
                    Text(String(format: "%.0f RPM", coordinator.telemetry.engineRPM))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    if coordinator.currentResolvedSpec.effectiveMaxBoostBar > 0.05 {
                        Text(String(format: "+%.2f bar", coordinator.telemetry.boostBar))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.cyan)
                    }
                    Text(String(format: "Fuel %.0f%%", (coordinator.telemetry.fuelLiters / max(1, coordinator.telemetry.fuelCapacityLiters)) * 100))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(.white.opacity(0.75))
                }
            }

            // RPM bar
            let maxR = coordinator.currentManifest.engine.redlineRPM + coordinator.currentResolvedSpec.effectiveRedlineBonusRPM
            let rpmRatio = min(1.0, max(0.0, Double(coordinator.telemetry.engineRPM / max(1000, maxR))))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(rpmRatio > 0.88 ? Color.red : (rpmRatio > 0.72 ? Color.orange : Color.cyan))
                        .frame(width: geo.size.width * rpmRatio)
                }
            }
            .frame(width: 210, height: 7)

            if coordinator.activeMode == .timeTrial || coordinator.activeMode == .testTrack {
                HStack(spacing: 12) {
                    Text(String(format: "LAP %.2fs", coordinator.currentLapTimeSeconds))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(.yellow)
                    if let last = coordinator.lastLapTimeSeconds {
                        Text(String(format: "LAST %.2fs", last))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private var quickCarPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                toggleChip("Lights", active: coordinator.accessories.headlightsOn) {
                    coordinator.inputManager.queueToggleLights()
                }
                toggleChip("High", active: coordinator.accessories.highBeamsOn) {
                    coordinator.inputManager.queueToggleHighBeams()
                }
                toggleChip("Wipers", active: coordinator.accessories.wipersSpeed > 0) {
                    coordinator.inputManager.queueWipers()
                }
                toggleChip("Hazard", active: coordinator.accessories.hazardsOn) {
                    coordinator.inputManager.queueHazards()
                }
            }
            HStack(spacing: 6) {
                toggleChip("◀ Ind", active: coordinator.accessories.leftIndicatorOn) {
                    coordinator.inputManager.queueLeftIndicator()
                }
                toggleChip("Ind ▶", active: coordinator.accessories.rightIndicatorOn) {
                    coordinator.inputManager.queueRightIndicator()
                }
                toggleChip("Park", active: coordinator.accessories.parkingBrakeOn) {
                    coordinator.inputManager.queueParkingBrake()
                }
                toggleChip("Belt", active: coordinator.accessories.seatbeltFastened) {
                    coordinator.inputManager.queueSeatbelt()
                }
            }
            HStack(spacing: 6) {
                Picker("Weather", selection: $coordinator.weather) {
                    ForEach(WeatherCondition.allCases, id: \.self) { w in
                        Text(w.rawValue).tag(w)
                    }
                }
                .pickerStyle(.menu)
                Button("Horn") {
                    coordinator.inputManager.handleKeyDown(coordinator.saveData.settings.keyBindings.horn, bindings: coordinator.saveData.settings.keyBindings)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        coordinator.inputManager.handleKeyUp(coordinator.saveData.settings.keyBindings.horn)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(8)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
    }

    private func indicatorPill(_ text: String, active: Bool, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(active ? color : .white.opacity(0.28))
    }

    private func toggleChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(active ? Color.cyan.opacity(0.35) : Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
            .foregroundColor(.white)
    }

    private func holdButton(title: String, width: CGFloat, height: CGFloat, tint: Color = .white, onChange: @escaping (Bool) -> Void) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(.white)
            .frame(width: width, height: height)
            .background(tint.opacity(0.26), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(tint.opacity(0.65), lineWidth: 1.5))
            #if os(iOS)
            .overlay(MultiTouchHoldPad(onChange: onChange))
            #else
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in onChange(true) }
                    .onEnded { _ in onChange(false) }
            )
            #endif
    }
}

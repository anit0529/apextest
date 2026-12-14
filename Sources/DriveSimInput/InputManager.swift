import Foundation
import GameController
import DriveSimCore
import DriveSimPhysics
#if os(iOS)
import CoreMotion
import CoreHaptics
#endif

public final class InputManager: @unchecked Sendable {
    public var pressedKeys: Set<String> = []
    public var touchThrottle: Float = 0
    public var touchBrake: Float = 0
    public var touchClutch: Float = 0
    public var touchHandbrake: Float = 0
    public var touchSteerLeft: Bool = false
    public var touchSteerRight: Bool = false

    private var queuedShiftUp = false
    private var queuedShiftDown = false
    private var queuedToggleIgnition = false
    private var queuedCycleCamera = false
    private var queuedToggleLights = false
    private var queuedToggleHighBeams = false
    private var queuedLeftIndicator = false
    private var queuedRightIndicator = false
    private var queuedHazards = false
    private var queuedWipers = false
    private var queuedParkingBrake = false
    private var queuedSeatbelt = false

    private var gyroRollNormalized: Float = 0
    private var lastHapticTime: TimeInterval = 0

    #if os(iOS)
    private let motionManager = CMMotionManager()
    private var hapticEngine: CHHapticEngine?
    #endif

    public init() {
        setupControllers()
    }

    public func startMotionIfNeeded(mode: SteeringControlMode) {
        #if os(iOS)
        if mode == .gyroscopeTilt && motionManager.isDeviceMotionAvailable && !motionManager.isDeviceMotionActive {
            motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
            motionManager.startDeviceMotionUpdates()
        } else if mode != .gyroscopeTilt && motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
        #endif
    }

    public func prepareHaptics() {
        #if os(iOS)
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, hapticEngine == nil else { return }
        hapticEngine = try? CHHapticEngine()
        try? hapticEngine?.start()
        #endif
    }

    public func triggerHaptic(ffb: FFBFeedback, enabled: Bool) {
        guard enabled, ffb.intensity > 0.12 else { return }
        let now = Date.timeIntervalSinceReferenceDate
        guard now - lastHapticTime > 0.055 else { return }
        lastHapticTime = now

        #if os(iOS)
        guard let engine = hapticEngine else { return }
        let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: min(1.0, ffb.intensity))
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: ffb.eventType == .collisionImpact ? 0.9 : 0.45)
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [intensity, sharpness], relativeTime: 0)
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? player.start(atTime: CHHapticTimeImmediate)
        }
        #endif
    }

    public func queueShiftUp() { queuedShiftUp = true }
    public func queueShiftDown() { queuedShiftDown = true }
    public func queueToggleIgnition() { queuedToggleIgnition = true }
    public func queueCycleCamera() { queuedCycleCamera = true }
    public func queueToggleLights() { queuedToggleLights = true }
    public func queueToggleHighBeams() { queuedToggleHighBeams = true }
    public func queueLeftIndicator() { queuedLeftIndicator = true }
    public func queueRightIndicator() { queuedRightIndicator = true }
    public func queueHazards() { queuedHazards = true }
    public func queueWipers() { queuedWipers = true }
    public func queueParkingBrake() { queuedParkingBrake = true }
    public func queueSeatbelt() { queuedSeatbelt = true }

    public func handleKeyDown(_ key: String, bindings: KeyBindings) {
        let k = key.uppercased()
        let firstPress = !pressedKeys.contains(k)
        pressedKeys.insert(k)
        guard firstPress else { return }

        if k == bindings.shiftUp.uppercased() { queuedShiftUp = true }
        if k == bindings.shiftDown.uppercased() { queuedShiftDown = true }
        if k == bindings.ignition.uppercased() { queuedToggleIgnition = true }
        if k == bindings.cameraCycle.uppercased() { queuedCycleCamera = true }
        if k == bindings.headlights.uppercased() { queuedToggleLights = true }
        if k == bindings.highBeams.uppercased() { queuedToggleHighBeams = true }
        if k == bindings.leftIndicator.uppercased() { queuedLeftIndicator = true }
        if k == bindings.rightIndicator.uppercased() { queuedRightIndicator = true }
        if k == bindings.hazards.uppercased() { queuedHazards = true }
        if k == bindings.wipers.uppercased() { queuedWipers = true }
        if k == bindings.seatbelt.uppercased() { queuedSeatbelt = true }
        if k == "P" && bindings.wipers.uppercased() != "P" { queuedParkingBrake = true }
        if k == "N" { queuedParkingBrake = true }
    }

    public func handleKeyUp(_ key: String) {
        pressedKeys.remove(key.uppercased())
    }

    public struct PolledFrameInput: Sendable {
        public var controls = VehicleControlInputs()
        public var digitalLeft = false
        public var digitalRight = false
        public var analogSteerAxis: Float = 0
        public var cycleCamera = false
        public var toggleLights = false
        public var toggleHighBeams = false
        public var toggleLeftIndicator = false
        public var toggleRightIndicator = false
        public var toggleHazards = false
        public var cycleWipers = false
        public var toggleParkingBrake = false
        public var toggleSeatbelt = false
    }

    public func poll(settings: SimSettings) -> PolledFrameInput {
        var out = PolledFrameInput()
        let b = settings.keyBindings

        let keyThrottle: Float = (pressedKeys.contains(b.throttle.uppercased()) || pressedKeys.contains("UP")) ? 1.0 : 0.0
        let keyBrake: Float = (pressedKeys.contains(b.brake.uppercased()) || pressedKeys.contains("DOWN")) ? 1.0 : 0.0
        let keyClutch: Float = pressedKeys.contains(b.clutch.uppercased()) ? 1.0 : 0.0
        let keyHandbrake: Float = pressedKeys.contains(b.handbrake.uppercased()) ? 1.0 : 0.0

        out.digitalLeft = touchSteerLeft || pressedKeys.contains(b.steerLeft.uppercased()) || pressedKeys.contains("LEFT")
        out.digitalRight = touchSteerRight || pressedKeys.contains(b.steerRight.uppercased()) || pressedKeys.contains("RIGHT")

        var gpThrottle: Float = 0
        var gpBrake: Float = 0
        var gpSteer: Float = 0
        var gpHandbrake: Float = 0

        if let pad = GCController.controllers().first?.extendedGamepad {
            gpThrottle = pad.rightTrigger.value
            gpBrake = pad.leftTrigger.value
            gpSteer = pad.leftThumbstick.xAxis.value
            gpHandbrake = pad.buttonB.isPressed ? 1.0 : 0.0
        }

        #if os(iOS)
        if settings.steeringMode == .gyroscopeTilt, let motion = motionManager.deviceMotion {
            let maxRad = max(0.25, settings.gyroMaxTiltDegrees * .pi / 180.0)
            // Landscape steering pitch/roll
            gyroRollNormalized = Float(max(-1.0, min(1.0, motion.attitude.pitch / Double(maxRad))))
        }
        #endif

        out.controls.throttle = max(touchThrottle, max(keyThrottle, gpThrottle))
        out.controls.brake = max(touchBrake, max(keyBrake, gpBrake))
        out.controls.clutch = max(touchClutch, keyClutch)
        out.controls.handbrake = max(touchHandbrake, max(keyHandbrake, gpHandbrake))
        out.controls.hornActive = pressedKeys.contains(b.horn.uppercased())

        out.analogSteerAxis = settings.steeringMode == .gyroscopeTilt ? gyroRollNormalized : gpSteer

        out.controls.requestedShiftUp = queuedShiftUp; queuedShiftUp = false
        out.controls.requestedShiftDown = queuedShiftDown; queuedShiftDown = false
        out.controls.toggleIgnition = queuedToggleIgnition; queuedToggleIgnition = false

        out.cycleCamera = queuedCycleCamera; queuedCycleCamera = false
        out.toggleLights = queuedToggleLights; queuedToggleLights = false
        out.toggleHighBeams = queuedToggleHighBeams; queuedToggleHighBeams = false
        out.toggleLeftIndicator = queuedLeftIndicator; queuedLeftIndicator = false
        out.toggleRightIndicator = queuedRightIndicator; queuedRightIndicator = false
        out.toggleHazards = queuedHazards; queuedHazards = false
        out.cycleWipers = queuedWipers; queuedWipers = false
        out.toggleParkingBrake = queuedParkingBrake; queuedParkingBrake = false
        out.toggleSeatbelt = queuedSeatbelt; queuedSeatbelt = false

        return out
    }

    private func setupControllers() {
        NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self, let pad = (note.object as? GCController)?.extendedGamepad else { return }
            pad.rightShoulder.pressedChangedHandler = { _, _, pressed in
                if pressed { self.queueShiftUp() }
            }
            pad.leftShoulder.pressedChangedHandler = { _, _, pressed in
                if pressed { self.queueShiftDown() }
            }
            pad.buttonY.pressedChangedHandler = { _, _, pressed in
                if pressed { self.queueCycleCamera() }
            }
        }
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
    }
}

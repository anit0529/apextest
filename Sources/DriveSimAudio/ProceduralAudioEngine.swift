import Foundation
import AVFoundation
import DriveSimCore
import DriveSimVehicles
import DriveSimPhysics

public final class ProceduralAudioEngine: @unchecked Sendable {
    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private let lock = NSLock()

    private struct SynthParams {
        var rpm: Float = 800
        var redlineRPM: Float = 7000
        var throttle: Float = 0
        var boostBar: Float = 0
        var blowOffTimer: Float = 0
        var speedMps: Float = 0
        var tyreSlip: Float = 0
        var brakeScreech: Float = 0
        var engineRunning: Bool = false
        var isInteriorView: Bool = true
        var windowOpen: Float = 0
        var hornOn: Bool = false
        var indicatorTickTimer: Float = 0
        var collisionThudTimer: Float = 0
        var masterVol: Float = 0.85
        var engineVol: Float = 0.90
        var fxVol: Float = 0.85
        var baseNoteHz: Float = 32
        var cylinders: Int = 4
        var isEV: Bool = false
        var harmonicRichness: Float = 0.7
        var turboGain: Float = 0.5
        var hasPops: Bool = false
    }

    private var params = SynthParams()
    private var isStarted = false

    public init() {}

    public func start() {
        guard !isStarted else { return }
        let avEngine = AVAudioEngine()
        let outputFormat = avEngine.outputNode.outputFormat(forBus: 0)
        let sampleRate = Float(outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 44100)
        guard outputFormat.channelCount > 0 else {
            SimLogger.shared.log(.warning, "Audio", "No audio output channels available; running muted")
            return
        }

        var phase1: Float = 0
        var phase2: Float = 0
        var phase3: Float = 0
        var turboPhase: Float = 0
        var hornPhase1: Float = 0
        var hornPhase2: Float = 0
        var noiseState: UInt32 = 0x1234_5678
        var lpState: Float = 0
        var popBurst: Float = 0

        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            self.lock.lock()
            let p = self.params
            if self.params.blowOffTimer > 0 { self.params.blowOffTimer = max(0, self.params.blowOffTimer - Float(frameCount) / sampleRate) }
            if self.params.collisionThudTimer > 0 { self.params.collisionThudTimer = max(0, self.params.collisionThudTimer - Float(frameCount) / sampleRate) }
            self.lock.unlock()

            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let invSR = 1.0 / sampleRate
            let tau: Float = .pi * 2.0

            // Compute firing frequency
            let firingHz: Float
            if p.isEV {
                firingHz = 110.0 + (p.rpm / max(1000, p.redlineRPM)) * 950.0
            } else {
                let cylFactor = max(1.5, Float(p.cylinders) * 0.5)
                firingHz = max(18.0, (p.rpm / 60.0) * cylFactor * (p.baseNoteHz / 30.0))
            }

            // Cabin low-pass attenuation
            let cabinCutoff = p.isInteriorView ? (0.14 + p.windowOpen * 0.35 + p.throttle * 0.12) : 0.72

            for frame in 0..<Int(frameCount) {
                var sample: Float = 0

                if p.engineRunning {
                    phase1 = (phase1 + firingHz * invSR).truncatingRemainder(dividingBy: 1.0)
                    phase2 = (phase2 + firingHz * 2.0 * invSR).truncatingRemainder(dividingBy: 1.0)
                    phase3 = (phase3 + firingHz * 0.5 * invSR).truncatingRemainder(dividingBy: 1.0)

                    if p.isEV {
                        let whine = sin(phase1 * tau) * 0.45 + sin(phase2 * tau) * 0.15
                        sample += whine * (0.08 + p.throttle * 0.25) * p.engineVol
                    } else {
                        let fund = sin(phase1 * tau)
                        let sub = sin(phase3 * tau)
                        let harm = sin(phase2 * tau) + 0.45 * sin(phase2 * tau * 1.5)
                        let loadGain = 0.20 + p.throttle * 0.48 + (p.rpm / max(1000, p.redlineRPM)) * 0.22
                        let engineTone = (fund * 0.55 + sub * 0.35 + harm * 0.40 * p.harmonicRichness) * loadGain
                        sample += engineTone * p.engineVol
                    }

                    // Turbo spool whine
                    if p.boostBar > 0.05 && p.turboGain > 0.01 {
                        let turboHz = 1400.0 + p.boostBar * 1900.0
                        turboPhase = (turboPhase + turboHz * invSR).truncatingRemainder(dividingBy: 1.0)
                        sample += sin(turboPhase * tau) * min(0.18, p.boostBar * 0.09) * p.turboGain * p.engineVol
                    }
                }

                // Deterministic fast xorshift noise for wind, tyres, BOV & pops
                noiseState ^= noiseState << 13
                noiseState ^= noiseState >> 17
                noiseState ^= noiseState << 5
                let white = (Float(Int32(bitPattern: noiseState)) / Float(Int32.max))

                // Blow-off flutter
                if p.blowOffTimer > 0.001 {
                    let flutter = 0.5 + 0.5 * sin(p.blowOffTimer * 85.0)
                    sample += white * p.blowOffTimer * 0.35 * flutter * p.fxVol
                }

                // Exhaust decel pops
                if p.hasPops && p.engineRunning && p.throttle < 0.04 && p.rpm > p.redlineRPM * 0.42 {
                    if (noiseState & 0x7FFF) == 1 { popBurst = 0.45 }
                }
                if popBurst > 0.001 {
                    sample += white * popBurst * p.engineVol
                    popBurst *= 0.996
                }

                // Tyre squeal
                if p.tyreSlip > 0.18 && p.speedMps > 3.5 {
                    let slipGain = min(0.28, (p.tyreSlip - 0.18) * 0.45) * min(1.0, p.speedMps / 12.0)
                    turboPhase = (turboPhase + (920.0 + p.tyreSlip * 240.0) * invSR).truncatingRemainder(dividingBy: 1.0)
                    sample += (sin(turboPhase * tau) * 0.6 + white * 0.25) * slipGain * p.fxVol
                }

                // Wind & road noise
                let roadGain = min(0.16, (p.speedMps / 55.0) * 0.12)
                sample += white * roadGain * p.fxVol

                // Horn dual-tone (410 Hz + 515 Hz)
                if p.hornOn {
                    hornPhase1 = (hornPhase1 + 410.0 * invSR).truncatingRemainder(dividingBy: 1.0)
                    hornPhase2 = (hornPhase2 + 515.0 * invSR).truncatingRemainder(dividingBy: 1.0)
                    sample += (sin(hornPhase1 * tau) + sin(hornPhase2 * tau)) * 0.16 * p.fxVol
                }

                // Collision thud
                if p.collisionThudTimer > 0.001 {
                    sample += white * min(0.6, p.collisionThudTimer * 2.0) * p.fxVol
                }

                // Apply cabin acoustic low-pass & soft limiter
                lpState += (sample - lpState) * cabinCutoff
                let finalSample = max(-0.85, min(0.85, lpState * p.masterVol))

                for buf in abl {
                    if let ptr = buf.mData?.assumingMemoryBound(to: Float.self) {
                        ptr[frame] = finalSample
                    }
                }
            }
            return noErr
        }

        self.engine = avEngine
        self.sourceNode = node
        avEngine.attach(node)
        avEngine.connect(node, to: avEngine.mainMixerNode, format: outputFormat)
        do {
            try avEngine.start()
            isStarted = true
        } catch {
            SimLogger.shared.log(.warning, "Audio", "AVAudioEngine failed to start: \(error.localizedDescription)")
        }
    }

    public func stop() {
        engine?.stop()
        isStarted = false
    }

    public func update(
        telemetry: VehicleTelemetry,
        spec: ResolvedVehicleSpec,
        throttle: Float,
        accessories: VehicleAccessoryState,
        isInteriorView: Bool,
        settings: SimSettings
    ) {
        lock.lock()
        params.rpm = telemetry.engineRPM
        params.redlineRPM = spec.manifest.engine.redlineRPM + spec.effectiveRedlineBonusRPM
        params.throttle = throttle
        params.boostBar = telemetry.boostBar
        if telemetry.blowOffTriggered {
            params.blowOffTimer = 0.28
        }
        if telemetry.lastCollisionImpulse > 1.5 {
            params.collisionThudTimer = min(0.35, telemetry.lastCollisionImpulse * 0.03)
        }
        params.speedMps = telemetry.speedMps
        params.tyreSlip = telemetry.maxTyreSlip
        params.engineRunning = telemetry.engineRunning
        params.isInteriorView = isInteriorView
        params.windowOpen = accessories.windowsOpenRatio
        params.hornOn = accessories.hornPlaying
        params.masterVol = settings.masterVolume
        params.engineVol = settings.engineVolume
        params.fxVol = settings.effectsVolume
        params.baseNoteHz = spec.manifest.audio.baseNoteHz
        params.cylinders = max(2, spec.manifest.engine.cylinderCount)
        params.isEV = spec.manifest.engine.induction == .electricMotor
        params.harmonicRichness = spec.manifest.audio.harmonicRichness
        params.turboGain = spec.manifest.audio.turboWhineGain
        params.hasPops = spec.manifest.audio.hasExhaustPops
        lock.unlock()
    }
}

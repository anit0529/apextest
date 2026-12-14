import SwiftUI
import DriveSimCore
import DriveSimPhysics
#if os(iOS)
import UIKit
#endif

/// Top-priority realistic circular steering wheel control.
/// Supports smooth multi-turn circular touch/mouse dragging, natural return-to-center,
/// visual style customisation, and live force-feedback tremor.
public struct InteractiveSteeringWheelView: View {
    @ObservedObject var coordinator: SimulatorCoordinator
    var diameter: CGFloat = 190

    public init(coordinator: SimulatorCoordinator, diameter: CGFloat = 190) {
        self.coordinator = coordinator
        self.diameter = diameter
    }

    private var wheelStyle: SteeringWheelStyle {
        coordinator.currentRecord.customisation.steeringWheelStyle
    }

    private var visualAngleDeg: Double {
        Double(coordinator.telemetry.steeringWheelAngleDeg)
    }

    private var rimColor: Color {
        switch wheelStyle {
        case .factoryLeather: return Color(white: 0.16)
        case .sportAlcantara: return Color(red: 0.20, green: 0.21, blue: 0.24)
        case .gtCarbonFlatBottom: return Color(red: 0.11, green: 0.12, blue: 0.14)
        case .classicWoodRim: return Color(red: 0.48, green: 0.26, blue: 0.11)
        }
    }

    public var body: some View {
        let center = CGPoint(x: diameter * 0.5, y: diameter * 0.5)
        ZStack {
            // Subtle FFB halo when kerb/slip/impact occurs
            Circle()
                .stroke(
                    coordinator.ffb.intensity > 0.25
                        ? Color.orange.opacity(Double(coordinator.ffb.intensity) * 0.65)
                        : Color.white.opacity(0.08),
                    lineWidth: 4
                )
                .frame(width: diameter + 10, height: diameter + 10)

            // Rotating wheel body
            ZStack {
                // Outer rim
                Circle()
                    .stroke(rimColor, lineWidth: diameter * 0.12)
                    .shadow(color: .black.opacity(0.55), radius: 8, y: 4)

                // Grip bevel highlight
                Circle()
                    .stroke(Color.white.opacity(0.14), lineWidth: 1.5)
                    .padding(diameter * 0.05)

                // Top dead-center marker stripe
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.red)
                    .frame(width: 8, height: diameter * 0.13)
                    .offset(y: -diameter * 0.44)

                // Horizontal spoke
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(white: 0.24))
                    .frame(width: diameter * 0.78, height: diameter * 0.11)

                // Vertical lower spoke
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color(white: 0.24))
                    .frame(width: diameter * 0.12, height: diameter * 0.36)
                    .offset(y: diameter * 0.21)

                // Center airbag / boss hub
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color(white: 0.26), Color(white: 0.10)],
                            center: .center,
                            startRadius: 2,
                            endRadius: diameter * 0.18
                        )
                    )
                    .frame(width: diameter * 0.32, height: diameter * 0.32)
                    .overlay(
                        Circle().stroke(Color.white.opacity(0.20), lineWidth: 1)
                    )
                    .overlay(
                        Text(String(format: "%.0f°", coordinator.steeringController.wheelAngleDegrees))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.82))
                    )
            }
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(visualAngleDeg))
        }
        .frame(width: diameter + 14, height: diameter + 14)
        .contentShape(Circle())
        #if os(iOS)
        .overlay(
            MultiTouchWheelOverlay(
                diameter: diameter + 14,
                onBegin: { dx, dy in
                    coordinator.steeringController.beginWheelGrab(dxFromCenter: dx, dyFromCenter: dy)
                },
                onMove: { dx, dy in
                    coordinator.steeringController.updateWheelGrab(
                        dxFromCenter: dx,
                        dyFromCenter: dy,
                        spec: coordinator.currentManifest.steering,
                        sensitivity: coordinator.saveData.settings.steeringSensitivity,
                        dt: 1.0 / Float(coordinator.saveData.settings.targetFPS.rawValue)
                    )
                },
                onEnd: {
                    coordinator.steeringController.endWheelGrab()
                }
            )
        )
        #else
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    let dx = Float(value.location.x - center.x)
                    let dy = Float(value.location.y - center.y)
                    if !coordinator.steeringController.isGrabbingWheel {
                        coordinator.steeringController.beginWheelGrab(dxFromCenter: dx, dyFromCenter: dy)
                    } else {
                        coordinator.steeringController.updateWheelGrab(
                            dxFromCenter: dx,
                            dyFromCenter: dy,
                            spec: coordinator.currentManifest.steering,
                            sensitivity: coordinator.saveData.settings.steeringSensitivity,
                            dt: 1.0 / Float(coordinator.saveData.settings.targetFPS.rawValue)
                        )
                    }
                }
                .onEnded { _ in
                    coordinator.steeringController.endWheelGrab()
                }
        )
        #endif
    }
}

#if os(iOS)
private struct MultiTouchWheelOverlay: UIViewRepresentable {
    let diameter: CGFloat
    let onBegin: (Float, Float) -> Void
    let onMove: (Float, Float) -> Void
    let onEnd: () -> Void

    func makeUIView(context: Context) -> WheelTouchView {
        let v = WheelTouchView()
        v.onBegin = onBegin
        v.onMove = onMove
        v.onEnd = onEnd
        return v
    }

    func updateUIView(_ uiView: WheelTouchView, context: Context) {
        uiView.onBegin = onBegin
        uiView.onMove = onMove
        uiView.onEnd = onEnd
    }

    final class WheelTouchView: UIView {
        var onBegin: ((Float, Float) -> Void)?
        var onMove: ((Float, Float) -> Void)?
        var onEnd: (() -> Void)?
        private weak var trackedTouch: UITouch?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            backgroundColor = .clear
        }
        required init?(coder: NSCoder) { fatalError() }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard trackedTouch == nil, let first = touches.first else { return }
            trackedTouch = first
            let p = first.location(in: self)
            onBegin?(Float(p.x - bounds.midX), Float(p.y - bounds.midY))
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = trackedTouch, touches.contains(t) else { return }
            let p = t.location(in: self)
            onMove?(Float(p.x - bounds.midX), Float(p.y - bounds.midY))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = trackedTouch, touches.contains(t) else { return }
            trackedTouch = nil
            onEnd?()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = trackedTouch, touches.contains(t) else { return }
            trackedTouch = nil
            onEnd?()
        }
    }
}
#endif

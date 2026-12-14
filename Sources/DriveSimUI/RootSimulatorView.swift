import SwiftUI
import DriveSimCore

public struct RootSimulatorView: View {
    @StateObject private var coordinator = SimulatorCoordinator()

    public init() {}

    public var body: some View {
        Group {
            if coordinator.currentScreen == .driving {
                DrivingHUDView(coordinator: coordinator)
            } else {
                GarageAndMenusView(coordinator: coordinator)
            }
        }
        .frame(minWidth: 720, minHeight: 460)
        #if os(macOS)
        .onKeyPress(phases: [.down, .up]) { keyPress in
            let keyStr = keyLabel(for: keyPress)
            if keyPress.phase == .down {
                coordinator.inputManager.handleKeyDown(keyStr, bindings: coordinator.saveData.settings.keyBindings)
            } else {
                coordinator.inputManager.handleKeyUp(keyStr)
            }
            return .handled
        }
        #endif
    }

    #if os(macOS)
    private func keyLabel(for keyPress: KeyPress) -> String {
        switch keyPress.key {
        case .upArrow: return "UP"
        case .downArrow: return "DOWN"
        case .leftArrow: return "LEFT"
        case .rightArrow: return "RIGHT"
        case .space: return "SPACE"
        default: return keyPress.characters.uppercased()
        }
    }
    #endif
}

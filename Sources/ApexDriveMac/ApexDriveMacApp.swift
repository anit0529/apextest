import SwiftUI
import AppKit
import DriveSimUI

@main
struct ApexDriveMacApp: App {
    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("ApexDrive Simulator") {
            RootSimulatorView()
                .preferredColorScheme(.dark)
                .frame(minWidth: 1080, minHeight: 680)
        }
        .defaultSize(width: 1280, height: 780)
    }
}

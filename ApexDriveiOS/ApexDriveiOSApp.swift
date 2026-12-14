import SwiftUI
import DriveSimUI

@main
struct ApexDriveiOSApp: App {
    var body: some Scene {
        WindowGroup {
            RootSimulatorView()
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}

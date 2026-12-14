// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ApexDriveSim",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "DriveSimCore", targets: ["DriveSimCore"]),
        .library(name: "DriveSimVehicles", targets: ["DriveSimVehicles"]),
        .library(name: "DriveSimPhysics", targets: ["DriveSimPhysics"]),
        .library(name: "DriveSimInput", targets: ["DriveSimInput"]),
        .library(name: "DriveSimAudio", targets: ["DriveSimAudio"]),
        .library(name: "DriveSimRender", targets: ["DriveSimRender"]),
        .library(name: "DriveSimUI", targets: ["DriveSimUI"]),
        .executable(name: "ApexDriveMac", targets: ["ApexDriveMac"]),
        .executable(name: "ApexDriveQARunner", targets: ["ApexDriveQARunner"])
    ],
    targets: [
        .target(
            name: "DriveSimCore",
            path: "Sources/DriveSimCore"
        ),
        .target(
            name: "DriveSimVehicles",
            dependencies: ["DriveSimCore"],
            path: "Sources/DriveSimVehicles"
        ),
        .target(
            name: "DriveSimPhysics",
            dependencies: ["DriveSimCore", "DriveSimVehicles"],
            path: "Sources/DriveSimPhysics"
        ),
        .target(
            name: "DriveSimInput",
            dependencies: ["DriveSimCore", "DriveSimPhysics"],
            path: "Sources/DriveSimInput"
        ),
        .target(
            name: "DriveSimAudio",
            dependencies: ["DriveSimCore", "DriveSimPhysics"],
            path: "Sources/DriveSimAudio"
        ),
        .target(
            name: "DriveSimRender",
            dependencies: ["DriveSimCore", "DriveSimVehicles", "DriveSimPhysics"],
            path: "Sources/DriveSimRender"
        ),
        .target(
            name: "DriveSimUI",
            dependencies: [
                "DriveSimCore",
                "DriveSimVehicles",
                "DriveSimPhysics",
                "DriveSimInput",
                "DriveSimAudio",
                "DriveSimRender"
            ],
            path: "Sources/DriveSimUI"
        ),
        .executableTarget(
            name: "ApexDriveMac",
            dependencies: ["DriveSimCore", "DriveSimUI"],
            path: "Sources/ApexDriveMac"
        ),
        .executableTarget(
            name: "ApexDriveQARunner",
            dependencies: [
                "DriveSimCore",
                "DriveSimVehicles",
                "DriveSimPhysics",
                "DriveSimInput",
                "DriveSimRender"
            ],
            path: "Sources/ApexDriveQARunner"
        ),
        .testTarget(
            name: "DriveSimTests",
            dependencies: [
                "DriveSimCore",
                "DriveSimVehicles",
                "DriveSimPhysics",
                "DriveSimInput",
                "DriveSimAudio",
                "DriveSimRender"
            ],
            path: "Tests/DriveSimTests"
        )
    ]
)

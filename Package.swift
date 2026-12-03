// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "HeadPilot",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "HeadPilot", targets: ["HeadPilot"]),
    ],
    targets: [
        // Pure gesture logic: no system frameworks, fully unit-testable.
        .target(name: "HeadPilotCore"),
        // The menu bar app: AirPods motion, window switching, clicking, UI.
        .executableTarget(name: "HeadPilot", dependencies: ["HeadPilotCore"]),
        .testTarget(name: "HeadPilotCoreTests", dependencies: ["HeadPilotCore"]),
    ]
)

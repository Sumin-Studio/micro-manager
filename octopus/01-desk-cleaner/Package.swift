// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Octopus",
    platforms: [.macOS(.v14)],
    targets: [
        // The app: window, shortcut, text box, voice.
        .executableTarget(name: "Octopus", dependencies: ["OctopusKit"], path: "Sources/Octopus"),
        // The parts with no window: the plan, Claude, and the file mover.
        .target(name: "OctopusKit", path: "Sources/OctopusKit"),
        .testTarget(name: "OctopusKitTests", dependencies: ["OctopusKit"], path: "Tests/OctopusKitTests"),
    ]
)

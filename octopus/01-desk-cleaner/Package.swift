// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Octopus",
    platforms: [.macOS(.v14)],
    products: [
        // What the Micro Manager app links.
        .library(name: "DeskPet", targets: ["DeskPet"]),
        .library(name: "OctopusKit", targets: ["OctopusKit"]),
    ],
    targets: [
        // A small stand-alone app around DeskPet, for trying the desk pet on its own
        // (`swift run Octopus`). It shows the red circle.
        .executableTarget(name: "Octopus", dependencies: ["DeskPet", "OctopusKit"], path: "Sources/Octopus"),
        // The desk pet you can see: window, text box, voice, the walk.
        .target(name: "DeskPet", dependencies: ["OctopusKit"], path: "Sources/DeskPet"),
        // The parts with no window: the plan, Claude, and the file mover.
        .target(name: "OctopusKit", path: "Sources/OctopusKit"),
        .testTarget(name: "OctopusKitTests", dependencies: ["OctopusKit"], path: "Tests/OctopusKitTests"),
    ]
)

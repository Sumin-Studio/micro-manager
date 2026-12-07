// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Manager",
    platforms: [.macOS(.v14)],
    products: [
        // What the Micro Manager app links.
        .library(name: "ManagerKit", targets: ["ManagerKit"]),
    ],
    targets: [
        // The manager's rules, with no window and no macOS permissions: what counts as
        // off task, and how he climbs from a side-eye to closing the tab.
        .target(name: "ManagerKit", path: "Sources/ManagerKit"),
        .testTarget(name: "ManagerKitTests", dependencies: ["ManagerKit"], path: "Tests/ManagerKitTests"),
    ]
)

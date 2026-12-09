// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Avatar",
    platforms: [.macOS(.v14)],
    products: [
        // What the Micro Manager app links.
        .library(name: "AvatarKit", targets: ["AvatarKit"]),
    ],
    targets: [
        // Reading the 3D character: the list of animations he needs, the clip list that
        // comes out of Blender with the model, and cutting the model's one long animation
        // back into named clips. No window.
        .target(name: "AvatarKit", path: "Sources/AvatarKit"),
        // Looks at a model from the command line: which clips it has, and a picture of each.
        .executableTarget(name: "avatar-check", dependencies: ["AvatarKit"], path: "Sources/avatar-check"),
        .testTarget(
            name: "AvatarKitTests", dependencies: ["AvatarKit"], path: "Tests/AvatarKitTests",
            resources: [.copy("Fixtures")]
        ),
    ]
)

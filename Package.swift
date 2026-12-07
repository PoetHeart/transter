// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Transter",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Transter", targets: ["Transter"])
    ],
    targets: [
        .target(
            name: "TransterCore"
        ),
        .target(
            name: "TransterPlatform",
            dependencies: ["TransterCore"]
        ),
        .executableTarget(
            name: "Transter",
            dependencies: ["TransterCore", "TransterPlatform"]
        ),
        .testTarget(
            name: "TransterTests",
            dependencies: ["TransterCore", "TransterPlatform"]
        )
    ],
    swiftLanguageModes: [.v6]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "Transter", platforms: [.macOS(.v15)],
    products: [.executable(name: "Transter", targets: ["Transter"])],
    targets: [.target(name: "TransterCore"), .executableTarget(name: "Transter", dependencies: ["TransterCore"]),
              .testTarget(name: "TransterTests", dependencies: ["TransterCore", "Transter"])],
    swiftLanguageModes: [.v6])

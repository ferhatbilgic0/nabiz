// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Nabiz",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Nabiz", targets: ["Nabiz"]),
        .executable(name: "nabiz-cli", targets: ["nabiz-cli"]),
    ],
    // No third-party dependencies on purpose: smaller supply-chain attack surface.
    dependencies: [],
    targets: [
        .target(name: "NabizCore"),
        .executableTarget(name: "Nabiz", dependencies: ["NabizCore"]),
        .executableTarget(name: "nabiz-cli", dependencies: ["NabizCore"]),
        .testTarget(name: "NabizCoreTests", dependencies: ["NabizCore"]),
    ]
)

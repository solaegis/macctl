// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "macctl",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "macctl", targets: ["macctl"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.0"),
    ],
    targets: [
        .target(name: "MacCtlCore"),
        .executableTarget(
            name: "macctl",
            dependencies: [
                "MacCtlCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "MacCtlCoreTests",
            dependencies: ["MacCtlCore"]
        ),
    ]
)

// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "KeepAlive",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "KeepAlive", targets: ["KeepAlive"])
    ],
    targets: [
        .executableTarget(
            name: "KeepAlive",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "KeepAliveTests",
            dependencies: ["KeepAlive"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
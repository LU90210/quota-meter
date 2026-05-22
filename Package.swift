// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "UsageMenuBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "UsageMenuBar", targets: ["UsageMenuBar"]),
        .library(name: "UsageCore", targets: ["UsageCore"])
    ],
    targets: [
        .target(name: "UsageCore"),
        .executableTarget(
            name: "UsageMenuBar",
            dependencies: ["UsageCore"],
            linkerSettings: [
                .linkedFramework("AppKit")
            ]
        ),
        .testTarget(
            name: "UsageCoreTests",
            dependencies: ["UsageCore"]
        )
    ]
)

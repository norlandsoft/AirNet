// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AirNet",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "AirNetCore", targets: ["AirNetCore"]),
        .executable(name: "AirNet", targets: ["AirNet"]),
        .executable(name: "AirNetHelper", targets: ["AirNetHelper"])
    ],
    dependencies: [
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.1.3")
    ],
    targets: [
        .target(
            name: "AirNetCore",
            dependencies: [
                .product(name: "Yams", package: "Yams")
            ],
            path: "Sources/AirNetCore",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "AirNetHelper",
            dependencies: ["AirNetCore"],
            path: "Sources/AirNetHelper",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "AirNet",
            dependencies: ["AirNetCore"],
            path: "Sources/AirNet",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "AirNetCoreTests",
            dependencies: ["AirNetCore"],
            path: "Tests/AirNetCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)

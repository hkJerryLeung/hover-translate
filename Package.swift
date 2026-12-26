// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HoverTranslate",
    platforms: [
        .macOS(.v15)
    ],
    targets: [
        .executableTarget(
            name: "HoverTranslate",
            path: "Sources/HoverTranslate",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "HoverTranslateTests",
            dependencies: ["HoverTranslate"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)

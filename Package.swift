// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "LiveCaption",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LiveCaption", targets: ["LiveCaption"]),
        .executable(name: "LiveCaptionCoreChecks", targets: ["LiveCaptionCoreChecks"]),
        .executable(
            name: "LiveCaptionTranslationChecks",
            targets: ["LiveCaptionTranslationChecks"]
        )
    ],
    targets: [
        .target(name: "LiveCaptionCore"),
        .executableTarget(
            name: "LiveCaption",
            dependencies: ["LiveCaptionCore"]
        ),
        .executableTarget(
            name: "LiveCaptionCoreChecks",
            dependencies: ["LiveCaptionCore"]
        ),
        .executableTarget(
            name: "LiveCaptionTranslationChecks",
            dependencies: ["LiveCaptionCore"]
        )
    ]
)

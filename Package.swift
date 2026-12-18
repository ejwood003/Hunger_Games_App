// swift-tools-version: 6.2
// Builds the app's sources on macOS so the engine can be unit-tested with `swift test`
// without Xcode. The iOS app itself is built from `Hunger Games App.xcodeproj`.
import PackageDescription

let appSettings: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .swiftLanguageMode(.v5),
]

let package = Package(
    name: "HungerGamesEngine",
    platforms: [.macOS(.v15)],
    targets: [
        .target(
            name: "HungerGamesCore",
            path: "Hunger Games App",
            exclude: ["MyApp.swift", "Assets.xcassets"],
            resources: [.process("Content")],
            swiftSettings: appSettings
        ),
        .testTarget(
            name: "EngineTests",
            dependencies: ["HungerGamesCore"],
            path: "Tests/EngineTests",
            swiftSettings: appSettings
        ),
    ]
)

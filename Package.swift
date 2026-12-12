// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MeetingTranscriber",
    platforms: [.macOS("14.2")],  // Core Audio process taps need 14.2+
    products: [
        .executable(name: "meet", targets: ["meet"]),
        .executable(name: "MeetApp", targets: ["MeetApp"]),
    ],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift.git", from: "1.1.0"),
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
        .package(url: "https://github.com/sparkle-project/Sparkle.git", from: "2.10.1"),
    ],
    targets: [
        // Pure domain + ports + use cases. No frameworks, fully unit-testable.
        .target(name: "MeetingCore"),
        // Infrastructure: audio capture, WhisperKit, FluidAudio, persistence.
        .target(
            name: "MeetingAdapters",
            dependencies: [
                "MeetingCore",
                .product(name: "WhisperKit", package: "argmax-oss-swift"),
                .product(name: "FluidAudio", package: "FluidAudio"),
            ]
        ),
        .executableTarget(
            name: "meet",
            dependencies: [
                "MeetingCore",
                "MeetingAdapters",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            exclude: ["Info.plist"],
            linkerSettings: [
                // Embeds the usage descriptions macOS needs for mic + system audio capture.
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/meet/Info.plist",
                ]),
            ]
        ),
        // Menu bar app. Bundle it with scripts/bundle-app.sh so macOS grants it its own permissions.
        .executableTarget(
            name: "MeetApp",
            dependencies: ["MeetingCore", "MeetingAdapters", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [
                // Sparkle.framework is copied to Contents/Frameworks by scripts/bundle-app.sh.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(name: "MeetingCoreTests", dependencies: ["MeetingCore"]),
        .testTarget(name: "MeetingAdaptersTests", dependencies: ["MeetingAdapters"]),
    ]
)

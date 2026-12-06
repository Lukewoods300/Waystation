// swift-tools-version: 5.8
import PackageDescription

let package = Package(
    name: "WaystationAudio",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "WaystationAudioCore",
            targets: ["WaystationAudioCore"]
        ),
        .executable(
            name: "WaystationAudio",
            targets: ["WaystationAudio"]
        )
    ],
    targets: [
        .target(
            name: "WaystationAudioCore",
            dependencies: [],
            path: "Sources/WaystationAudioCore",
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("Accelerate")
            ]
        ),
        .executableTarget(
            name: "WaystationAudio",
            dependencies: ["WaystationAudioCore"],
            path: "Sources/WaystationAudio",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .testTarget(
            name: "WaystationAudioTests",
            dependencies: ["WaystationAudioCore"],
            path: "Tests/WaystationAudioTests"
        )
    ]
)

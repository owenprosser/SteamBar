// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SteamBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CIOAVService",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]),
        .target(name: "DeskHardware", dependencies: ["CIOAVService"], linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "SteamBarCore", dependencies: ["DeskHardware"]),
        .executableTarget(name: "SteamBar", dependencies: ["SteamBarCore", "DeskHardware"]),
        .executableTarget(name: "steambar-cli", dependencies: ["DeskHardware"]),
        .testTarget(name: "SteamBarCoreTests", dependencies: ["SteamBarCore", "DeskHardware"]),
        .testTarget(name: "DeskHardwareTests", dependencies: ["DeskHardware"]),
    ]
)

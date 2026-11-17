// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SteamBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DeskHardware"),
        .target(name: "SteamBarCore", dependencies: ["DeskHardware"]),
        .executableTarget(name: "SteamBar", dependencies: ["SteamBarCore", "DeskHardware"]),
        .testTarget(name: "SteamBarCoreTests", dependencies: ["SteamBarCore", "DeskHardware"]),
        .testTarget(name: "DeskHardwareTests", dependencies: ["DeskHardware"]),
    ]
)

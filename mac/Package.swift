// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SteamBar",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(
            name: "CIOAVService",
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreFoundation")]),
        .target(name: "DeskHardware", dependencies: ["CIOAVService"], linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "SteamBarCore", dependencies: ["DeskHardware"]),
        .executableTarget(
            name: "SteamBar",
            dependencies: ["SteamBarCore", "DeskHardware", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .executableTarget(name: "steambar-cli", dependencies: ["DeskHardware"]),
        .testTarget(name: "SteamBarCoreTests", dependencies: ["SteamBarCore", "DeskHardware"]),
        .testTarget(name: "DeskHardwareTests", dependencies: ["DeskHardware"]),
    ]
)

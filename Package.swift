// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacroBox",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "MacroBoxCore", targets: ["MacroBoxCore"]),
        .executable(name: "macrobox", targets: ["macrobox"]),
        .executable(name: "MacroBoxApp", targets: ["MacroBoxApp"]),
    ],
    targets: [
        .target(
            name: "MacroBoxCore",
            linkerSettings: [.linkedFramework("Virtualization"), .linkedFramework("IOKit")]
        ),
        .executableTarget(name: "macrobox", dependencies: ["MacroBoxCore"]),
        .executableTarget(name: "MacroBoxApp", dependencies: ["MacroBoxCore"]),
        .testTarget(name: "MacroBoxCoreTests", dependencies: ["MacroBoxCore"]),
    ]
)

// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "PetDesk",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Updates: checks the appcast, downloads and installs new versions (works inside the App Sandbox).
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .executableTarget(
            name: "PetDesk",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/PetDesk",
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        )
    ]
)

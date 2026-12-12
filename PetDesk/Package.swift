// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "PetDesk",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "PetDesk", path: "Sources/PetDesk")
    ]
)

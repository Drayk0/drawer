// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Drawer",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Drawer", path: "Sources")]
)

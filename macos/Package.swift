// swift-tools-version:5.9
// OpenDock – native macOS-Oberfläche (SwiftUI). Lizenz: GPL-3.0-or-later.
import PackageDescription

let package = Package(
    name: "OpenDockUI",
    defaultLocalization: "de",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "OpenDockUI", targets: ["OpenDockUI"])],
    targets: [
        .executableTarget(name: "OpenDockUI", path: "Sources/OpenDockUI")
    ]
)

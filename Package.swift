// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ToothGauge",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "ToothGauge", targets: ["ToothGauge"])],
    targets: [
        .target(name: "BatteryKit"),
        .executableTarget(name: "ToothGauge", dependencies: ["BatteryKit"]),
        .testTarget(name: "BatteryKitTests", dependencies: ["BatteryKit"]),
    ]
)

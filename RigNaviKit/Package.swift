// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RigNaviKit",
    platforms: [.iOS("16.4"), .macOS(.v13)],
    products: [.library(name: "RigNaviKit", targets: ["RigNaviKit"])],
    targets: [
        .target(name: "RigNaviKit"),
        .testTarget(name: "RigNaviKitTests", dependencies: ["RigNaviKit"]),
    ]
)

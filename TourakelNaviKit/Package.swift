// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TourakelNaviKit",
    platforms: [.iOS("16.4"), .macOS(.v13)],
    products: [.library(name: "TourakelNaviKit", targets: ["TourakelNaviKit"])],
    targets: [
        .target(name: "TourakelNaviKit"),
        .testTarget(name: "TourakelNaviKitTests", dependencies: ["TourakelNaviKit"]),
    ]
)

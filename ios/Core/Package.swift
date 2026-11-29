// swift-tools-version:5.9
// The app's logic with no UI: data model, maths, wording, the bike's Bluetooth protocol and sample data.
// A line-for-line port of the Android core (android/core), so both apps agree on every number.
import PackageDescription

let package = Package(
    name: "WaylinkCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "WaylinkCore", targets: ["WaylinkCore"])],
    targets: [
        .target(name: "WaylinkCore"),
        .testTarget(name: "WaylinkCoreTests", dependencies: ["WaylinkCore"]),
    ]
)

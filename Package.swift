// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Luma", platforms: [.macOS(.v13)], products: [.executable(name: "Luma", targets: ["Luma"])], targets: [
    .binaryTarget(name: "Sparkle", path: ".deps/Sparkle.xcframework"),
    .target(name: "CLumaRust", linkerSettings: [.unsafeFlags(["-Ltarget/release", "-lluma_search"])]),
    .target(name: "LumaCore", dependencies: ["CLumaRust"]),
    .executableTarget(name: "Luma", dependencies: ["LumaCore", "Sparkle"], linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
    .testTarget(name: "LumaCoreTests", dependencies: ["LumaCore"]),
    .testTarget(name: "LumaAppTests", dependencies: ["Luma"])
])

// swift-tools-version: 5.9
import Foundation
import PackageDescription

let environment = ProcessInfo.processInfo.environment
let local = environment["ALLBLUE_BUILD_FROM_SOURCE"] == "1" || environment["ALLBLUE_LIB_DIR"] != nil
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let atRepositoryRoot = FileManager.default.fileExists(atPath: root.appendingPathComponent("swift/Sources").path)
let sdkPath = atRepositoryRoot ? "swift/" : ""
let repoPath = atRepositoryRoot ? "" : "../"
let releaseFfiDirectory = root.appendingPathComponent(repoPath + "rust/target/release-ffi").standardized.path
let defaultLibraryDirectory = FileManager.default.fileExists(atPath: releaseFfiDirectory)
    ? releaseFfiDirectory
    : root.appendingPathComponent(repoPath + "rust/target/release").standardized.path
let libraryDirectory = environment["ALLBLUE_LIB_DIR"] ?? defaultLibraryDirectory

let releaseTargets: [Target] = [
    // BEGIN ALLBLUE NATIVE HASHES
    .binaryTarget(name: "ALLBlue", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-v0.4.4-apple-universal.xcframework.zip", checksum: "4c8626b84f5815b42252922e73a213f29f64ef49bcc5c9720cccfc5004091827"),
    .binaryTarget(name: "ALLBlueHid", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-hid-v0.4.4-apple-universal.xcframework.zip", checksum: "841f0c190c7ab608926cdb2ed85221f33234bd918449282ff9700ab521ae8981"),
    .binaryTarget(name: "ALLBlueIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-v0.4.4-ios.xcframework.zip", checksum: "22f3c511542aedb020ba323d589f5c91ba0f90d63b0b5be265ed492aad809732"),
    .binaryTarget(name: "ALLBlueWireless", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-wireless-v0.4.4-apple-universal.xcframework.zip", checksum: "798057ac88617d283732cdda9561b089faee6c3938f41f38b61b6cf4a9387b02"),
    .binaryTarget(name: "ALLBlueWirelessIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-wireless-v0.4.4-ios.xcframework.zip", checksum: "696b2b2c08fb85bbafe5cf88c12088d50f3c88883c237ad872fdb0647abca23e"),
    .binaryTarget(name: "ALLBlueBluetooth", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-bluetooth-v0.4.4-apple-universal.xcframework.zip", checksum: "2badc5d257d508ad257f0c1aabbfe340177efb114a9afbc8844a737a137e1330"),
    .binaryTarget(name: "ALLBlueBluetoothIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-bluetooth-v0.4.4-ios.xcframework.zip", checksum: "419636057831d2413bb204d06610e4cdb0200be2e019503f4a429b6df92429a6"),
    .binaryTarget(name: "ALLBlueNet", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-net-v0.4.4-apple-universal.xcframework.zip", checksum: "34e0dff26cedf62a57be24f000f0b257478a85b60a6a5eb583fa9257d950e227"),
    .binaryTarget(name: "ALLBlueNetIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.4/allblue-net-v0.4.4-ios.xcframework.zip", checksum: "999bd69c4328cbac25c7bdd96ca5f724412b7686f57fe10bac34e2b16da24ed8"),
    // END ALLBLUE NATIVE HASHES
]

// The framework and its Swift overlay have the same public name. Give only
// the package graph node a different name. The archive keeps its original name.
func binary(_ name: String, pins: [Target]) -> Target {
    let node = name + "Native"
    let pin = pins.first(where: { $0.name == name })
    if let path = pin?.path {
        return .binaryTarget(name: node, path: path)
    }
    guard let source = pin?.url.flatMap(URL.init(string:)), let checksum = pin?.checksum else {
        return .binaryTarget(name: node, path: repoPath + "dist/" + name + ".xcframework")
    }
    let url = environment["ALLBLUE_MIRROR_URL"].flatMap(URL.init(string:)).map {
        $0.appendingPathComponent(source.deletingLastPathComponent().lastPathComponent)
            .appendingPathComponent(source.lastPathComponent)
    } ?? source
    return .binaryTarget(name: node, url: url.absoluteString, checksum: checksum)
}

func targets(_ name: String, library: String) -> [Target] {
    let apple = BuildSettingCondition.when(platforms: [.iOS, .macOS])
    var settings: [LinkerSetting] = [
        .linkedFramework("CoreFoundation", apple), .linkedFramework("IOKit", .when(platforms: [.macOS])),
        .linkedFramework("Foundation", apple), .linkedLibrary("objc", apple)
    ]
    if name == "ALLBlue" {
        settings += [.linkedFramework("CoreBluetooth", apple), .linkedFramework("ExternalAccessory", apple),
                     .linkedFramework("IOBluetooth", .when(platforms: [.macOS])), .linkedFramework("Security", apple)]
    }
    if local {
        let cargoName = library + "_ffi"
        func exists(_ stem: String) -> Bool {
            ["a", "so", "dylib"].contains {
                FileManager.default.fileExists(atPath: "\(libraryDirectory)/lib\(stem).\($0)")
            }
        }
        let stem = exists(library) || !exists(cargoName) ? library : cargoName
        settings += [.unsafeFlags(["-L", libraryDirectory, "-Xlinker", "-rpath", "-Xlinker", libraryDirectory]),
                    .linkedLibrary(stem)]
    }
    let bridge = "C" + name
    let binary: Target.Dependency = .target(name: name + "Native")
    let bridgeDependencies: [Target.Dependency] = !local && name == "ALLBlueHid" ? [binary] : []
    let testDependencies: [Target.Dependency] = [.target(name: name), .target(name: bridge)]
        + (!local && name == "ALLBlue" ? [binary] : [])
    return [
        .target(name: bridge, dependencies: bridgeDependencies, path: sdkPath + "Sources/" + bridge, linkerSettings: settings),
        .target(name: name, dependencies: [.target(name: bridge)], path: sdkPath + "Sources/" + name, resources: [.copy("PrivacyInfo.xcprivacy")]),
        .testTarget(name: name + "Tests", dependencies: testDependencies, path: sdkPath + "Tests/" + name + "Tests")
    ]
}

// Each product links one native binary while sharing the same overlay module.
let baseBinaries = ["ALLBlue", "ALLBlueHid"]
let variants = ["ALLBlueIOS", "ALLBlueWireless", "ALLBlueWirelessIOS",
                "ALLBlueBluetooth", "ALLBlueBluetoothIOS", "ALLBlueNet", "ALLBlueNetIOS"]
let binaries = local ? [] : baseBinaries + variants.filter { name in
    releaseTargets.contains(where: { $0.name == name })
}
let products = baseBinaries.map { name in
    Product.library(name: name, targets: local || name == "ALLBlueHid" ? [name] : [name, name + "Native"])
} + binaries.filter { !baseBinaries.contains($0) }.map { name in
    Product.library(name: name, targets: ["ALLBlue", name + "Native"])
}

let package = Package(
    name: "ALLBlue",
    platforms: [.macOS(.v10_15), .iOS(.v13)],
    products: products,
    targets: binaries.map { binary($0, pins: releaseTargets) }
        + targets("ALLBlue", library: "allblue") + targets("ALLBlueHid", library: "allblue_hid")
)

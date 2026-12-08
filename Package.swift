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
    .binaryTarget(name: "ALLBlue", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-v0.2.10-apple-universal.xcframework.zip", checksum: "d8d72bb1d7979416beba30dd7b30c3eac4b3d4c6422845f1dc450e589e687b10"),
    .binaryTarget(name: "ALLBlueHid", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-hid-v0.2.10-apple-universal.xcframework.zip", checksum: "8272d6bd87976b4e089e3bac5c1287d3ab9f02fdcafe34de334ebf294d2d3f01"),
    .binaryTarget(name: "ALLBlueIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-v0.2.10-ios.xcframework.zip", checksum: "02f20937b499faf6ae0260e020c06bc605b27919fca0d612fee38e21f5dc710c"),
    .binaryTarget(name: "ALLBlueWireless", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-wireless-v0.2.10-apple-universal.xcframework.zip", checksum: "a688710787ea9967b356ecfa72e048c26e4bcbc2044b88d6d22e1cddc3299403"),
    .binaryTarget(name: "ALLBlueWirelessIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-wireless-v0.2.10-ios.xcframework.zip", checksum: "60c360c8636591195d3ff3dd8b8b19c04d21be0b138bf3b37f07f2e94852a5ab"),
    .binaryTarget(name: "ALLBlueBluetooth", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-bluetooth-v0.2.10-apple-universal.xcframework.zip", checksum: "89c09cfefc60a244045660a8d7520cfd731ec7cddb7c714ad9396848c70f92b1"),
    .binaryTarget(name: "ALLBlueBluetoothIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-bluetooth-v0.2.10-ios.xcframework.zip", checksum: "6a8eb09946f4f41d8a880ecd2d40b52a3eff2b2b9f3a1ded34514c1a65bb546b"),
    .binaryTarget(name: "ALLBlueNet", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-net-v0.2.10-apple-universal.xcframework.zip", checksum: "70a206b26db43ae9ef6df3d39b1ec21b6614cfd447b9fb9f71b368486c2b5a8f"),
    .binaryTarget(name: "ALLBlueNetIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.2.10/allblue-net-v0.2.10-ios.xcframework.zip", checksum: "26d16bf67c2cbb0d64c62f662ec40e8e5ee38f91a9add26885bf3e656c60bbb4"),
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

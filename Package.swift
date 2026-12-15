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
    .binaryTarget(name: "ALLBlue", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-v0.4.2-apple-universal.xcframework.zip", checksum: "5eabf9126cb7466077c83e5b112e16aeb60f1526f51d07aa0c45af381f703e75"),
    .binaryTarget(name: "ALLBlueHid", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-hid-v0.4.2-apple-universal.xcframework.zip", checksum: "d46eabb9097a7ac7b17e85e50b084debc5c44b022d53d86386e784863465ac80"),
    .binaryTarget(name: "ALLBlueIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-v0.4.2-ios.xcframework.zip", checksum: "59d6305a40ba314caad85494a62f464a971199966620bc83917feb88865c311c"),
    .binaryTarget(name: "ALLBlueWireless", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-wireless-v0.4.2-apple-universal.xcframework.zip", checksum: "ae94e8da9da3835bb6c352cc94d4ceb157d3af6ae653b1ae46ec1d236a684033"),
    .binaryTarget(name: "ALLBlueWirelessIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-wireless-v0.4.2-ios.xcframework.zip", checksum: "b815318bb0daab1cc5415ebb704fd7355eec4551aa0df6ad081a9cf83313ff7c"),
    .binaryTarget(name: "ALLBlueBluetooth", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-bluetooth-v0.4.2-apple-universal.xcframework.zip", checksum: "35fdb3da6dd8e7db3f7a13e48def1cd2914a619f57983c78471f2a84bc56d607"),
    .binaryTarget(name: "ALLBlueBluetoothIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-bluetooth-v0.4.2-ios.xcframework.zip", checksum: "4ce9e3b44aa6ecbef8e79b9cbccb94ca23b870787b256f9ee9c58e2d7add27d1"),
    .binaryTarget(name: "ALLBlueNet", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-net-v0.4.2-apple-universal.xcframework.zip", checksum: "70b1000d351182a03d238edb084d6e091da4fe840985a2a44984a7e309363910"),
    .binaryTarget(name: "ALLBlueNetIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.2/allblue-net-v0.4.2-ios.xcframework.zip", checksum: "deec9a88b1a99fcf53db696afbbf414acc94927142d7e13b1cdb3748ee48e7ce"),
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

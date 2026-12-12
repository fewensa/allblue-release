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
    .binaryTarget(name: "ALLBlue", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-v0.4.1-apple-universal.xcframework.zip", checksum: "ccc6f12cbffd69730bc1d9b05d654db7501554d607ce32b1253ada7c6d523016"),
    .binaryTarget(name: "ALLBlueHid", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-hid-v0.4.1-apple-universal.xcframework.zip", checksum: "3c7b8fc4366438f44a1422f8d9373c6fb6669da50a4939b2929bbf7d5360c537"),
    .binaryTarget(name: "ALLBlueIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-v0.4.1-ios.xcframework.zip", checksum: "114b7977566c4190ea7975bc45f23b07de535bed4054d1b3aca3d64ff3858b83"),
    .binaryTarget(name: "ALLBlueWireless", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-wireless-v0.4.1-apple-universal.xcframework.zip", checksum: "826683e6bbdfbba3de7c7e97c0296f5ee82ee7bd899d281a0ed8e8a81ef93cd4"),
    .binaryTarget(name: "ALLBlueWirelessIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-wireless-v0.4.1-ios.xcframework.zip", checksum: "0436825aa90ceae628ae4a7c3e664b2c1dbc645ae2b91a860fb28de6b0ba5f71"),
    .binaryTarget(name: "ALLBlueBluetooth", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-bluetooth-v0.4.1-apple-universal.xcframework.zip", checksum: "d0f853775cd3ea69e2a29d987d0fe24a8e03316843c0ad0070d90a400efa871a"),
    .binaryTarget(name: "ALLBlueBluetoothIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-bluetooth-v0.4.1-ios.xcframework.zip", checksum: "8d5f97f518dbb35768d1f52a7b90a5db6f798e59f816d8dbdaa4dc726882fb2a"),
    .binaryTarget(name: "ALLBlueNet", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-net-v0.4.1-apple-universal.xcframework.zip", checksum: "df66c8ece080e89da7d4f0e46b4622c7f532d1b4e7370cacf324efe1e3862d3f"),
    .binaryTarget(name: "ALLBlueNetIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.4.1/allblue-net-v0.4.1-ios.xcframework.zip", checksum: "8fdcc7eedb7d8ef5a5d4a4b8652deb17fc815ad642c613d3556113902ee490b3"),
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

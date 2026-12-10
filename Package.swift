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
    .binaryTarget(name: "ALLBlue", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-v0.3.0-apple-universal.xcframework.zip", checksum: "0039a23dc8c37eafc7d321856ff83129adab2c6f88c9a30e42bcd5554e5769bd"),
    .binaryTarget(name: "ALLBlueHid", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-hid-v0.3.0-apple-universal.xcframework.zip", checksum: "4ff683ea3c519bff17bfd256a9ef6a040d84c3f723755bcd153d46ea5233dcf0"),
    .binaryTarget(name: "ALLBlueIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-v0.3.0-ios.xcframework.zip", checksum: "8a8d90dadda0e654a413b2824cfdaeac3cae14035069923c4f7f7368dac75159"),
    .binaryTarget(name: "ALLBlueWireless", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-wireless-v0.3.0-apple-universal.xcframework.zip", checksum: "61e056317a171609448c9eb90dfc409e0fb2422bd6052720f6860a4ab6d1bbc4"),
    .binaryTarget(name: "ALLBlueWirelessIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-wireless-v0.3.0-ios.xcframework.zip", checksum: "c0d5f3dc34a52fe56f1d2ce6671205b5edfcbd3abc4a03b091302dacaf4e3cb7"),
    .binaryTarget(name: "ALLBlueBluetooth", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-bluetooth-v0.3.0-apple-universal.xcframework.zip", checksum: "49c7bdd37f331407238069f288ab22b4df5edb8b1e47191fe680a8d3f1ef2068"),
    .binaryTarget(name: "ALLBlueBluetoothIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-bluetooth-v0.3.0-ios.xcframework.zip", checksum: "bb14565196190f662c27a5bc9689f5bbd3313b08f26a3ffbc861ae02da782c8e"),
    .binaryTarget(name: "ALLBlueNet", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-net-v0.3.0-apple-universal.xcframework.zip", checksum: "5560ca877106a0e32d14e3cfad1705643013e558a4f8bcef04ae738a7ce85288"),
    .binaryTarget(name: "ALLBlueNetIOS", url: "https://github.com/fewensa/allblue/releases/download/v0.3.0/allblue-net-v0.3.0-ios.xcframework.zip", checksum: "8ffe0aabf26737ad55bfaf5a6748783922e7d3e4a35e9cfc85e0dabb96a966d7"),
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

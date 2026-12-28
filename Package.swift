// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "LedgerCore", products: [.library(name: "LedgerCore", targets: ["LedgerCore"])], targets: [.target(name: "LedgerCore", path: "Core"), .testTarget(name: "CoreTests", dependencies: ["LedgerCore"], path: "Tests/CoreTests")])

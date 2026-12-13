// swift-tools-version: 5.9
import PackageDescription

let package = Package(
  name: "BasaltBar",
  platforms: [.macOS(.v14)],
  targets: [
    .executableTarget(name: "BasaltBar"),
    .testTarget(name: "BasaltBarTests", dependencies: ["BasaltBar"]),
  ])

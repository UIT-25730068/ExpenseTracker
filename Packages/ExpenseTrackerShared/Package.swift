// swift-tools-version:5.9
import PackageDescription

/// Request/response contracts shared by the Vapor backend and the iOS app.
/// Foundation-only on purpose: no Vapor, no UIKit/SwiftUI.
let package = Package(
    name: "ExpenseTrackerShared",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "ExpenseTrackerShared", targets: ["ExpenseTrackerShared"])
    ],
    targets: [
        .target(name: "ExpenseTrackerShared"),
        .testTarget(name: "ExpenseTrackerSharedTests", dependencies: ["ExpenseTrackerShared"])
    ]
)

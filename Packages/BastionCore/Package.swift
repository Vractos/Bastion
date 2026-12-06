// swift-tools-version: 6.4
import PackageDescription

// Gotcha: Xcode's SWIFT_APPROACHABLE_CONCURRENCY setting turns these on for the app and the
// daemon, but build settings do not reach a package. Without them a `nonisolated async`
// function would run on the caller's actor in the targets and on the global executor here,
// so moving code into the package would quietly change where it runs. Default main-actor
// isolation stays off on purpose: the engine must not run on the main actor.
let upcomingFeatures: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "BastionCore",
    platforms: [.macOS(.v27)],
    products: [
        // Linked by the app and the daemon, and three kinds of code: the wire contract (the
        // request, reply and status types and the values they carry), the policy functions
        // both sides call, and the app's own pure logic, kept here so `swift test` covers it.
        // The daemon links that last part but never uses it: the folders Watching/ (all but
        // UsageMeasurement), Notifications/, Preferences/, Starters/ and Onboarding/, and the
        // files README.md lists in the shared folders (the XPC client, BlockDecider and a few
        // more).
        .library(name: "BastionCore", targets: ["BastionCore"]),
        // Daemon only: the state, the policy and the hosts file. The app must never link this,
        // which is what keeps "policy is enforced only in the daemon" true at compile time.
        .library(name: "BastionEngine", targets: ["BastionEngine"]),
        // App only: the English wording of the interface and the banners, Foundation only, so
        // `swift test` covers it. The daemon never links this; it has nothing to say to a person.
        .library(name: "BastionWording", targets: ["BastionWording"]),
    ],
    targets: [
        .target(name: "BastionCore", swiftSettings: upcomingFeatures),
        .target(name: "BastionEngine", dependencies: ["BastionCore"], swiftSettings: upcomingFeatures),
        .target(name: "BastionWording", dependencies: ["BastionCore"], swiftSettings: upcomingFeatures),
        .target(
            name: "BastionTestSupport",
            dependencies: ["BastionCore"],
            path: "Tests/BastionTestSupport",
            swiftSettings: upcomingFeatures
        ),
        .testTarget(
            name: "BastionCoreTests",
            dependencies: ["BastionCore", "BastionTestSupport"],
            swiftSettings: upcomingFeatures
        ),
        .testTarget(
            name: "BastionEngineTests",
            dependencies: ["BastionEngine", "BastionTestSupport"],
            swiftSettings: upcomingFeatures
        ),
        .testTarget(
            name: "BastionWordingTests",
            dependencies: ["BastionWording", "BastionTestSupport"],
            swiftSettings: upcomingFeatures
        ),
    ],
    swiftLanguageModes: [.v6]
)

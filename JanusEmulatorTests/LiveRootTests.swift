import XCTest
@testable import Janus_Emulator

/// End-to-end run of the rooted pipeline against a real emulator. Slow (several minutes) and needs
/// the Android SDK, so it only runs with `TEST_RUNNER_JANUS_LIVE=1 xcodebuild … test`.
/// The Grant step waits for a tap in the emulator window.
final class LiveRootTests: XCTestCase {
    func testRootedPipelineEndToEnd() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["JANUS_LIVE"] == "1", "Set JANUS_LIVE=1 to run.")
        let paths = await Paths.resolve()
        for step in Steps.steps(for: .rooted) {
            let ctx = StepContext(paths: paths, variant: .rooted,
                                  log: { print("[\(step.id)] \($0)") }, progress: { _ in })
            if case .satisfied(let detail) = await step.check(ctx) {
                print("✓ \(step.id) \(detail ?? "")"); continue
            }
            print("▶︎ \(step.id)")
            try await step.perform(ctx)
            let after = await step.check(ctx)
            guard case .satisfied(let detail) = after else { return XCTFail("\(step.id) still fails: \(after)") }
            print("✓ \(step.id) \(detail ?? "")")
        }
    }
}

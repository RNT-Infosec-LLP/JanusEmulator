import Foundation

enum StepGroup: String, Sendable {
    case prerequisites = "Prerequisites"
    case emulator = "Emulator setup"
}

enum CheckResult: Sendable, Equatable {
    case satisfied(String? = nil)
    case missing(String)
    case blocked(String)
}

/// What the UI shows for a step (DESIGN.md §2.3).
enum StepStatus: Equatable, Sendable {
    case unknown
    case checking
    case satisfied(String?)
    case missing(String)
    case running(Double?)
    case needsUser(String)
    case failed(String)
    case blocked(String)

    var isSatisfied: Bool { if case .satisfied = self { true } else { false } }

    init(_ result: CheckResult) {
        switch result {
        case .satisfied(let detail): self = .satisfied(detail)
        case .missing(let reason): self = .missing(reason)
        case .blocked(let reason): self = .blocked(reason)
        }
    }
}

enum StepError: LocalizedError {
    case notImplemented(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notImplemented(let step): "“\(step)” installer isn’t built yet."
        case .failed(let message): message
        }
    }
}

/// Everything a step needs while it runs.
struct StepContext: Sendable {
    let paths: Paths
    var variant: EmulatorVariant = .rooted
    let log: @Sendable (String) -> Void
    let progress: @Sendable (Double?) -> Void
}

/// One prerequisite or setup action (SDD §4.3).
protocol PipelineStep: Sendable {
    var id: String { get }
    var title: String { get }
    var subtitle: String { get }
    var symbol: String { get }
    var group: StepGroup { get }
    /// Which emulator variants need this step. Root-only steps are skipped for stock emulators.
    var variants: Set<EmulatorVariant> { get }

    /// Fast and side-effect free.
    func check(_ ctx: StepContext) async -> CheckResult
    /// Does the work. Must be safe to re-run.
    func perform(_ ctx: StepContext) async throws
}

extension PipelineStep {
    var variants: Set<EmulatorVariant> { Set(EmulatorVariant.allCases) }

    func perform(_ ctx: StepContext) async throws {
        throw StepError.notImplemented(title)
    }
}

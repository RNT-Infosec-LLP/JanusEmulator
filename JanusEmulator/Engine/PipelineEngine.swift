import Foundation
import Observation

struct LogLine: Identifiable, Sendable {
    enum Kind: Sendable { case command, output, error, info }
    let id = UUID()
    let stepID: String?
    let kind: Kind
    let text: String
}

/// Runs the ordered steps: check everything, then install what's missing (SDD §4.4).
@MainActor
@Observable
final class PipelineEngine {
    /// Rooted or stock. Saved in UserDefaults (`janus.variant`). Switching re-checks everything.
    private(set) var variant: EmulatorVariant
    var steps: [any PipelineStep] { Steps.steps(for: variant) }
    private(set) var statuses: [String: StepStatus] = [:]
    private(set) var log: [LogLine] = []
    private(set) var isRunning = false
    private(set) var paths: Paths?

    private var runTask: Task<Void, Never>?

    init(variant: EmulatorVariant? = nil) {
        self.variant = variant
            ?? UserDefaults.standard.string(forKey: "janus.variant").flatMap(EmulatorVariant.init(rawValue:))
            ?? .rooted
        for step in Steps.all { statuses[step.id] = .unknown }
    }

    func setVariant(_ newValue: EmulatorVariant) async {
        guard newValue != variant, !isRunning else { return }
        variant = newValue
        UserDefaults.standard.set(newValue.rawValue, forKey: "janus.variant")
        for step in Steps.all { statuses[step.id] = .unknown }
        append(.info, "Switched to the \(newValue.label.lowercased()) emulator (\(newValue.avdName)).", step: nil)
        await checkAll()
    }

    func status(of step: any PipelineStep) -> StepStatus { statuses[step.id] ?? .unknown }

    var isReady: Bool { steps.allSatisfy { status(of: $0).isSatisfied } }
    var hasFailure: Bool {
        statuses.values.contains { if case .failed = $0 { true } else { false } }
    }
    var satisfiedCount: Int { steps.filter { status(of: $0).isSatisfied }.count }

    func steps(in group: StepGroup) -> [any PipelineStep] { steps.filter { $0.group == group } }

    // MARK: Actions

    func checkAll() async {
        let paths = await Paths.resolve()
        self.paths = paths
        append(.info, "SDK: \(paths.sdkRoot.path)", step: nil)
        for step in steps {
            statuses[step.id] = .checking
            let result = await step.check(context(for: step, paths: paths))
            statuses[step.id] = StepStatus(result)
        }
        append(.info, "\(satisfiedCount) of \(steps.count) steps already done.", step: nil)
    }

    func setUp() {
        guard !isRunning else { return }
        runTask = Task { await run() }
    }

    func cancel() {
        runTask?.cancel()
    }

    /// "Clear cache & files": stops the Janus emulators, deletes their AVDs and Janus's data
    /// (see EmulatorCleaner), then re-checks every step so the list shows what Set Up will redo.
    func clearCacheAndFiles() async {
        guard !isRunning else { return }
        isRunning = true
        let paths = await Paths.resolve()
        self.paths = paths
        append(.info, "Clearing emulator cache and files…", step: nil)
        do {
            try await EmulatorCleaner.clear(paths) { [weak self] line in
                Task { @MainActor in self?.append(.output, line, step: nil) }
            }
        } catch {
            append(.error, error.localizedDescription, step: nil)
        }
        isRunning = false
        for step in Steps.all { statuses[step.id] = .unknown }
        await checkAll()
    }

    private func run() async {
        isRunning = true
        defer { isRunning = false }
        let paths = await Paths.resolve()
        self.paths = paths

        for step in steps {
            if Task.isCancelled { append(.info, "Cancelled.", step: nil); return }
            let ctx = context(for: step, paths: paths)
            statuses[step.id] = .checking
            if case .satisfied(let d) = await step.check(ctx) { statuses[step.id] = .satisfied(d); continue }

            statuses[step.id] = .running(nil)
            append(.info, "▶︎ \(step.title)", step: step.id)
            do {
                try await step.perform(ctx)
                let verify = await step.check(ctx)
                guard case .satisfied = verify else {
                    statuses[step.id] = .failed("Finished, but the check still fails.")
                    return
                }
                statuses[step.id] = StepStatus(verify)
            } catch {
                statuses[step.id] = .failed(error.localizedDescription)
                append(.error, error.localizedDescription, step: step.id)
                return
            }
        }
    }

    // MARK: Helpers

    private func context(for step: any PipelineStep, paths: Paths) -> StepContext {
        let id = step.id
        return StepContext(
            paths: paths,
            variant: variant,
            log: { [weak self] line in Task { @MainActor in self?.append(.output, line, step: id) } },
            progress: { [weak self] value in Task { @MainActor in self?.statuses[id] = .running(value) } }
        )
    }

    func append(_ kind: LogLine.Kind, _ text: String, step: String?) {
        log.append(LogLine(stepID: step, kind: kind, text: text))
        if log.count > 5000 { log.removeFirst(log.count - 5000) }
    }
}

import SwiftUI
import ScrubPonyCore

/// Drives the Scrub screen: holds the options, runs a batch through the shared
/// `ScrubEngine`, and publishes progress. Mirrors Android's `ScrubViewModel`
/// (Idle → Processing → Done).
@MainActor
final class ScrubModel: ObservableObject {

    enum Phase {
        case idle
        case processing(done: Int, total: Int)
        case done(BatchSummary)
    }

    @Published private(set) var phase: Phase = .idle

    /// Set if the working directory couldn't be created (rare); surfaced to the
    /// user instead of crashing.
    @Published private(set) var setupError: String?

    private let engine: ScrubEngine?

    init() {
        do {
            engine = try ScrubEngine()
        } catch {
            engine = nil
            setupError = error.localizedDescription
        }
        #if DEBUG
        if DemoSupport.seedDemoResults {
            phase = .done(DemoSupport.demoSummary())
        }
        #endif
    }

    /// Clear the working cache and return to the picker.
    func reset() {
        engine?.clearWorkingFiles()
        phase = .idle
    }

    /// Scrub a batch, updating `phase` as each file completes. Runs off the main
    /// actor; the engine already processes sequentially. Options come from the
    /// shared `AppSettings` (the Settings tab owns them now).
    func scrub(_ inputs: [ScrubInput], options: ScrubOptions) {
        guard let engine, !inputs.isEmpty else { return }
        engine.clearWorkingFiles()
        phase = .processing(done: 0, total: inputs.count)

        Task.detached(priority: .userInitiated) { [weak self] in
            var results: [ScrubItemResult] = []
            let total = inputs.count
            for (index, input) in inputs.enumerated() {
                let result = engine.scrubOne(input, options: options)
                results.append(result)
                let done = index + 1
                await MainActor.run { self?.phase = .processing(done: done, total: total) }
            }
            let summary = BatchSummary(results: results)
            await MainActor.run { self?.phase = .done(summary) }
        }
    }
}

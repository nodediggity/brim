import FoundationModels
import SwiftUI

// Headless runs (for spikes and scripted captures):
//   xcrun simctl launch --console-pty booted <bundle-id> -runAllScenarios YES
//   xcrun simctl launch --console-pty booted <bundle-id> -scenario overflow
// Add -scenarioDelay <seconds> to wait before starting, e.g. so xctrace can attach first.
// Add -measureTranscript YES to log tokenCount(for:) of each session's transcript afterwards — the reference
// for Brim's probe measurements (iOS 26.4+).
// Results are printed to stdout with a "[BrimDemo]" prefix.

@main
struct BrimDemoApp: App {
    @State private var runner = ScenarioRunner()

    var body: some Scene {
        WindowGroup {
            ScenarioListView(runner: runner)
                .task { await runner.runFromLaunchArguments() }
        }
    }
}

@MainActor
@Observable
final class ScenarioRunner {
    enum Status: Equatable {
        case idle
        case running
        case finished(ScenarioResult.Outcome, Duration)
    }

    private(set) var status: [Scenario: Status] = [:]
    private(set) var output: [Scenario: [String]] = [:]
    private(set) var isRunning = false

    var availability: SystemLanguageModel.Availability { SystemLanguageModel.default.availability }

    func run(_ scenario: Scenario) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        await execute(scenario)
    }

    func runAll() async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        for scenario in Scenario.allCases {
            await execute(scenario)
        }
        log("all scenarios finished")
    }

    func runFromLaunchArguments() async {
        let defaults = UserDefaults.standard
        let delay = defaults.double(forKey: "scenarioDelay")
        if delay > 0, defaults.bool(forKey: "runAllScenarios") || defaults.string(forKey: "scenario") != nil {
            log("waiting \(delay)s before starting (pid \(ProcessInfo.processInfo.processIdentifier))")
            try? await Task.sleep(for: .seconds(delay))
        }
        if defaults.bool(forKey: "runAllScenarios") {
            await runAll()
        } else if let name = defaults.string(forKey: "scenario") {
            if let scenario = Scenario(rawValue: name) {
                await run(scenario)
            } else {
                log("unknown scenario '\(name)'; expected one of \(Scenario.allCases.map(\.rawValue).joined(separator: ", "))")
            }
        }
    }

    private func execute(_ scenario: Scenario) async {
        status[scenario] = .running
        output[scenario] = []
        log("\(scenario.rawValue): started")
        let result = await scenario.run(measureTranscripts: UserDefaults.standard.bool(forKey: "measureTranscript"))
        status[scenario] = .finished(result.outcome, result.duration)
        output[scenario] = result.turns
        let expected = scenario.expectsOverflow ? Self.isOverflow(result.outcome) : result.outcome == .completed
        log("\(scenario.rawValue): \(Self.describe(result.outcome)) in \(result.duration.formatted(.units(allowed: [.seconds, .milliseconds], width: .narrow)))\(expected ? "" : " (UNEXPECTED)")")
        for measurement in result.measurements { log("\(scenario.rawValue): \(measurement)") }
    }

    static func isOverflow(_ outcome: ScenarioResult.Outcome) -> Bool {
        if case .contextExceeded = outcome { true } else { false }
    }

    static func describe(_ outcome: ScenarioResult.Outcome) -> String {
        switch outcome {
        case .completed:
            "completed"
        case .contextExceeded(let tokens, let size):
            "context exceeded" + (tokens.map { " (\($0) tokens" + (size.map { " / \($0)" } ?? "") + ")" } ?? "")
        case .failed(let message):
            "failed: \(message)"
        }
    }

    private func log(_ message: String) {
        print("[BrimDemo] \(message)")
    }
}

struct ScenarioListView: View {
    let runner: ScenarioRunner

    var body: some View {
        NavigationStack {
            List {
                Section {
                    AvailabilityRow(availability: runner.availability)
                    Button("Run all scenarios") {
                        Task { await runner.runAll() }
                    }
                    .disabled(runner.isRunning)
                }
                Section("Scenarios") {
                    ForEach(Scenario.allCases) { scenario in
                        ScenarioRow(scenario: scenario, runner: runner)
                    }
                }
            }
            .navigationTitle("BrimDemo")
        }
    }
}

private struct AvailabilityRow: View {
    let availability: SystemLanguageModel.Availability

    var body: some View {
        switch availability {
        case .available:
            Label("On-device model available", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .unavailable(let reason):
            Label("Model unavailable: \(String(describing: reason))", systemImage: "xmark.octagon.fill")
                .foregroundStyle(.red)
        }
    }
}

private struct ScenarioRow: View {
    let scenario: Scenario
    let runner: ScenarioRunner

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(scenario.title).font(.headline)
                    Text(scenario.exercises).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Run") {
                    Task { await runner.run(scenario) }
                }
                .buttonStyle(.bordered)
                .disabled(runner.isRunning)
                .accessibilityIdentifier("run-\(scenario.rawValue)")
            }
            switch runner.status[scenario] ?? .idle {
            case .idle:
                EmptyView()
            case .running:
                ProgressView().controlSize(.small)
            case .finished(let outcome, let duration):
                Text("\(ScenarioRunner.describe(outcome)) · \(duration.formatted(.units(allowed: [.seconds, .milliseconds], width: .narrow)))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(color(for: outcome))
                ForEach(Array((runner.output[scenario] ?? []).enumerated()), id: \.offset) { _, turn in
                    Text(turn).font(.caption2).foregroundStyle(.secondary).lineLimit(3)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func color(for outcome: ScenarioResult.Outcome) -> Color {
        switch outcome {
        case .completed: scenario.expectsOverflow ? .orange : .green
        case .contextExceeded: scenario.expectsOverflow ? .green : .red
        case .failed: .red
        }
    }
}

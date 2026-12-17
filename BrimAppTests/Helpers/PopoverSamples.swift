import BrimCore
import Foundation

/// The sessions the popover's snapshots show, built from events at a fixed time, and their layouts.
enum PopoverSamples {
    static let now: Double = 1_800_000_000_000
    static let phone = device("iPhone 17 Pro")
    static let pad = device("iPad Pro 13-inch", runtime: "iOS-27-0")

    struct Sample {
        /// None on the Mac.
        let device: SimulatorDevice?
        let pid: Int
        let process: String
        let id: SessionID
        let startMinutesAgo: Double
        let usage: [(Int, Int, Int)]
        var setup: Event.SetupMeasured?
        var responding = false
        var overflow: Int?
        /// The request after `usage` ended with another error.
        var fails = false
        var endedMinutesAgo: Double?
        /// Each request's time to its first token, in order.
        var firstTokens: [Double] = []
    }

    static let overviewSamples: [Sample] = [.tripPlanner, .secondSession, .recipeRemix, .overflowed]

    static func focus(_ sample: Sample, name: String? = nil, renaming: Bool = false) -> FocusViewModel {
        let session = aggregator([sample]).sessionsByRecentActivity[0]
        return FocusPresenter.map(
            session: session,
            inputs: inputs(
                numbers: [session.key: 1], names: name.map { [session.key: $0] } ?? [:], renaming: renaming ? session.key : nil))
    }

    /// Every overview sample, the trip planner named.
    static func overview(filter: SessionFilter? = nil) -> OverviewViewModel {
        let aggregator = aggregator(overviewSamples)
        let sessions = aggregator.sessionsByRecentActivity
        let chat = sessions.first { $0.key.processID.pid == Sample.tripPlanner.pid && $0.key.session == Sample.tripPlanner.id }!
        return SessionListPresenter.overview(
            sessions: sessions, groups: aggregator.groupedBySimulator,
            inputs: inputs(numbers: aggregator.sessionNumbers, names: [chat.key: "Trip planner chat"], filter: filter))
    }

    /// The probe server on and the probe bundled.
    static let probeReady = AppRelaunches(probeServerIsOn: true, probeIsBundled: true)
    /// The phone's app relaunching.
    static let relaunchRunning = AppRelaunches(
        probeServerIsOn: true, probeIsBundled: true, states: [ProcessID(udid: phone.udid, pid: 4242): .running])
    /// The phone's app's relaunch failed.
    static let relaunchFailed = AppRelaunches(
        probeServerIsOn: true, probeIsBundled: true, states: [ProcessID(udid: phone.udid, pid: 4242): .failed(ProbeLauncher.Failure.probeMissing)])

    /// Today's ended sessions: one on the phone, shut down and on an older runtime unless booted, and one on the Mac.
    static func ended(relaunches: AppRelaunches = AppRelaunches()) -> [SimulatorGroupViewModel] {
        let aggregator = aggregator([
            Sample(
                device: phone, pid: 4242, process: "SignalSample", id: "s1", startMinutesAgo: 30, usage: [(900, 0, 120), (1700, 900, 150)],
                endedMinutesAgo: 3),
            Sample(device: nil, pid: 7070, process: "Notes", id: "s1", startMinutesAgo: 50, usage: [(400, 0, 80)], endedMinutesAgo: 20),
        ])
        let inputs = inputs(
            numbers: aggregator.sessionNumbers, simulators: [device("iPhone 17 Pro", runtime: "iOS-26-2", booted: relaunches.probeServerIsOn)],
            relaunches: relaunches)
        return SessionListPresenter.ended(sessions: aggregator.sessionsByRecentActivity, groups: aggregator.groupedBySimulator, inputs: inputs)
    }

    /// `count` sessions of as many apps on the phone, each with one request.
    static func overview(sessions count: Int) -> OverviewViewModel {
        let aggregator = aggregator(
            (0..<count).map {
                Sample(device: phone, pid: 100 + $0, process: "App\($0)", id: "s1", startMinutesAgo: 1, usage: [(300, 0, 69)])
            })
        return SessionListPresenter.overview(
            sessions: aggregator.sessionsByRecentActivity, groups: aggregator.groupedBySimulator, inputs: inputs(numbers: aggregator.sessionNumbers))
    }

    static func inputs(
        numbers: [Session.Key: Int], names: [Session.Key: String] = [:], renaming: Session.Key? = nil, filter: SessionFilter? = nil,
        simulators: [SimulatorDevice] = [phone, pad], relaunches: AppRelaunches = AppRelaunches()
    ) -> PopoverInputs {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return PopoverInputs(
            numbers: numbers, names: names, simulators: simulators, host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available),
            budget: .default, now: now, locale: Locale(identifier: "en_US"), calendar: calendar, renaming: renaming, filter: filter,
            relaunches: relaunches)
    }

    /// Compare between the trip planner and the same chat sending its output format once, named as the design names them.
    static func compareContent(locale: Locale = Locale(identifier: "en_US")) -> CompareContentViewModel {
        let runs = aggregator([.compareA, .compareB]).sessionsByRecentActivity
        let (a, b) = (runs[1], runs[0])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return CompareContentPresenter.map(
            ComparedRuns(runs: runs, a: a, b: b, names: [a.key: "Trip planner chat", b.key: "Trip planner chat (format once)"]),
            numbers: [:], simulators: [phone], budget: .default, locale: locale, calendar: calendar)
    }

    static func aggregator(_ samples: [Sample]) -> SessionAggregator {
        var aggregator = SessionAggregator()
        for sample in samples { send(sample, to: &aggregator) }
        return aggregator
    }

    private static func send(_ sample: Sample, to aggregator: inout SessionAggregator) {
        let origin = Event.Origin(udid: sample.device?.udid, pid: sample.pid, bundleID: "com.example.\(sample.process)", process: sample.process)
        let id = sample.id
        var time = now - sample.startMinutesAgo * 60_000
        func send(_ payload: Event.Payload) {
            _ = aggregator.apply(Event(timestamp: time, source: .probe, origin: origin, payload: payload))
            time += 4000
        }
        send(.sessionStarted(.init(session: id, model: "system", contextSize: 4096)))
        if let setup = sample.setup { send(.setupMeasured(setup)) }
        for (index, (input, cached, output)) in sample.usage.enumerated() {
            let request = RequestID(rawValue: "\(id)-r\(index + 1)")
            send(.requestStarted(.init(session: id, request: request)))
            send(
                .requestCompleted(
                    .init(
                        session: id, request: request,
                        usage: .init(input: input, cached: cached, output: output, total: input + output, exactness: .exact),
                        timing: .init(
                            durationMs: Double(1400 + 300 * index),
                            ttftMs: sample.firstTokens.indices.contains(index) ? sample.firstTokens[index] : nil))))
        }
        let next = RequestID(rawValue: "\(id)-r\(sample.usage.count + 1)")
        if let overflow = sample.overflow {
            send(.requestStarted(.init(session: id, request: next)))
            send(.contextExceeded(.init(session: id, tokenCount: overflow, contextSize: 4096)))
            send(.requestCompleted(.init(session: id, request: next)))
        }
        if sample.fails {
            send(.requestStarted(.init(session: id, request: next)))
            send(.requestCompleted(.init(session: id, request: next, timing: .init(durationMs: 900), failed: true)))
        }
        if sample.responding { send(.requestStarted(.init(session: id, request: next))) }
        if let ended = sample.endedMinutesAgo {
            time = now - ended * 60_000
            send(.sessionEnded(.init(session: id)))
        }
    }
}

extension PopoverSamples.Sample {
    /// A chat on the phone with its setup counted, answering its sixth request.
    static let tripPlanner = Self(
        device: PopoverSamples.phone, pid: 4242, process: "SignalSample", id: "s1", startMinutesAgo: 1,
        usage: [(1121, 0, 156), (1355, 1277, 171), (1610, 1526, 188), (1872, 1798, 214), (2476, 2086, 142)],
        setup: .init(session: "s1", instructions: 412, toolDefinitions: 286, toolCount: 1, outputFormat: 341, exactness: .counted),
        responding: true)
    /// The same app's earlier, quieter session.
    static let secondSession = Self(
        device: PopoverSamples.phone, pid: 4242, process: "SignalSample", id: "s2", startMinutesAgo: 4, usage: [(300, 0, 69)])
    /// A critical session of another app on the phone.
    static let recipeRemix = Self(
        device: PopoverSamples.phone, pid: 5151, process: "RecipeRemix", id: "s1", startMinutesAgo: 1.5,
        usage: [(900, 0, 120), (1700, 900, 150), (2600, 1700, 160), (3600, 2600, 209)])
    /// A session on the iPad whose fourth request needed more than its window.
    static let overflowed = Self(
        device: PopoverSamples.pad, pid: 6161, process: "SignalSample", id: "s1", startMinutesAgo: 1,
        usage: [(738, 0, 400), (1817, 1138, 400), (2896, 2217, 400)], overflow: 4308)
    /// A chat on the phone whose third request failed.
    static let failed = Self(
        device: PopoverSamples.phone, pid: 8181, process: "SignalSample", id: "s1", startMinutesAgo: 1,
        usage: [(600, 0, 90), (850, 600, 110)], fails: true)
    /// Compare's baseline: the trip planner, its output format sent with every request.
    static let compareA = Self(
        device: PopoverSamples.phone, pid: 4242, process: "SignalSample", id: "4242-1", startMinutesAgo: 30,
        usage: [(1121, 0, 156), (1355, 1277, 171), (1610, 1526, 188), (1872, 1798, 214), (2476, 2086, 142)],
        setup: .init(session: "4242-1", instructions: 412, toolDefinitions: 286, toolCount: 1, outputFormat: 341, exactness: .counted))
    /// Compare's change: the same chat sending its output format once.
    static let compareB = Self(
        device: PopoverSamples.phone, pid: 4343, process: "SignalSample", id: "4343-1", startMinutesAgo: 2,
        usage: [(1121, 0, 156), (1014, 936, 171), (1269, 1185, 188), (1531, 1457, 214), (2135, 1745, 142)],
        setup: .init(session: "4343-1", instructions: 412, toolDefinitions: 286, toolCount: 1, exactness: .counted))
    /// A session on the Mac whose requests' first tokens were measured.
    static let firstTokens = Self(
        device: nil, pid: 7171, process: "SignalSample", id: "s1", startMinutesAgo: 1,
        usage: [(600, 0, 90), (850, 600, 110), (1100, 850, 120)], firstTokens: [420, 610, 380])
}

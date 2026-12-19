import BrimCore
import Foundation

/// The sessions the doc images show: apps a reader would recognise, built from events as the snapshots' are.
enum DocSamples {
    typealias Sample = PopoverSamples.Sample

    static let host = HostModel(majorVersion: 27, minorVersion: 1, availability: .available)
    static let overviewSamples: [Sample] = [.chat, .earlierChat, .recipes, .stories]

    static func overview() -> OverviewViewModel {
        let aggregator = PopoverSamples.aggregator(overviewSamples)
        return SessionListPresenter.overview(
            sessions: aggregator.sessionsByRecentActivity, groups: aggregator.groupedBySimulator,
            inputs: PopoverSamples.inputs(numbers: aggregator.sessionNumbers, names: names(in: aggregator)))
    }

    static func focus(_ sample: Sample, name: String) -> FocusViewModel {
        let session = PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
        return FocusPresenter.map(session: session, inputs: PopoverSamples.inputs(numbers: [session.key: 1], names: [session.key: name]))
    }

    static func glyph() -> MenuBarGlyph {
        MenuBarPresenter.map(
            sessions: PopoverSamples.aggregator(overviewSamples).sessionsByRecentActivity, budget: .default, isPaused: false, sourceProblem: false,
            locale: Locale(identifier: "en_US"))
    }

    /// Compare between the trip planner and the same chat sending its output format once.
    static func compareContent(locale: Locale) -> CompareContentViewModel {
        let runs = PopoverSamples.aggregator([.formatEachTime, .formatOnce]).sessionsByRecentActivity
        let (a, b) = (runs[1], runs[0])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return CompareContentPresenter.map(
            ComparedRuns(runs: runs, a: a, b: b, names: [a.key: "Trip planner chat", b.key: "Trip planner chat, format once"]),
            numbers: [:], simulators: [PopoverSamples.phone], budget: .default, locale: locale, calendar: calendar)
    }

    /// The glyph for sessions filled to each of `tokens`, the latest last, or over the window where it's nil.
    static func glyph(_ tokens: [Int?], isPaused: Bool = false, sourceProblem: Bool = false) -> MenuBarGlyph {
        let samples = tokens.enumerated().map { index, filled in
            Sample(
                device: PopoverSamples.phone, pid: 9000 + index, process: "Trailhead", id: "s1", startMinutesAgo: Double(tokens.count - index),
                usage: [(filled.map { $0 - 150 } ?? 3500, 0, 150)], overflow: filled == nil ? 4308 : nil)
        }
        return MenuBarPresenter.map(
            sessions: PopoverSamples.aggregator(samples).sessionsByRecentActivity, budget: .default, isPaused: isPaused, sourceProblem: sourceProblem,
            locale: Locale(identifier: "en_US"))
    }

    private static func names(in aggregator: SessionAggregator) -> [Session.Key: String] {
        let named: [(Sample, String)] = [
            (.chat, "Trip planner chat"), (.earlierChat, "Packing list"), (.recipes, "Weeknight dinners"), (.stories, "The lighthouse keeper"),
        ]
        var names: [Session.Key: String] = [:]
        for session in aggregator.sessionsByRecentActivity {
            if let name = named.first(where: { $0.0.pid == session.key.processID.pid && $0.0.id == session.key.session })?.1 {
                names[session.key] = name
            }
        }
        return names
    }
}

extension PopoverSamples.Sample {
    /// A trip planner chat with its setup counted, answering its sixth request.
    static let chat = Self(
        device: PopoverSamples.phone, pid: 4242, process: "Trailhead", id: "s1", startMinutesAgo: 1,
        usage: [(1121, 0, 156), (1355, 1277, 171), (1610, 1526, 188), (1872, 1798, 214), (2476, 2086, 142)],
        setup: .init(session: "s1", instructions: 412, toolDefinitions: 286, toolCount: 1, outputFormat: 341, exactness: .counted),
        responding: true)
    /// The same app's earlier, shorter chat.
    static let earlierChat = Self(
        device: PopoverSamples.phone, pid: 4242, process: "Trailhead", id: "s2", startMinutesAgo: 6, usage: [(512, 0, 96), (748, 590, 131)])
    /// A recipe assistant past the critical level.
    static let recipes = Self(
        device: PopoverSamples.phone, pid: 5151, process: "Pantry", id: "s1", startMinutesAgo: 2.5,
        usage: [(900, 0, 120), (1700, 900, 150), (2600, 1700, 160), (3600, 2600, 209)])
    /// A story writer on the iPad whose third request needed more than its window.
    static let stories = Self(
        device: PopoverSamples.pad, pid: 6161, process: "Bedtime Stories", id: "s1", startMinutesAgo: 1.5,
        usage: [(1338, 0, 900), (3138, 2238, 860)], overflow: 4512)
    /// Compare's baseline: the trip planner sending its output format with every request.
    static let formatEachTime = Self(
        device: PopoverSamples.phone, pid: 4242, process: "Trailhead", id: "4242-1", startMinutesAgo: 30,
        usage: [(1121, 0, 156), (1355, 1277, 171), (1610, 1526, 188), (1872, 1798, 214), (2476, 2086, 142)],
        setup: .init(session: "4242-1", instructions: 412, toolDefinitions: 286, toolCount: 1, outputFormat: 341, exactness: .counted))
    /// Compare's change: the same chat sending its output format once.
    static let formatOnce = Self(
        device: PopoverSamples.phone, pid: 4343, process: "Trailhead", id: "4343-1", startMinutesAgo: 2,
        usage: [(1121, 0, 156), (1014, 936, 171), (1269, 1185, 188), (1531, 1457, 214), (2135, 1745, 142)],
        setup: .init(session: "4343-1", instructions: 412, toolDefinitions: 286, toolCount: 1, exactness: .counted))
}

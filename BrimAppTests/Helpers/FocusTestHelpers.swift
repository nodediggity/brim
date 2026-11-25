import BrimCore
import Foundation

/// The sessions the POC renders its focus layout with, built from events at a fixed time, and their focus layouts.
enum FocusSamples {
    static let now: Double = 1_800_000_000_000
    static let phone = device("iPhone 17 Pro")
    static let pad = device("iPad Pro 13-inch", runtime: "iOS-27-0")

    /// A named chat on the phone with its setup counted, answering its sixth request.
    static var tripPlanner: Session {
        session(
            on: phone, pid: 4242, startMinutesAgo: 1,
            usage: [(1121, 0, 156), (1355, 1277, 171), (1610, 1526, 188), (1872, 1798, 214), (2476, 2086, 142)],
            setup: .init(session: "s", instructions: 412, toolDefinitions: 286, toolCount: 1, outputFormat: 341, exactness: .counted),
            responding: true)
    }

    /// A session on the iPad whose fourth request needed more than its window.
    static var overflowed: Session {
        session(on: pad, pid: 6161, startMinutesAgo: 1, usage: [(738, 0, 400), (1817, 1138, 400), (2896, 2217, 400)], overflow: 4308)
    }

    static func focus(_ session: Session, name: String? = nil, locale: Locale = Locale(identifier: "en_US")) -> FocusViewModel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return FocusPresenter.map(session: session, context: PopoverContext(
            numbers: [session.key: 1], names: name.map { [session.key: $0] } ?? [:], simulators: [phone, pad],
            host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available), budget: .default, now: now, locale: locale,
            calendar: calendar))
    }

    private static func session(
        on device: SimulatorDevice, pid: Int, startMinutesAgo: Double, usage: [(Int, Int, Int)], setup: Event.SetupMeasured? = nil,
        responding: Bool = false, overflow: Int? = nil
    ) -> Session {
        let origin = Event.Origin(udid: device.udid, pid: pid, bundleID: "com.example.SignalSample", process: "SignalSample")
        let id: SessionID = "s"
        var time = now - startMinutesAgo * 60_000
        var aggregator = SessionAggregator()
        func send(_ payload: Event.Payload) {
            _ = aggregator.apply(Event(timestamp: time, source: .probe, origin: origin, payload: payload))
            time += 4000
        }
        send(.sessionStarted(.init(session: id, model: "system", contextSize: 4096)))
        if let setup { send(.setupMeasured(setup)) }
        for (index, (input, cached, output)) in usage.enumerated() {
            let request = RequestID(rawValue: "r\(index + 1)")
            send(.requestStarted(.init(session: id, request: request)))
            send(.requestCompleted(.init(
                session: id, request: request,
                usage: .init(input: input, cached: cached, output: output, total: input + output, exactness: .exact),
                timing: .init(durationMs: Double(1400 + 300 * index)))))
        }
        let next = RequestID(rawValue: "r\(usage.count + 1)")
        if let overflow {
            send(.requestStarted(.init(session: id, request: next)))
            send(.contextExceeded(.init(session: id, tokenCount: overflow, contextSize: 4096)))
            send(.requestCompleted(.init(session: id, request: next)))
        }
        if responding { send(.requestStarted(.init(session: id, request: next))) }
        return aggregator.sessionsByRecentActivity[0]
    }
}

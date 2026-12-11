import BrimProbeCore
import Foundation

/// The `n`th session's start, from Notes.
func makeEvent(_ n: Int) -> ProbeEvent {
    ProbeEvent(
        time: Date(timeIntervalSince1970: 1_760_178_000 + Double(n)),
        origin: ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "com.example.notes", process: "Notes"),
        payload: .sessionStarted(session: "4242-\(n)", model: "system", contextSize: nil))
}

func line(of event: ProbeEvent) -> Data {
    try! ProbeEventEncoder.encode(event)
}

/// The probe's report of `dropped` events.
func makeReport(dropped: Int) -> ProbeEvent {
    ProbeEvent(
        time: Date(timeIntervalSince1970: 1_760_178_000),
        origin: ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "com.example.notes", process: "Notes"),
        payload: .status(.init(state: .hooked, detail: "symbols found", runtime: "iOS 27.1", dropped: dropped)))
}

/// The `n`th session's start, about 2 KB long, so a few hundred fill a socket.
func makeLargeEvent(_ n: Int) -> ProbeEvent {
    var event = makeEvent(n)
    event.payload = .sessionStarted(session: "4242-\(n)", model: String(repeating: "m", count: 2_000), contextSize: nil)
    return event
}

/// A report of `dropped` events too long to be written at once.
func makeLargeReport(dropped: Int) -> ProbeEvent {
    var report = makeReport(dropped: dropped)
    report.payload = .status(.init(state: .hooked, detail: String(repeating: "d", count: 500_000), runtime: "iOS 27.1", dropped: dropped))
    return report
}

/// The `n`th session's start, its line `lineLength` bytes long without the newline.
func makeEvent(_ n: Int, lineLength: Int) -> ProbeEvent {
    var event = makeEvent(n)
    event.payload = .sessionStarted(session: "4242-\(n)", model: "", contextSize: nil)
    let padding = lineLength - (line(of: event).count - 1)
    event.payload = .sessionStarted(session: "4242-\(n)", model: String(repeating: "m", count: padding), contextSize: nil)
    return event
}

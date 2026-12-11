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

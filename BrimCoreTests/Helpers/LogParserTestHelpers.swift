import Foundation
import BrimCore

let anyUDID = "SIM-UDID"
let anyAppPath = "/Users/dev/Library/Developer/CoreSimulator/Devices/SIM-UDID/data/Containers/Bundle/Application/APP/Sample.app/Sample"

/// One `log stream --style ndjson` line: the fields the parser reads, and one it ignores.
func logLine(
    subsystem: String? = "com.apple.FoundationModels",
    category: String? = "Instrument",
    message: String? = instrumentMessage(event: "request_start"),
    pid: Int? = 100,
    timestamp: String? = "2026-10-11 17:44:44.000000+0000",
    processImagePath: String? = anyAppPath,
    signpostName: String? = nil,
    signpostType: String? = nil
) -> String {
    let fields: [String: Any?] = [
        "subsystem": subsystem, "category": category, "eventMessage": message, "processID": pid, "timestamp": timestamp,
        "processImagePath": processImagePath, "signpostName": signpostName, "signpostType": signpostType,
        "messageType": "Info",
    ]
    let data = try! JSONSerialization.data(withJSONObject: fields.compactMapValues { $0 }, options: [.sortedKeys, .withoutEscapingSlashes])
    return String(decoding: data, as: UTF8.self)
}

/// An iOS 27 `Instrument` message: `REQ|RSP,<event id>,<request id>,<turn id>,<session id>::<body>`.
func instrumentMessage(
    prefix: String = "REQ", session: String = "SESSION-1", request: String = "TURN-1", event: String,
    data: [String: Any]? = nil
) -> String {
    var body: [String: Any] = ["event": event]
    body["data"] = data
    let json = try! JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    return "\(prefix),EVENT-ID,REQUEST-ID,\(request),\(session)::\(String(decoding: json, as: UTF8.self))"
}

func makeLogParser(
    udid: String = anyUDID, bundleIdentifier: @escaping @Sendable (String) -> String? = { _ in nil }
) -> FoundationModelsLogParser {
    FoundationModelsLogParser(udid: udid, bundleIdentifier: bundleIdentifier)
}

/// The time `logTime(0)` stands for, in event milliseconds.
let logBaseTime = 1_791_737_084_000.0

/// A log timestamp `milliseconds` after `logBaseTime`, in UTC.
func logTime(_ milliseconds: Int) -> String {
    logTimeFormatter.string(from: Date(timeIntervalSince1970: (logBaseTime + Double(milliseconds)) / 1000))
}

private let logTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSZ"
    return formatter
}()

/// An `Instrument` line for one request event, `milliseconds` after `logBaseTime`.
func instrumentLine(
    _ event: String, data: [String: Any]? = nil, session: String = "SESSION-1", request: String = "TURN-1",
    pid: Int = 100, at milliseconds: Int = 0
) -> String {
    logLine(
        message: instrumentMessage(prefix: event == "request_start" ? "REQ" : "RSP", session: session, request: request, event: event, data: data),
        pid: pid, timestamp: logTime(milliseconds))
}

/// The line `com.apple.tokengenerationcore` logs with the context size it fetched.
func contextSizeLine(_ message: String, pid: Int = 100, category: String = "TokenGenerator") -> String {
    logLine(subsystem: "com.apple.tokengenerationcore", category: category, message: message, pid: pid)
}

/// An iOS 26 `PromptCompletion` signpost, `milliseconds` after `logBaseTime`.
func signpostLine(
    _ type: String?, message: String = "SessionID=SESSION-1 RequestID=REQUEST-1", pid: Int = 100, at milliseconds: Int = 0
) -> String {
    logLine(
        category: "session", message: message, pid: pid, timestamp: logTime(milliseconds),
        signpostName: "PromptCompletion", signpostType: type)
}

/// The completed requests among `events`, in order.
func completedRequests(_ events: [Event]) -> [Event.RequestCompleted] {
    events.compactMap { if case let .requestCompleted(completed) = $0.payload { completed } else { nil } }
}

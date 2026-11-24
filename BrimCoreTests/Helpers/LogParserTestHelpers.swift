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

//
//  EventTestHelpers.swift
//  BrimCoreTests
//

import BrimCore

/// The event most tests build: from the probe, at a fixed time, about pid 4242, unless told otherwise.
func makeEvent(_ payload: Event.Payload, origin: Event.Origin = Event.Origin(pid: 4242), source: Event.SourceKind = .probe, timestamp: Double = 1_760_178_000_123) -> Event {
    Event(timestamp: timestamp, source: source, origin: origin, payload: payload)
}

/// `makeEvent`'s envelope as a producer writes it, with the given type and `data` JSON.
/// A `nil` data leaves the key out.
func makeLine(type: String, data: String?) -> String {
    let data = data.map { #","data":\#($0)"# } ?? ""
    return #"{"v":1,"ts":1760178000123,"source":"probe","origin":{"pid":4242},"type":"\#(type)"\#(data)}"#
}

/// A `session.started` payload.
func makeSessionStarted(_ session: SessionID) -> Event.Payload {
    .sessionStarted(.init(session: session))
}

/// A `request.started` payload.
func makeRequestStarted(_ session: SessionID, _ request: RequestID) -> Event.Payload {
    .requestStarted(.init(session: session, request: request))
}

/// A `request.completed` payload.
func makeRequestCompleted(_ session: SessionID, _ request: RequestID, usage: Event.TokenUsage? = nil, timing: Event.RequestTiming? = nil, contextSize: Int? = nil, text: Event.RequestText? = nil) -> Event.Payload {
    .requestCompleted(.init(session: session, request: request, usage: usage, timing: timing, contextSize: contextSize, text: text))
}

/// A `transcript.measured` payload.
func makeTranscriptMeasured(_ session: SessionID, tokens: Int = 100, exactness: Event.Exactness = .counted) -> Event.Payload {
    .transcriptMeasured(.init(session: session, tokens: tokens, exactness: exactness))
}

/// Exact usage with an input, an output and their total.
func exact(_ input: Int, _ output: Int) -> Event.TokenUsage {
    Event.TokenUsage(input: input, output: output, total: input + output, exactness: .exact)
}

/// Exact usage with only a total.
func total(_ total: Int) -> Event.TokenUsage {
    Event.TokenUsage(total: total, exactness: .exact)
}

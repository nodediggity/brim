import XCTest

/// The stream's first `count` elements, or what arrived before it finished. Fails when they haven't arrived within
/// five seconds, and then cancels the iteration, which ends the stream.
func collect<Element: Sendable>(
    _ count: Int, from stream: AsyncStream<Element>, file: StaticString = #filePath, line: UInt = #line
) async -> [Element] {
    await consume(stream, "\(count) elements", file: file, line: line) { elements in elements.count == count }
}

/// Every element until the stream finishes. Fails when it hasn't finished within five seconds, and then cancels the
/// iteration, which ends the stream.
func allElements<Element: Sendable>(
    of stream: AsyncStream<Element>, file: StaticString = #filePath, line: UInt = #line
) async -> [Element] {
    await consume(stream, "the stream to finish", file: file, line: line) { _ in false }
}

/// Reads the stream up to the first element meeting `condition`, and gives it. Fails when none has arrived within
/// five seconds, and then cancels the iteration, which ends the stream.
func first<Element: Sendable>(
    in stream: AsyncStream<Element>, file: StaticString = #filePath, line: UInt = #line, where condition: @escaping @Sendable (Element) -> Bool
) async -> Element? {
    let read = await consume(stream, "an element that matches", file: file, line: line) { elements in
        elements.last.map(condition) ?? false
    }
    return read.last.flatMap { condition($0) ? $0 : nil }
}

private func consume<Element: Sendable>(
    _ stream: AsyncStream<Element>, _ description: String, file: StaticString, line: UInt,
    until done: @escaping @Sendable ([Element]) -> Bool
) async -> [Element] {
    let finished = XCTestExpectation(description: description)
    let consumer = Task {
        var elements: [Element] = []
        for await element in stream {
            elements.append(element)
            if done(elements) { break }
        }
        finished.fulfill()
        return elements
    }
    if await XCTWaiter().fulfillment(of: [finished], timeout: 5) != .completed {
        XCTFail("Timed out waiting for \(description)", file: file, line: line)
        consumer.cancel()
    }
    return await consumer.value
}

// TEMPORARY: the old timed collect, until its last callers are converted.
func collect<Element: Sendable>(_ count: Int, from stream: AsyncStream<Element>, timeout: Duration) async -> [Element] {
    await withTaskGroup(of: [Element]?.self) { group in
        group.addTask {
            var elements: [Element] = []
            for await element in stream {
                elements.append(element)
                if elements.count == count { break }
            }
            return elements
        }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        if let first { return first }
        let partial = await group.next() ?? nil
        return partial ?? []
    }
}

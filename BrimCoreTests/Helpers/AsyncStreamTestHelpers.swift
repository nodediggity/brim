import Foundation

/// The stream's first `count` elements, or what arrived within `timeout` when fewer came.
/// Timing out cancels the iteration, which ends the stream: later reads of it get nothing.
func collect<Element: Sendable>(_ count: Int, from stream: AsyncStream<Element>, timeout: Duration = .seconds(1)) async -> [Element] {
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
        // Timed out: the cancelled consumer returns what it has.
        let partial = await group.next() ?? nil
        return partial ?? []
    }
}

/// Whether the stream finishes within `timeout`, ignoring any elements before it does.
func finishes<Element: Sendable>(_ stream: AsyncStream<Element>, timeout: Duration = .seconds(1)) async -> Bool {
    await withTaskGroup(of: Bool.self) { group in
        group.addTask {
            for await _ in stream {}
            return !Task.isCancelled
        }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return false
        }
        let first = await group.next() ?? false
        group.cancelAll()
        return first
    }
}

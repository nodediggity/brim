import Foundation

/// The stream's first `count` elements, or what arrived within `timeout` when fewer came.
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
        return first ?? []
    }
}

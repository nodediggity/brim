/// A first-in, first-out queue of fixed capacity that drops its oldest element when full, and counts the drops.
public struct DropOldestBuffer<Element> {
    public let capacity: Int
    /// Elements dropped since the last acknowledged report.
    public private(set) var dropped = 0
    public private(set) var count = 0

    private var storage: [Element?]
    private var head = 0

    /// A capacity below 1 is taken as 1.
    public init(capacity: Int) {
        self.capacity = max(1, capacity)
        storage = Array(repeating: nil, count: self.capacity)
    }

    public var isEmpty: Bool { count == 0 }
    public var first: Element? { isEmpty ? nil : storage[head] }

    public mutating func append(_ element: Element) {
        if count == capacity {
            removeFirst()
            dropped += 1
        }
        storage[(head + count) % capacity] = element
        count += 1
    }

    @discardableResult
    public mutating func removeFirst() -> Element? {
        guard !isEmpty else { return nil }
        let element = storage[head]
        storage[head] = nil
        head = (head + 1) % capacity
        count -= 1
        return element
    }

    /// Counts an element dropped before it was appended.
    public mutating func recordDrop() {
        dropped += 1
    }

    /// Takes off drops already reported; those since stay counted.
    public mutating func acknowledgeDropped(_ reported: Int) {
        dropped = max(0, dropped - reported)
    }
}

extension DropOldestBuffer: Sendable where Element: Sendable {}

import Foundation

/// Reads the context size of the host's system language model, which reads 0 until the model's metadata is loaded.
public struct HostContextSizeReader: Sendable {
    private let isAvailable: @Sendable () async -> Bool
    private let size: @Sendable () async -> Int
    private let wait: @Sendable () async -> Void

    /// - Parameters:
    ///   - isAvailable: Whether the model can be used.
    ///   - size: The model's context size; 0 while it isn't known yet.
    ///   - wait: Waits before the size is read again.
    public init(isAvailable: @escaping @Sendable () async -> Bool, size: @escaping @Sendable () async -> Int, wait: @escaping @Sendable () async -> Void) {
        self.isAvailable = isAvailable
        self.size = size
        self.wait = wait
    }

    /// The size, read up to 20 times while it reads 0; `nil` when the model is unavailable or the size stays 0.
    public func read() async -> Int? {
        guard await isAvailable() else { return nil }
        for attempt in 1...20 {
            let size = await size()
            if size > 0 { return size }
            if attempt < 20 { await wait() }
        }
        return nil
    }
}

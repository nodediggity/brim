/// A source that uses the host model's context size for events whose own size isn't logged.
public protocol HostContextSizeReceiving: EventSource {
    /// Applies from the next event on; `nil` stops using one.
    func setHostContextSize(_ size: Int?) async
}

extension LogStreamSource: HostContextSizeReceiving {}

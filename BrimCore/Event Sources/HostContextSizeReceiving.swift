/// A source that uses the host model's context size for requests that don't give their own.
public protocol HostContextSizeReceiving: EventSource {
    /// Applies from the next event on; `nil` stops using one.
    func setHostContextSize(_ size: Int?) async
}

extension LogStreamSource: HostContextSizeReceiving {}

extension ProbeServer: HostContextSizeReceiving {}

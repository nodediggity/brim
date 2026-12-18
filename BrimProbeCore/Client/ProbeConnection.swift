import Darwin

/// The client's end of one connection to Brim, used only on the client's queue.
public protocol ProbeConnection: AnyObject {
    /// Writes what it can of `bytes` without waiting: the count written, or the failure, with `EAGAIN` when it's full.
    func write(_ bytes: UnsafeRawBufferPointer) -> Result<Int, ProbeConnectionFailure>
    /// Calls `handler` once, on the client's queue, when the connection may take more; Brim closing it counts.
    func whenWritable(_ handler: @escaping () -> Void)
    /// Closes it, calling no handler after.
    func close()
}

/// A failed system call and its `errno`.
public struct ProbeConnectionFailure: Error, Hashable, CustomStringConvertible {
    public let call: String
    public let code: Int32

    public init(_ call: String, code: Int32 = errno) {
        self.call = call
        self.code = code
    }

    public var description: String { "\(call): \(String(cString: strerror(code))) (errno \(code))" }
}

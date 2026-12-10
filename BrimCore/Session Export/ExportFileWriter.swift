import Foundation

/// Where an export's files are written.
public protocol ExportFileWriter: Sendable {
    func write(_ data: Data, to url: URL) throws
}

/// Writes each file whole or not at all, replacing one already there.
public struct AtomicFileWriter: ExportFileWriter {
    public init() {}

    public func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }
}

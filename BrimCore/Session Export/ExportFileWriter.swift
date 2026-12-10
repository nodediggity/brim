import Foundation

/// Where an export's folder and files are written.
public protocol ExportFileWriter: Sendable {
    func createFolder(at url: URL) throws
    func write(_ data: Data, to url: URL) throws
}

/// Writes each file whole or not at all, replacing one already there.
public struct AtomicFileWriter: ExportFileWriter {
    public init() {}

    /// Keeps a folder already there, with what it holds.
    public func createFolder(at url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    public func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }
}

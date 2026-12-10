import Foundation

/// A session's two files, ready to be written.
public struct SessionExport: Sendable, Hashable {
    public var events: Data
    public var summary: Data

    public init(events: Data, summary: Data) {
        self.events = events
        self.summary = summary
    }
}

public enum SessionExportError: Error, Equatable {
    /// Retention or Delete all data removed the session's events.
    case nothingStored
}

/// Exports a session from its stored events: read before asking where to save, then written.
public struct SessionExporter: Sendable {
    private let history: any EventArchive
    private let writer: any ExportFileWriter

    public init(history: any EventArchive, writer: any ExportFileWriter) {
        self.history = history
        self.writer = writer
    }

    public func prepare(
        _ session: Session, foldedKeys: [Session.Key], title: String, device: SimulatorDevice?, budget: ContextBudget, exportedAt: Date
    ) async throws -> SessionExport {
        let stored = try await history.stored(since: ExportedEvents.readFrom(for: session))
        let events = ExportedEvents.chosen(for: session, foldedKeys: foldedKeys, from: stored)
        guard !events.isEmpty else { throw SessionExportError.nothingStored }
        return SessionExport(
            events: try EventEncoder.encode(events),
            summary: try SessionSummary.encoded(session, foldedKeys: foldedKeys, title: title, device: device, budget: budget, exportedAt: exportedAt))
    }

    /// The events go to `url` and the summary beside them; a failure stops the export, leaving what was written.
    /// Returns the URLs written.
    public func write(_ export: SessionExport, to url: URL) throws -> [URL] {
        let summaryURL = ExportFileNames.summaryURL(besides: url)
        try writer.write(export.events, to: url)
        try writer.write(export.summary, to: summaryURL)
        return [url, summaryURL]
    }
}

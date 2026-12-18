import Foundation

/// A session's two files, ready to be written.
public struct SessionExport: Sendable, Hashable {
    public let events: Data
    public let summary: Data

    public init(events: Data, summary: Data) {
        self.events = events
        self.summary = summary
    }
}

/// Why a session couldn't be exported.
public enum SessionExportError: Error, Equatable {
    /// Retention or Delete all data removed the session's events.
    case nothingStored
}

/// Where an export reads the stored events.
public protocol StoredEventReader: Sendable {
    func stored(since timestamp: Double) async throws -> [Event]
}

/// Exports a session from its stored events.
public struct SessionExporter: Sendable {
    private let reader: any StoredEventReader
    private let writer: any ExportFileWriter

    public init(reader: any StoredEventReader, writer: any ExportFileWriter) {
        self.reader = reader
        self.writer = writer
    }

    /// The stored events the session's export has; without any, it fails as nothing stored.
    public func events(of session: Session, foldedKeys: [Session.Key]) async throws -> [Event] {
        let stored = try await reader.stored(since: ExportedEvents.readingStart(for: session))
        let events = ExportedEvents.chosen(for: session, foldedKeys: foldedKeys, from: stored)
        guard !events.isEmpty else { throw SessionExportError.nothingStored }
        return events
    }

    /// Without `includeText`, neither file has any captured text.
    public func export(
        _ session: Session, events: [Event], foldedKeys: [Session.Key], title: String, device: SimulatorDevice?, budget: ContextBudget,
        exportedAt: Date, includeText: Bool
    ) throws -> SessionExport {
        var session = session
        if !includeText { session.removeCapturedText() }
        return SessionExport(
            events: try EventEncoder.encode(events.compactMap(StoragePolicy(captureText: includeText).storable)),
            summary: try SessionSummary.encoded(session, foldedKeys: foldedKeys, title: title, device: device, budget: budget, exportedAt: exportedAt)
        )
    }

    /// Makes the folder, then writes the events and the summary in it; a failure stops the export, leaving what was written.
    /// Returns the files written.
    public func write(_ export: SessionExport, to folder: URL) throws -> [URL] {
        let eventsURL = ExportFileNames.eventsURL(in: folder)
        let summaryURL = ExportFileNames.summaryURL(in: folder)
        try writer.createFolder(at: folder)
        try writer.write(export.events, to: eventsURL)
        try writer.write(export.summary, to: summaryURL)
        return [eventsURL, summaryURL]
    }
}

import CoreData

/// Keeps events in a Core Data SQLite store at `storeURL`; `/dev/null` keeps them in memory.
public final class CoreDataEventStore: EventStore, @unchecked Sendable {
    // Safe to share: both are set once, and every use of the context runs on its queue.
    private let container: NSPersistentContainer
    private let context: NSManagedObjectContext

    /// Why the store couldn't be opened.
    public enum LoadingError: Error {
        case modelNotFound
        case storeNotLoaded(any Error)
    }

    // Loaded once: stores sharing one model avoid Core Data warning that two models claim its classes. Never changed after loading.
    nonisolated(unsafe) private static let model = Bundle.brimCore.url(forResource: "EventStore", withExtension: "momd")
        .flatMap(NSManagedObjectModel.init(contentsOf:))

    public init(storeURL: URL) throws {
        guard let model = Self.model else { throw LoadingError.modelNotFound }
        container = NSPersistentContainer(name: "EventStore", managedObjectModel: model)
        if storeURL != URL(fileURLWithPath: "/dev/null") {
            let directory = storeURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        }
        let description = NSPersistentStoreDescription(url: storeURL)
        // Removed text must not survive on disk: deleted content is zeroed, even in freed pages (the
        // system's default zeroes it only where that costs no extra writes), and a rollback journal,
        // deleted at each commit, keeps no old pages around as a write-ahead log does.
        description.setOption(["secure_delete": "1", "journal_mode": "DELETE"] as NSDictionary, forKey: NSSQLitePragmasOption)
        container.persistentStoreDescriptions = [description]
        var loadError: (any Error)?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw LoadingError.storeNotLoaded(loadError) }
        context = container.newBackgroundContext()
    }

    public func insert(_ events: [Event]) throws {
        try perform { context in
            // Read from the store each time, so another store on the same file can't hand out the same numbers.
            var sequence = try ManagedEvent.lastSequence(in: context)
            for event in events {
                sequence += 1
                try ManagedEvent.make(event, sequence: sequence, in: context)
            }
        }
    }

    public func retrieve(since timestamp: Double) throws -> StoredEvents {
        try perform { context in
            let managed = try context.fetch(ManagedEvent.fetchRequest(since: timestamp))
            let events = managed.compactMap(\.event)
            return StoredEvents(events: events, unreadable: managed.count - events.count)
        }
    }

    public func deleteEvents(before timestamp: Double) throws {
        try batchDelete(ManagedEvent.entityName, before: timestamp)
    }

    public func deleteAll() throws {
        try batchDelete(ManagedEvent.entityName)
    }

    public func removeCapturedText() throws -> Int {
        try batchDelete(ManagedText.entityName)
    }

    /// Deletes the entity's objects, only those with a timestamp before `timestamp` when given, in the store
    /// without loading them, and returns how many there were. The cascade from an event to its text still applies.
    @discardableResult
    private func batchDelete(_ entityName: String, before timestamp: Double? = nil) throws -> Int {
        try perform { context in
            let request = NSFetchRequest<any NSFetchRequestResult>(entityName: entityName)
            request.predicate = timestamp.map { NSPredicate(format: "%K < %lf", #keyPath(ManagedEvent.timestamp), $0) }
            let delete = NSBatchDeleteRequest(fetchRequest: request)
            delete.resultType = .resultTypeCount
            return try (context.execute(delete) as? NSBatchDeleteResult)?.result as? Int ?? 0
        }
    }

    /// Runs `work` on the context's queue and saves what it changed, rolling back if anything fails.
    /// The context is reset afterwards, so it holds no objects between calls.
    private func perform<T: Sendable>(_ work: @Sendable (NSManagedObjectContext) throws -> T) throws -> T {
        try context.performAndWait { [context] in
            defer { context.reset() }
            do {
                let result = try work(context)
                if context.hasChanges {
                    try context.save()
                }
                return result
            } catch {
                context.rollback()
                throw error
            }
        }
    }
}

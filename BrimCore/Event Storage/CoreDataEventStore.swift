import CoreData

/// Keeps events in a Core Data SQLite store at `storeURL`; `/dev/null` keeps them in memory.
public final class CoreDataEventStore: EventStore, @unchecked Sendable {
    // Safe to share: every use of the context and `lastSequence` runs on the context's queue.
    private let container: NSPersistentContainer
    private let context: NSManagedObjectContext
    private var lastSequence: Int64 = 0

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
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: storeURL)]
        var loadError: (any Error)?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw LoadingError.storeNotLoaded(loadError) }
        context = container.newBackgroundContext()
        lastSequence = try context.performAndWait { [context] in try ManagedEvent.lastSequence(in: context) }
    }

    public func insert(_ events: [Event]) throws {
        try context.performAndWait {
            do {
                for event in events {
                    lastSequence += 1
                    try ManagedEvent.make(event, sequence: lastSequence, in: context)
                }
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
        }
    }

    public func retrieve(since timestamp: Double) throws -> StoredEvents {
        try context.performAndWait {
            let managed = try context.fetch(ManagedEvent.fetchRequest(since: timestamp))
            let events = managed.compactMap(\.event)
            context.reset()
            return StoredEvents(events: events, unreadable: managed.count - events.count)
        }
    }

    public func deleteEvents(before timestamp: Double) throws {
        try delete(before: timestamp)
    }

    public func deleteAll() throws {
        try delete(before: nil)
    }

    /// Deletes the events before `timestamp`, or every event when it is `nil`, each with its text.
    private func delete(before timestamp: Double?) throws {
        try context.performAndWait {
            do {
                try context.fetch(ManagedEvent.fetchRequest(before: timestamp)).forEach(context.delete)
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
            context.reset()
        }
    }
}

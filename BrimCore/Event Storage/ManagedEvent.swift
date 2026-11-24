import CoreData

/// A stored event: the event as a line without its captured text, which is kept apart so it can be removed on its own.
@objc(ManagedEvent)
final class ManagedEvent: NSManagedObject {
    /// Arrival order: higher for each event inserted later.
    @NSManaged var sequence: Int64
    @NSManaged var timestamp: Double
    @NSManaged var line: Data
    @NSManaged var text: ManagedText?
}

@objc(ManagedText)
final class ManagedText: NSManagedObject {
    @NSManaged var prompt: String?
    @NSManaged var response: String?
    @NSManaged var truncated: Bool
    @NSManaged var event: ManagedEvent
}

extension ManagedEvent {
    static func make(_ event: Event, sequence: Int64, in context: NSManagedObjectContext) throws {
        var withoutText = event
        var text: Event.RequestText?
        if case var .requestCompleted(payload) = event.payload {
            text = payload.text
            payload.text = nil
            withoutText.payload = .requestCompleted(payload)
        }

        let managed = ManagedEvent(context: context)
        managed.sequence = sequence
        managed.timestamp = event.timestamp
        managed.line = try EventEncoder.encode(withoutText)
        if let text {
            let managedText = ManagedText(context: context)
            managedText.prompt = text.prompt
            managedText.response = text.response
            managedText.truncated = text.truncated
            managed.text = managedText
        }
    }

    /// The event with its captured text, or `nil` when its line no longer decodes.
    var event: Event? {
        guard var event = try? EventMapper.map(line) else { return nil }
        if let text, case var .requestCompleted(payload) = event.payload {
            payload.text = Event.RequestText(prompt: text.prompt, response: text.response, truncated: text.truncated)
            event.payload = .requestCompleted(payload)
        }
        return event
    }

    static func fetchRequest(since timestamp: Double) -> NSFetchRequest<ManagedEvent> {
        let request = NSFetchRequest<ManagedEvent>(entityName: entity().name!)
        request.predicate = NSPredicate(format: "%K >= %lf", #keyPath(ManagedEvent.timestamp), timestamp)
        request.sortDescriptors = [NSSortDescriptor(key: #keyPath(ManagedEvent.sequence), ascending: true)]
        request.relationshipKeyPathsForPrefetching = [#keyPath(ManagedEvent.text)]
        return request
    }

    /// Events with a timestamp before `timestamp`, or every event when it is `nil`.
    static func fetchRequest(before timestamp: Double?) -> NSFetchRequest<ManagedEvent> {
        let request = NSFetchRequest<ManagedEvent>(entityName: entity().name!)
        request.predicate = timestamp.map { NSPredicate(format: "%K < %lf", #keyPath(ManagedEvent.timestamp), $0) }
        request.includesPropertyValues = false
        return request
    }

    /// The highest sequence stored, or 0 when there is none.
    static func lastSequence(in context: NSManagedObjectContext) throws -> Int64 {
        let request = NSFetchRequest<ManagedEvent>(entityName: entity().name!)
        request.sortDescriptors = [NSSortDescriptor(key: #keyPath(ManagedEvent.sequence), ascending: false)]
        request.fetchLimit = 1
        return try context.fetch(request).first?.sequence ?? 0
    }
}

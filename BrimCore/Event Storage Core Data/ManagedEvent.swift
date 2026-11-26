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
        withoutText.text = nil

        let managed = ManagedEvent(context: context)
        managed.sequence = sequence
        managed.timestamp = event.timestamp
        managed.line = try EventEncoder.encode(withoutText)
        if let text = event.text {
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
        event.text = text.map { Event.RequestText(prompt: $0.prompt, response: $0.response, truncated: $0.truncated) }
        return event
    }

    static func fetchRequest(since timestamp: Double) -> NSFetchRequest<ManagedEvent> {
        let request = NSFetchRequest<ManagedEvent>(entityName: entityName)
        request.predicate = NSPredicate(format: "%K >= %lf", #keyPath(ManagedEvent.timestamp), timestamp)
        request.sortDescriptors = [NSSortDescriptor(key: #keyPath(ManagedEvent.sequence), ascending: true)]
        request.relationshipKeyPathsForPrefetching = [#keyPath(ManagedEvent.text)]
        return request
    }

    /// The highest sequence stored, or 0 when there is none.
    static func lastSequence(in context: NSManagedObjectContext) throws -> Int64 {
        let request = NSFetchRequest<NSDictionary>(entityName: entityName)
        request.resultType = .dictionaryResultType
        request.propertiesToFetch = [#keyPath(ManagedEvent.sequence)]
        request.sortDescriptors = [NSSortDescriptor(key: #keyPath(ManagedEvent.sequence), ascending: false)]
        request.fetchLimit = 1
        return try context.fetch(request).first?[#keyPath(ManagedEvent.sequence)] as? Int64 ?? 0
    }
}

extension NSManagedObject {
    /// The name of this class's entity in the loaded model.
    static var entityName: String {
        entity().name ?? String(describing: self)
    }
}

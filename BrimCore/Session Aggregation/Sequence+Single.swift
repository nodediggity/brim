extension Sequence {
    /// The only element that satisfies `predicate`, or `nil` when none or several do. Stops at the second.
    func single(where predicate: (Element) throws -> Bool) rethrows -> Element? {
        var found: Element?
        for element in self where try predicate(element) {
            if found != nil { return nil }
            found = element
        }
        return found
    }
}

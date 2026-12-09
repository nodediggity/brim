extension Sequence {
    /// `nil` when none or several match; stops at the second.
    func single(where predicate: (Element) throws -> Bool) rethrows -> Element? {
        var found: Element?
        for element in self where try predicate(element) {
            if found != nil { return nil }
            found = element
        }
        return found
    }
}

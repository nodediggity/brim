extension Sequence {
    /// The elements grouped by `key`: the groups in the order of their first element, each group's elements in sequence order.
    func grouped<Key: Hashable>(by key: (Element) throws -> Key) rethrows -> [(key: Key, elements: [Element])] {
        var groups: [(key: Key, elements: [Element])] = []
        var indexOfKey: [Key: Int] = [:]
        for element in self {
            let elementKey = try key(element)
            if let index = indexOfKey[elementKey] {
                groups[index].elements.append(element)
            } else {
                indexOfKey[elementKey] = groups.count
                groups.append((elementKey, [element]))
            }
        }
        return groups
    }
}

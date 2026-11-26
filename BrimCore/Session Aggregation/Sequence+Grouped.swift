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

extension Sequence {
    /// The elements by when each appeared, the latest first, and on a tie by `id`.
    func newestFirst<ID: Comparable>(appearedAt: (Element) -> Double, id: (Element) -> ID) -> [Element] {
        map { (element: $0, appearedAt: appearedAt($0), id: id($0)) }
            .sorted { $0.appearedAt != $1.appearedAt ? $0.appearedAt > $1.appearedAt : $0.id < $1.id }
            .map(\.element)
    }
}

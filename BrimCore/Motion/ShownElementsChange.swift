/// What changed between two showings of a screen's elements, each known by a key and, where it eases, a value.
public struct ShownElementsChange<Key: Hashable & Sendable>: Equatable, Sendable {
    public let appeared: Set<Key>
    public let gone: Set<Key>
    public let eased: [Key: EasedValue]

    public init(from shown: [Key: Double?], to new: [Key: Double?]) {
        appeared = Set(new.keys).subtracting(shown.keys)
        gone = Set(shown.keys).subtracting(new.keys)
        eased = new.reduce(into: [:]) { eased, element in
            guard let to = element.value, let from = shown[element.key] ?? nil, from != to else { return }
            eased[element.key] = EasedValue(from: from, to: to)
        }
    }
}

/// A kept element's value moving from the old to the new.
public struct EasedValue: Equatable, Sendable {
    /// Which way a number rolls: up as it grows, down as it falls.
    public enum Roll: Equatable, Sendable {
        case up, down
    }

    public let from: Double
    public let to: Double

    public init(from: Double, to: Double) {
        self.from = from
        self.to = to
    }

    public var roll: Roll { to > from ? .up : .down }
}

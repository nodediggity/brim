import Foundation

/// The initialisers the probe rebinds, per simulator runtime.
public struct ProbeSymbolTable: Decodable, Sendable {
    public static let supportedSchema = 2

    /// An initialiser of a session.
    public struct Symbol: Decodable, Hashable, Sendable {
        public var name: String
        public var mangled: String
        public var demangled: String?
        /// The first runtime that exports it.
        public var since: String?
        public var generic: Bool
        /// Read from `throws`: when the call threw, the session it would have made doesn't exist.
        public var canThrow: Bool
        /// Whether the probe rebinds it; a listed symbol may not be.
        public var hook: Bool

        enum CodingKeys: String, CodingKey {
            case name, mangled, demangled, since, generic, hook
            case canThrow = "throws"
        }

        public init(name: String, mangled: String, demangled: String?, since: String?, generic: Bool, canThrow: Bool, hook: Bool) {
            self.name = name
            self.mangled = mangled
            self.demangled = demangled
            self.since = since
            self.generic = generic
            self.canThrow = canThrow
            self.hook = hook
        }
    }

    /// The symbols of one runtime.
    public struct Runtime: Decodable, Hashable, Sendable {
        public var runtime: String
        public var build: String?
        public var source: String?
        public var symbols: [Symbol]

        /// The symbols the probe rebinds, in table order.
        public var hooked: [Symbol] { symbols.filter(\.hook) }
    }

    /// The entry chosen for a runtime.
    public struct Selection: Hashable, Sendable {
        public var runtime: Runtime
        /// Whether the entry is for exactly the version asked for.
        public var isExact: Bool
    }

    /// A table in a layout this build doesn't read.
    public struct UnsupportedSchema: Error, Hashable, CustomStringConvertible {
        public var schema: Int
        public var description: String { "symbol table schema \(schema) (this build reads \(ProbeSymbolTable.supportedSchema))" }
    }

    public var schema: Int
    public var runtimes: [Runtime]

    public init(json: Data) throws {
        // Another schema's layout may not decode at all, so its number is read first.
        struct Header: Decodable { var schema: Int }
        let header = try JSONDecoder().decode(Header.self, from: json)
        guard header.schema == Self.supportedSchema else { throw UnsupportedSchema(schema: header.schema) }
        self = try JSONDecoder().decode(Self.self, from: json)
    }

    /// The entry for exactly `version`, else the newest older one, else the oldest; `nil` only from an empty table. A
    /// version such as `27.1 (24A94232)` is compared by its numbers, `27` the same as `27.0`.
    public func select(runtime version: String) -> Selection? {
        let wanted = Self.components(version)
        let sorted = runtimes.sorted { Self.components($0.runtime).lexicographicallyPrecedes(Self.components($1.runtime)) }
        if let exact = sorted.last(where: { Self.components($0.runtime) == wanted }) {
            return Selection(runtime: exact, isExact: true)
        }
        if let older = sorted.last(where: { !wanted.lexicographicallyPrecedes(Self.components($0.runtime)) }) {
            return Selection(runtime: older, isExact: false)
        }
        return sorted.first.map { Selection(runtime: $0, isExact: false) }
    }

    private static func components(_ version: String) -> [Int] {
        var parts = version.prefix { $0.isNumber || $0 == "." }.split(separator: ".").compactMap { Int($0) }
        while parts.count > 1, parts.last == 0 { parts.removeLast() }
        return parts
    }
}

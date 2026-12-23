/// One use of the `brim` command, as read from its arguments.
public enum BrimCommand: Sendable, Hashable {
    case run(RunOptions)
    case watch(WatchOptions)
    case compare(CompareOptions)
    /// The help for one command, or the menu of them all.
    case help(Topic?)
    case version

    /// The commands that have help of their own, by the names they're given.
    public enum Topic: String, Sendable, Hashable, CaseIterable {
        case run, watch, compare
    }

    public struct RunOptions: Sendable, Hashable {
        /// A bundle identifier, or the path of a built app to install first.
        public var app: String
        public var appArguments: [String] = []
        public var requests: Int?
        public var maxContext: ContextLimit?
        /// A booted simulator's name or UDID.
        public var device: String?
        /// The app is a Mac app, given by its bundle identifier.
        public var mac = false
        public var timeout: Int = 120
        public var json = false
        public var includeText = false

        public init(app: String) {
            self.app = app
        }
    }

    public struct WatchOptions: Sendable, Hashable {
        public var app: String?
        /// Marks the requests that go over it.
        public var maxContext: ContextLimit?
        public var json = false

        public init() {}
    }

    public struct CompareOptions: Sendable, Hashable {
        public var before: String
        public var after: String
        public var json = false

        public init(before: String, after: String) {
            self.before = before
            self.after = after
        }
    }

    /// Arguments that aren't a command.
    public enum UsageError: Error, Sendable, Hashable {
        case unknownCommand(String)
        case unknownOption(String)
        case missingValue(option: String)
        case invalidValue(option: String, value: String)
        case missingApp
        case missingRuns
        case unexpectedArgument(String)
        case notTogether(String, String)
    }
}

extension BrimCommand {
    /// `arguments` leave out the command's own name.
    public init(arguments: [String]) throws(UsageError) {
        let command = arguments.first ?? "help"
        let ownArguments = arguments.prefix { $0 != "--" }
        if ownArguments.contains(where: ["-h", "--help"].contains) {
            self = .help(command.hasPrefix("-") || command == "help" ? nil : try Self.topic(command))
            return
        }
        var reader = ArgumentReader(ownArguments.dropFirst())
        switch command {
        case "run": self = .run(try Self.run(&reader, appArguments: Array(arguments.dropFirst(ownArguments.count + 1))))
        case "watch": self = .watch(try Self.watch(&reader))
        case "compare": self = .compare(try Self.compare(&reader))
        case "help": self = .help(try Self.help(&reader))
        case "version", "--version": self = .version
        default: throw command.hasPrefix("-") ? .unknownOption(command) : .unknownCommand(command)
        }
    }

    private static func topic(_ name: String) throws(UsageError) -> Topic {
        guard let topic = Topic(rawValue: name) else { throw .unknownCommand(name) }
        return topic
    }

    private static func help(_ reader: inout ArgumentReader) throws(UsageError) -> Topic? {
        var topic: Topic?
        while let argument = reader.next() {
            switch argument {
            case .value(let name) where topic == nil: topic = try Self.topic(name)
            case .value(let extra): throw .unexpectedArgument(extra)
            case .option(let name): throw .unknownOption(name)
            }
        }
        return topic
    }

    private static func run(_ reader: inout ArgumentReader, appArguments: [String]) throws(UsageError) -> RunOptions {
        var options = RunOptions(app: "")
        while let argument = reader.next() {
            switch argument {
            case .option("--requests"): options.requests = try reader.value(of: "--requests", positive)
            case .option("--max-context"): options.maxContext = try reader.value(of: "--max-context") { ContextLimit($0) }
            case .option("--device"): options.device = try reader.value(of: "--device") { $0 }
            case .option("--mac"): options.mac = true
            case .option("--timeout"): options.timeout = try reader.value(of: "--timeout", positive)
            case .option("--json"): options.json = true
            case .option("--include-text"): options.includeText = true
            case .option(let name): throw .unknownOption(name)
            case .value(let app) where options.app.isEmpty: options.app = app
            case .value(let extra): throw .unexpectedArgument(extra)
            }
        }
        guard !options.app.isEmpty else { throw .missingApp }
        guard options.device == nil || !options.mac else { throw .notTogether("--device", "--mac") }
        options.appArguments = appArguments
        return options
    }

    private static func watch(_ reader: inout ArgumentReader) throws(UsageError) -> WatchOptions {
        var options = WatchOptions()
        while let argument = reader.next() {
            switch argument {
            case .option("--app"): options.app = try reader.value(of: "--app") { $0 }
            case .option("--max-context"): options.maxContext = try reader.value(of: "--max-context") { ContextLimit($0) }
            case .option("--json"): options.json = true
            case .option(let name): throw .unknownOption(name)
            case .value(let extra): throw .unexpectedArgument(extra)
            }
        }
        // Each line of JSON is an event as it was heard, with nowhere to mark it.
        guard options.maxContext == nil || !options.json else { throw .notTogether("--max-context", "--json") }
        return options
    }

    private static func compare(_ reader: inout ArgumentReader) throws(UsageError) -> CompareOptions {
        var runs: [String] = []
        var json = false
        while let argument = reader.next() {
            switch argument {
            case .option("--json"): json = true
            case .option(let name): throw .unknownOption(name)
            case .value(let path) where runs.count < 2: runs.append(path)
            case .value(let extra): throw .unexpectedArgument(extra)
            }
        }
        guard runs.count == 2 else { throw .missingRuns }
        var options = CompareOptions(before: runs[0], after: runs[1])
        options.json = json
        return options
    }

    private static func positive(_ text: String) -> Int? {
        Int(text).flatMap { $0 > 0 ? $0 : nil }
    }
}

/// Goes through arguments, taking `--name value` and `--name=value` alike.
private struct ArgumentReader {
    enum Argument {
        case option(String)
        case value(String)
    }

    private var rest: ArraySlice<String>
    /// The value given with the last option by `=`.
    private var attached: String?
    private var lastOption = ""

    init(_ arguments: ArraySlice<String>) {
        rest = arguments
    }

    mutating func next() -> Argument? {
        // A flag given a value with `=` isn't one this command knows.
        if let attached {
            self.attached = nil
            return .option("\(lastOption)=\(attached)")
        }
        guard let argument = rest.popFirst() else { return nil }
        guard argument.hasPrefix("-"), argument != "-" else { return .value(argument) }
        let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        lastOption = String(parts[0])
        attached = parts.count == 2 ? String(parts[1]) : nil
        return .option(lastOption)
    }

    mutating func value<Value>(of option: String, _ read: (String) -> Value?) throws(BrimCommand.UsageError) -> Value {
        guard let text = attached ?? rest.popFirst(), !text.isEmpty else { throw .missingValue(option: option) }
        attached = nil
        guard let value = read(text) else { throw .invalidValue(option: option, value: text) }
        return value
    }
}

import FoundationModels

/// A session the probe follows.
public protocol ProbeSession: AnyObject {
    var isResponding: Bool { get }
}

extension LanguageModelSession: ProbeSession {}

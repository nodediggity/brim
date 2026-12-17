import Foundation
import FoundationModels

/// Picks Foundation Models' context overflows out of the errors an app throws.
public enum OverflowRecogniser {
    /// The overflow `box` holds, `box` being a thrown error's box as the Swift runtime's throw handler gets it.
    public static func overflow(inErrorBox box: UnsafeMutableRawPointer, at time: @autoclosure () -> Date) -> OverflowTracker.Overflow? {
        // An `any Error` is one reference to its box. Coerced so it isn't opened to the object's own type.
        let error = unsafeBitCast(Unmanaged<AnyObject>.fromOpaque(box).takeUnretainedValue() as AnyObject, to: (any Error).self)
        return overflow(in: error, at: time())
    }

    /// The overflow `error` is. Compares types before any cast, so other errors, NSErrors among them, are
    /// never bridged, and reads `time` only for an overflow.
    public static func overflow(in error: any Error, at time: @autoclosure () -> Date) -> OverflowTracker.Overflow? {
        let type = ObjectIdentifier(Swift.type(of: error))
        if #available(iOS 27.0, macOS 27.0, *), type == ObjectIdentifier(LanguageModelError.self) {
            guard case .contextSizeExceeded(let info) = error as? LanguageModelError else { return nil }
            return OverflowTracker.Overflow(tokenCount: info.tokenCount, contextSize: info.contextSize, at: time())
        }
        return (EarlierError.self as any EarlierErrors.Type).overflow(in: error, type: type, at: time())
    }
}

/// The error Foundation Models threw before `LanguageModelError`, still thrown on 26 and to apps that catch it.
// Called through this protocol, whose requirement isn't deprecated, so reading the deprecated error doesn't warn.
private protocol EarlierErrors {
    static func overflow(in error: any Error, type: ObjectIdentifier, at time: @autoclosure () -> Date) -> OverflowTracker.Overflow?
}

private enum EarlierError: EarlierErrors {
    @available(iOS, deprecated: 27.0)
    @available(macOS, deprecated: 27.0)
    static func overflow(in error: any Error, type: ObjectIdentifier, at time: @autoclosure () -> Date) -> OverflowTracker.Overflow? {
        guard type == ObjectIdentifier(LanguageModelSession.GenerationError.self),
            case .exceededContextWindowSize = error as? LanguageModelSession.GenerationError
        else { return nil }
        return OverflowTracker.Overflow(at: time())
    }
}

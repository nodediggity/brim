import BrimProbeCore
import FoundationModels

// The library is where Foundation Models meets the probe's ports.
// swift-format-ignore: AvoidRetroactiveConformances
extension LanguageModelSession: @retroactive ProbeSession {
    public var usageSoFar: UsageLedger.Cumulative? {
        guard #available(iOS 27.0, *) else { return nil }
        return UsageLedger.Cumulative(input: usage.input.totalTokenCount, cached: usage.input.cachedTokenCount, output: usage.output.totalTokenCount)
    }
}

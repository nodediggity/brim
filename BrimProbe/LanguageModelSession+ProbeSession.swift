import BrimProbeCore
import FoundationModels

// The library is where Foundation Models meets the probe's ports.
extension LanguageModelSession: @retroactive ProbeSession {}

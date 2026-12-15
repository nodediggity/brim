import BrimProbeCore
import FoundationModels

/// The system's model, which the app's sessions use unless they name another.
struct SystemProbeModel: ProbeModel {
    var contextSize: Int {
        SystemLanguageModel.default.contextSize
    }
}

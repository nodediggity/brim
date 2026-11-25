/// The banner over the popover's content while tracking is paused.
public struct PausedBannerViewModel: Equatable, Sendable {
    public let text: String
    public let resumeTitle: String

    public init(text: String, resumeTitle: String) {
        self.text = text
        self.resumeTitle = resumeTitle
    }
}

/// The session the inspector shows, in its chosen view, with the name the user gave it and whether text capture is on.
public struct InspectedSession {
    public var session: Session
    public var view: InspectorView
    public var name: String?
    public var captureText: Bool

    public init(session: Session, view: InspectorView, name: String? = nil, captureText: Bool = false) {
        self.session = session
        self.view = view
        self.name = name
        self.captureText = captureText
    }
}

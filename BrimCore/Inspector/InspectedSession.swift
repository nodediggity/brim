/// The session the inspector shows, in its chosen view, with the name the user gave it.
public struct InspectedSession {
    public var session: Session
    public var view: InspectorView
    public var name: String?

    public init(session: Session, view: InspectorView, name: String? = nil) {
        self.session = session
        self.view = view
        self.name = name
    }
}

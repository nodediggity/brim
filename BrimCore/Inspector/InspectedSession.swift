/// The session the inspector shows, in its chosen view.
public struct InspectedSession {
    public var session: Session
    public var view: InspectorView

    public init(session: Session, view: InspectorView) {
        self.session = session
        self.view = view
    }
}

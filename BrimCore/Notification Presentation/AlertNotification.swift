/// A notification about a session's context, worded and ready to post.
public struct AlertNotification: Sendable, Equatable {
    /// The same for every notification of one kind about one session.
    public var identifier: String
    public var title: String
    public var body: String
    public var session: Session.Key

    public init(identifier: String, title: String, body: String, session: Session.Key) {
        self.identifier = identifier
        self.title = title
        self.body = body
        self.session = session
    }
}

/// Where the names the user gave sessions are kept between launches.
@MainActor
public protocol SessionNamesStore: AnyObject {
    /// The names last saved; none when nothing was saved or what was saved can't be read.
    func load() -> SessionNames

    func save(_ names: SessionNames)
}

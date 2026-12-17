import BrimCore
import Foundation
import Synchronization

/// Records the folders made and files written, failing at the URLs in `failures`.
final class ExportFileWriterSpy: ExportFileWriter {
    enum Action: Equatable {
        case createFolder(URL)
        case write(Data, URL)
    }

    private let state = Mutex<(actions: [Action], failures: Set<URL>)>(([], []))

    var actions: [Action] { state.withLock { $0.actions } }

    var failures: Set<URL> {
        get { state.withLock { $0.failures } }
        set { state.withLock { $0.failures = newValue } }
    }

    func createFolder(at url: URL) throws {
        try record(.createFolder(url), at: url)
    }

    func write(_ data: Data, to url: URL) throws {
        try record(.write(data, url), at: url)
    }

    private func record(_ action: Action, at url: URL) throws {
        let fails = state.withLock {
            $0.actions.append(action)
            return $0.failures.contains(url)
        }
        if fails { throw anyError() }
    }
}

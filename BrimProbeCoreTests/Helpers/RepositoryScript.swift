import Foundation

/// Runs one of the repository's scripts, giving its exit status and what it wrote to standard error.
func runRepositoryScript(
    _ path: String, _ arguments: [String], shell: String = "/bin/bash", environment: [String: String] = [:]
) throws -> (status: Int32, errors: String) {
    let process = Process()
    let errors = Pipe()
    process.executableURL = URL(fileURLWithPath: shell)
    process.arguments = [RepositoryFiles.url(path).path] + arguments
    process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
    process.standardError = errors
    process.standardOutput = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
}

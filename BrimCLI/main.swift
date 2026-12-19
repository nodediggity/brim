import BrimCore
import Foundation

// Output to a file or a pipe would otherwise wait until the command ends.
setvbuf(stdout, nil, _IOLBF, 0)

let session = CommandSession()
let interruptions = session.endingOnSignals()
let tool = CommandLineTool(dependencies: session.dependencies(), version: CommandSession.version, locale: .current, timeZone: .current)
let exitCode = await tool.run(arguments: Array(CommandLine.arguments.dropFirst()))
await session.end()
exit(exitCode.rawValue)

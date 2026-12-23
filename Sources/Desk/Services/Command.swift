import Foundation

/// Runs a command-line tool and gives back what it printed (git and osascript). It never waits for ever: after `timeout`
/// the tool is stopped, and a helper the tool leaves behind, such as git's https process on a dead network, cannot
/// hold Desk by keeping the pipe open.
enum Command {
    struct Output {
        var status: Int32
        var timedOut: Bool
        var out: Data
        var err: Data
    }

    /// How long to wait for the last words of a tool that has ended.
    static let grace: TimeInterval = 1

    /// `merged`: errors go into `out`, in the order they were printed.
    static func run(_ tool: String, _ arguments: [String], environment: [String: String]? = nil, merged: Bool = false,
                    timeout: TimeInterval) throws -> Output {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        if let environment { process.environment = environment }
        let out = Reader(), err = Reader()
        process.standardOutput = out.pipe
        process.standardError = merged ? out.pipe : err.pipe
        process.standardInput = FileHandle.nullDevice
        let ended = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in ended.signal() }
        try process.run()
        let timedOut = ended.wait(timeout: .now() + timeout) == .timedOut
        if timedOut {
            process.terminate()
            if ended.wait(timeout: .now() + grace) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                ended.wait()
            }
        }
        return Output(status: process.terminationStatus, timedOut: timedOut, out: out.finish(), err: merged ? Data() : err.finish())
    }

    /// Collects a pipe's bytes as they come, so a tool that prints a lot never stops to wait for Desk.
    private final class Reader: @unchecked Sendable {
        let pipe = Pipe()
        private let lock = NSLock()
        private let ended = DispatchSemaphore(value: 0)
        private var data = Data()

        init() {
            pipe.fileHandleForReading.readabilityHandler = { [self] handle in
                let new = handle.availableData
                if new.isEmpty {
                    handle.readabilityHandler = nil
                    ended.signal()
                } else {
                    lock.withLock { data.append(new) }
                }
            }
        }

        /// Everything printed so far. The end of the pipe is waited for only a moment: a helper may still hold it open.
        func finish() -> Data {
            _ = ended.wait(timeout: .now() + Command.grace)
            pipe.fileHandleForReading.readabilityHandler = nil
            return lock.withLock { data }
        }
    }
}

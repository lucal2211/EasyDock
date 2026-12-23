import Foundation

enum Shell {
    struct Result { let status: Int32; let output: String; let error: String }

    static func run(command: String, directory: String? = nil, timeout: TimeInterval) -> Result {
        run(executable: "/bin/zsh", arguments: ["-lc", command], directory: directory, timeout: timeout)
    }

    static func run(executable: String, arguments: [String] = [], directory: String? = nil, timeout: TimeInterval) -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let directory { process.currentDirectoryURL = URL(fileURLWithPath: directory) }
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do { try process.run() } catch { return Result(status: -1, output: "", error: error.localizedDescription) }

        let deadline = DispatchTime.now() + timeout
        DispatchQueue.global().asyncAfter(deadline: deadline) { if process.isRunning { process.terminate() } }
        // Read both pipes at the same time, a full stderr pipe would otherwise block the script
        var error = Data()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            error = err.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let output = out.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        return Result(status: process.terminationStatus,
                      output: String(decoding: output, as: UTF8.self),
                      error: String(decoding: error, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

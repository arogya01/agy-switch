import Foundation

protocol SecretBackend: Sendable {
    func get(service: String, account: String) async throws -> String?
    func set(service: String, account: String, value: String) async throws
    func delete(service: String, account: String) async throws
    func accounts(service: String) async throws -> [String]
}

struct SecretBackendError: Error, LocalizedError, Equatable {
    let operation: String
    let status: Int32

    var errorDescription: String? {
        "Keychain \(operation) failed (status \(status))."
    }
}

struct SecurityCLI: SecretBackend {
    private static let securityPath = "/usr/bin/security"

    private let runner: ProcessRunner

    init(runner: ProcessRunner = ProcessRunner()) {
        self.runner = runner
    }

    func get(service: String, account: String) async throws -> String? {
        let result = try await runner.run(
            Self.securityPath,
            arguments: ["find-generic-password", "-s", service, "-a", account, "-w"]
        )
        guard result.status == 0 else { return nil }
        let value = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    func set(service: String, account: String, value: String) async throws {
        let result = try await runner.run(
            Self.securityPath,
            arguments: ["add-generic-password", "-U", "-s", service, "-a", account, "-w", value]
        )
        guard result.status == 0 else {
            throw SecretBackendError(operation: "write", status: result.status)
        }
    }

    func delete(service: String, account: String) async throws {
        _ = try await runner.run(
            Self.securityPath,
            arguments: ["delete-generic-password", "-s", service, "-a", account]
        )
    }

    func accounts(service: String) async throws -> [String] {
        let result = try await runner.run(Self.securityPath, arguments: ["dump-keychain"])
        guard result.status == 0 else {
            throw SecretBackendError(operation: "list", status: result.status)
        }
        return Self.parseAccounts(from: result.stdout, service: service)
    }

    /// `security dump-keychain` is the only enumeration path; each item block
    /// carries `"svce"<blob>="<service>"` and `"acct"<blob>="<email>"`.
    static func parseAccounts(from dump: String, service: String) -> [String] {
        let marker = "\"svce\"<blob>=\"\(service)\""
        let accountMarker = "\"acct\"<blob>=\""
        var emails = Set<String>()

        for block in dump.components(separatedBy: "keychain:") {
            guard block.contains(marker) else { continue }
            for line in block.split(separator: "\n") {
                let text = String(line)
                guard let keyRange = text.range(of: accountMarker) else { continue }
                let rest = text[keyRange.upperBound...]
                guard let end = rest.firstIndex(of: "\"") else { continue }
                emails.insert(String(rest[..<end]))
                break
            }
        }

        return emails.sorted()
    }
}

final class ProcessRunner: @unchecked Sendable {
    struct Output: Sendable {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    func run(_ executable: String, arguments: [String]) async throws -> Output {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments

                let io = ProcessIO()
                process.standardOutput = io.stdout
                process.standardError = io.stderr

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                let collector = OutputCollector()
                let group = DispatchGroup()

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    collector.setStdout(io.stdout.fileHandleForReading.readDataToEndOfFile())
                    group.leave()
                }

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    collector.setStderr(io.stderr.fileHandleForReading.readDataToEndOfFile())
                    group.leave()
                }

                group.wait()
                process.waitUntilExit()

                continuation.resume(
                    returning: Output(
                        status: process.terminationStatus,
                        stdout: collector.stdout,
                        stderr: collector.stderr
                    )
                )
            }
        }
    }
}

private final class ProcessIO: @unchecked Sendable {
    let stdout = Pipe()
    let stderr = Pipe()
}

private final class OutputCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var stdoutData = Data()
    private var stderrData = Data()

    func setStdout(_ data: Data) {
        lock.lock()
        stdoutData = data
        lock.unlock()
    }

    func setStderr(_ data: Data) {
        lock.lock()
        stderrData = data
        lock.unlock()
    }

    var stdout: String {
        lock.lock()
        defer { lock.unlock() }
        return String(decoding: stdoutData, as: UTF8.self)
    }

    var stderr: String {
        lock.lock()
        defer { lock.unlock() }
        return String(decoding: stderrData, as: UTF8.self)
    }
}

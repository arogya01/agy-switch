import AppKit
import Darwin
import Foundation

struct StoppedBackends: Sendable {
    let hub: [pid_t]
    let agy: [pid_t]

    var isEmpty: Bool { hub.isEmpty && agy.isEmpty }
}

struct BackendController: Sendable {
    static var defaultDaemonDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity/daemon")
    }

    private let runner: ProcessRunner
    private let daemonDirectory: URL

    init(
        runner: ProcessRunner = ProcessRunner(),
        daemonDirectory: URL = BackendController.defaultDaemonDirectory
    ) {
        self.runner = runner
        self.daemonDirectory = daemonDirectory
    }

    /// Hub writes one `hub_<pid>.json` per live backend; the file carries the pid.
    func hubPIDs() -> [pid_t] {
        let fileManager = FileManager.default
        guard let names = try? fileManager.contentsOfDirectory(atPath: daemonDirectory.path) else {
            return []
        }

        var pids = Set<pid_t>()
        for name in names where name.hasPrefix("hub_") && name.hasSuffix(".json") {
            let url = daemonDirectory.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let dictionary = object as? [String: Any],
                  let pid = dictionary["pid"] as? Int,
                  pid > 0
            else { continue }
            pids.insert(pid_t(pid))
        }
        return pids.sorted()
    }

    func agyHubPIDs() async -> [pid_t] {
        guard let result = try? await runner.run(
            "/usr/bin/pgrep",
            arguments: ["-f", "agy --hub"]
        ), result.status == 0
        else { return [] }

        return result.stdout
            .split(whereSeparator: { $0.isWhitespace })
            .compactMap { pid_t($0) }
    }

    func stopAll() async -> StoppedBackends {
        let hub = hubPIDs()
        let agy = await agyHubPIDs()

        for pid in hub + agy where pid > 1 {
            kill(pid, SIGTERM)
        }

        return StoppedBackends(hub: hub, agy: agy)
    }

    func waitForRespawn(oldHub: [pid_t], timeout: TimeInterval) async -> Bool {
        guard !oldHub.isEmpty else { return true }

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let current = hubPIDs()
            if current.contains(where: { !oldHub.contains($0) }) { return true }
            try? await Task.sleep(for: .milliseconds(500))
        }
        return false
    }

    @MainActor
    func openAntigravity() -> Bool {
        openApp(at: "/Applications/Antigravity.app")
    }

    @MainActor
    func openAntigravityIDE() -> Bool {
        openApp(at: "/Applications/Antigravity IDE.app")
    }

    @MainActor
    private func openApp(at path: String) -> Bool {
        guard FileManager.default.fileExists(atPath: path) else { return false }
        return NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}

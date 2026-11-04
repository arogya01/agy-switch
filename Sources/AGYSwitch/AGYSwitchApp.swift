import AppKit
import Darwin
import SwiftUI

@main
struct AGYSwitchApp: App {
    @State private var store: AppStore

    init() {
        if CommandLine.arguments.contains("--status") {
            print(StatusReporter.runBlocking())
            exit(EXIT_SUCCESS)
        }
        _store = State(initialValue: AppStore())
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environment(store)
        } label: {
            Image(systemName: store.isBusy ? "arrow.triangle.2.circlepath" : "arrow.left.arrow.right")
                .accessibilityLabel("AGY Switch")
        }
        .menuBarExtraStyle(.window)
    }
}

enum StatusReporter {
    static func runBlocking() -> String {
        let semaphore = DispatchSemaphore(value: 0)
        let box = ResultBox()

        Task.detached {
            let store = KeychainTokenStore()
            let live = (try? await store.readLive())?.bundle.email
            let profiles = (try? await store.listProfiles()) ?? []

            let liveValue: Any = live.map { $0 as Any } ?? NSNull()
            let payload: [String: Any] = ["live": liveValue, "profiles": profiles]

            if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
               let text = String(data: data, encoding: .utf8) {
                box.value = text
            }
            semaphore.signal()
        }

        semaphore.wait()
        return box.value
    }
}

private final class ResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = "{\"live\":null,\"profiles\":[]}"

    var value: String {
        get {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
        set {
            lock.lock()
            stored = newValue
            lock.unlock()
        }
    }
}

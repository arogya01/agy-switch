import Foundation

enum StatusReporter {
    struct Entry: Sendable, Equatable {
        var live: String?
        var profiles: [String]
    }

    static func render(_ entries: [ProviderID: Entry]) -> String {
        var payload: [String: Any] = [:]
        for id in ProviderID.allCases {
            let entry = entries[id] ?? Entry(live: nil, profiles: [])
            payload[id.rawValue] = [
                "live": entry.live.map { $0 as Any } ?? NSNull(),
                "profiles": entry.profiles.sorted(),
            ] as [String: Any]
        }

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8)
        else { return "{}" }
        return text
    }

    static func collect(_ registry: ProviderRegistry) async -> [ProviderID: Entry] {
        var entries: [ProviderID: Entry] = [:]
        for id in registry.ids {
            let provider = registry[id]
            entries[id] = Entry(
                live: (try? await provider.readLive())??.email,
                profiles: (try? await provider.listProfiles()) ?? []
            )
        }
        return entries
    }

    static func runBlocking(_ registry: ProviderRegistry = .live) -> String {
        let semaphore = DispatchSemaphore(value: 0)
        let box = ResultBox(render([:]))

        Task.detached {
            box.value = render(await collect(registry))
            semaphore.signal()
        }

        semaphore.wait()
        return box.value
    }
}

private final class ResultBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: String

    init(_ initial: String) {
        stored = initial
    }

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

import Foundation

/// Remembers which provider sections are open and which provider's live account changed last.
struct SectionMemory {
    let defaults: UserDefaults

    func storedOpen(_ id: ProviderID) -> Bool? {
        defaults.object(forKey: "agySwitch.section.open.\(id.rawValue)") as? Bool
    }

    func setOpen(_ open: Bool, for id: ProviderID) {
        defaults.set(open, forKey: "agySwitch.section.open.\(id.rawValue)")
    }

    func recordLive(email: String?, for id: ProviderID, now: Date) {
        guard let email, email != defaults.string(forKey: emailKey(id)) else { return }
        defaults.set(email, forKey: emailKey(id))
        defaults.set(now, forKey: changedKey(id))
    }

    /// Most recent live change wins; ties and a fresh install fall back to the first provider.
    func defaultOpen(among ids: [ProviderID]) -> ProviderID? {
        var best: (id: ProviderID, date: Date)?
        for id in ids {
            guard let date = defaults.object(forKey: changedKey(id)) as? Date else { continue }
            if best == nil || date > best!.date { best = (id, date) }
        }
        return best?.id ?? ids.first
    }

    private func emailKey(_ id: ProviderID) -> String { "agySwitch.live.email.\(id.rawValue)" }
    private func changedKey(_ id: ProviderID) -> String { "agySwitch.live.changed.\(id.rawValue)" }
}

struct SwitchRateTracker {
    private var attempts: [Date] = []

    /// Records a switch and returns the limit's warning once it is exceeded.
    mutating func record(at now: Date, limit: RestartRateLimit?) -> String? {
        attempts.append(now)
        attempts.removeAll { now.timeIntervalSince($0) > 60 }
        guard let limit, attempts.count > limit.maxPerMinute else { return nil }
        return limit.warning
    }
}

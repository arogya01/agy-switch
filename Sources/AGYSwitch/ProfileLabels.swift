import Foundation

/// Labels live in UserDefaults under a per-provider key prefix.
final class ProfileLabels {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func label(for email: String, prefix: String) -> String? {
        guard let raw = defaults.string(forKey: prefix + email) else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    func setLabel(_ label: String?, for email: String, prefix: String) {
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            defaults.removeObject(forKey: prefix + email)
        } else {
            defaults.set(trimmed, forKey: prefix + email)
        }
    }

    func remove(email: String, prefix: String) {
        defaults.removeObject(forKey: prefix + email)
    }
}

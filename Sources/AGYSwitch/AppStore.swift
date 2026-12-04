import Foundation
import Observation

enum SwitchError: Error, LocalizedError, Equatable {
    case noProfile(String)
    case restartFailed(app: String)
    case verificationFailed(app: String, expected: String, actual: String?)

    var errorDescription: String? {
        switch self {
        case .noProfile(let email):
            "No saved profile for \(email)."
        case .restartFailed(let app):
            "\(app) did not come back after the restart."
        case .verificationFailed(let app, let expected, let actual):
            "\(app) reports \(actual ?? "no account") instead of \(expected)."
        }
    }
}

@MainActor
@Observable
final class AppStore {
    private enum Keys {
        static let compliance = "agySwitch.complianceAcknowledged"
        static let dontAskAgain = "agySwitch.dontAskAgain"
        static let launchDefault = "agySwitch.launchAtLoginDefaultApplied"
    }

    private let registry: ProviderRegistry
    private let labels: ProfileLabels
    private let defaults: UserDefaults
    private let sections: SectionMemory

    private var addTasks: [ProviderID: Task<Void, Never>] = [:]
    private var rateTrackers: [ProviderID: SwitchRateTracker] = [:]
    private var defaultOpen: ProviderID?

    private(set) var phase: SwitchPhase = .idle
    private(set) var states: [ProviderID: ProviderState] = [:]
    private(set) var openOverrides: [ProviderID: Bool] = [:]
    private(set) var launchAtLoginEnabled = false
    private(set) var settingsNotice: String?
    private(set) var complianceAcknowledged: Bool

    private var storedDontAskAgain: Bool
    var dontAskAgain: Bool {
        get { storedDontAskAgain }
        set {
            storedDontAskAgain = newValue
            defaults.set(newValue, forKey: Keys.dontAskAgain)
        }
    }

    init(
        registry: ProviderRegistry = .live,
        labels: ProfileLabels? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.registry = registry
        self.labels = labels ?? ProfileLabels(defaults: defaults)
        self.defaults = defaults
        self.sections = SectionMemory(defaults: defaults)
        self.complianceAcknowledged = defaults.bool(forKey: Keys.compliance)
        self.storedDontAskAgain = defaults.bool(forKey: Keys.dontAskAgain)
        self.launchAtLoginEnabled = LaunchAtLogin.isEnabled

        for id in registry.ids {
            states[id] = ProviderState()
            openOverrides[id] = sections.storedOpen(id)
        }
    }

    func start() {
        applyLaunchAtLoginDefaultIfNeeded()
    }

    var providerIDs: [ProviderID] { registry.ids }
    var isBusy: Bool { phase.isBusy || states.values.contains { $0.addState == .preparing } }
    var totalAccounts: Int { states.values.reduce(0) { $0 + $1.savedCount } }

    func descriptor(_ id: ProviderID) -> ProviderDescriptor { registry[id].descriptor }
    func state(_ id: ProviderID) -> ProviderState { states[id] ?? ProviderState() }

    func isOpen(_ id: ProviderID) -> Bool {
        openOverrides[id] ?? (id == defaultOpen)
    }

    func setOpen(_ open: Bool, for id: ProviderID) {
        openOverrides[id] = open
        sections.setOpen(open, for: id)
    }

    func acknowledgeCompliance() {
        complianceAcknowledged = true
        defaults.set(true, forKey: Keys.compliance)
    }

    func refresh() async {
        launchAtLoginEnabled = LaunchAtLogin.isEnabled
        let now = Date()
        for id in providerIDs {
            await refresh(id, now: now)
        }
        if defaultOpen == nil { defaultOpen = sections.defaultOpen(among: providerIDs) }
    }

    private func refresh(_ id: ProviderID, now: Date) async {
        let provider = registry[id]
        let prefix = provider.descriptor.labelKeyPrefix

        do {
            let live = try await provider.readLive()
            let saved = try await provider.listProfiles()
            let liveEmail = live?.email

            var rows = saved.map { email in
                Profile(
                    email: email,
                    label: labels.label(for: email, prefix: prefix),
                    isLive: email == liveEmail,
                    isSaved: true,
                    expiry: email == liveEmail ? live?.expiry : nil,
                    detail: email == liveEmail ? live?.detail : nil
                )
            }
            let liveProfile = rows.first { $0.isLive } ?? liveEmail.map { email in
                Profile(
                    email: email,
                    label: labels.label(for: email, prefix: prefix),
                    isLive: true,
                    isSaved: false,
                    expiry: live?.expiry,
                    detail: live?.detail
                )
            }
            if let liveProfile, !liveProfile.isSaved { rows.insert(liveProfile, at: 0) }

            sections.recordLive(email: liveEmail, for: id, now: now)
            mutate(id) {
                $0.live = liveProfile
                $0.profiles = rows
                if $0.notice?.hasPrefix("Could not read accounts") == true { $0.notice = nil }
            }
        } catch {
            mutate(id) { $0.notice = "Could not read accounts: \(error.localizedDescription)" }
        }
    }


    func switchTo(_ id: ProviderID, email: String) async {
        guard complianceAcknowledged, !isBusy else { return }
        guard email != state(id).live?.email else { return }
        guard state(id).profiles.contains(where: { $0.email == email && $0.isSaved }) else {
            mutate(id) { $0.notice = "No saved profile for \(email)." }
            return
        }

        let provider = registry[id]
        let app = provider.descriptor.shortName

        cancelAllAddAccounts()
        for other in providerIDs { mutate(other) { $0.notice = nil } }
        phase = reduce(reduce(phase, .reset), .beginSwitch(id))
        recordSwitchAttempt(id)

        do {
            // Refresh tokens rotate, so the outgoing copy must be re-saved first.
            if let outgoing = try await provider.readLive() {
                _ = try await provider.save(outgoing)
            }
            phase = reduce(phase, .outgoingSaved)

            guard let target = try await provider.loadProfile(email: email) else {
                throw SwitchError.noProfile(email)
            }
            try await provider.install(target)
            phase = reduce(phase, .installed)

            guard await provider.restart() else { throw SwitchError.restartFailed(app: app) }
            phase = reduce(phase, .restarted)

            let live = try? await provider.readLive()
            guard let liveEmail = live?.email, liveEmail == email else {
                throw SwitchError.verificationFailed(app: app, expected: email, actual: live?.email)
            }

            phase = reduce(phase, .verified(email: email))
        } catch {
            phase = reduce(phase, .failed(message: error.localizedDescription))
        }
        await refresh()
    }

    func dismissResult() {
        phase = reduce(phase, .reset)
    }

    private func recordSwitchAttempt(_ id: ProviderID) {
        let limit = registry[id].descriptor.restartRateLimit
        let warning = rateTrackers[id, default: SwitchRateTracker()].record(at: Date(), limit: limit)
        mutate(id) { $0.rateWarning = warning }
    }


    func saveCurrent(_ id: ProviderID) async {
        let provider = registry[id]
        do {
            guard let live = try await provider.readLive(), let email = live.email else {
                mutate(id) { $0.notice = "Not signed in. Nothing to save." }
                return
            }
            _ = try await provider.save(live)
            await refresh()
            mutate(id) { $0.notice = "Saved \(email)." }
        } catch {
            mutate(id) { $0.notice = "Could not save: \(error.localizedDescription)" }
        }
    }

    func remove(_ id: ProviderID, email: String) async {
        guard !isBusy else { return }
        do {
            try await registry[id].remove(email: email)
            labels.remove(email: email, prefix: registry[id].descriptor.labelKeyPrefix)
            await refresh()
            mutate(id) { $0.notice = "Removed \(email)." }
        } catch {
            mutate(id) { $0.notice = "Could not remove \(email): \(error.localizedDescription)" }
        }
    }


    func beginAddAccount(_ id: ProviderID) async {
        guard !isBusy, state(id).addState == .idle else { return }
        let provider = registry[id]

        cancelAllAddAccounts()
        mutate(id) {
            $0.notice = nil
            $0.addState = .preparing
        }

        do {
            try await provider.prepareForNewSignIn()
        } catch {
            mutate(id) {
                $0.addState = .idle
                $0.notice = "Could not prepare a new sign-in: \(error.localizedDescription)"
            }
            return
        }
        await refresh()

        let baseline = (try? await provider.readLive())?.email
        mutate(id) { $0.addState = .watching(previousEmail: baseline) }

        addTasks[id] = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                guard let live = try? await provider.readLive(),
                      let email = live.email,
                      email != baseline
                else { continue }

                self.mutate(id) { $0.addState = .detected(email: email) }
                self.addTasks[id] = nil
                return
            }
        }
    }

    func savePendingAdd(_ id: ProviderID, label: String?) async {
        guard case .detected(let email) = state(id).addState else { return }
        let provider = registry[id]

        do {
            guard let live = try await provider.readLive(), live.email == email else {
                mutate(id) { $0.notice = "Sign in with \(email) again to save it." }
                return
            }

            _ = try await provider.save(live)
            if let label {
                labels.setLabel(label, for: email, prefix: provider.descriptor.labelKeyPrefix)
            }
            cancelAddAccount(id)
            await refresh()
            mutate(id) { $0.notice = "Saved \(email)." }
        } catch {
            mutate(id) { $0.notice = "Could not save: \(error.localizedDescription)" }
        }
    }

    func cancelAddAccount(_ id: ProviderID) {
        addTasks[id]?.cancel()
        addTasks[id] = nil
        mutate(id) { $0.addState = .idle }
    }

    private func cancelAllAddAccounts() {
        for id in providerIDs where state(id).addState != .idle && state(id).addState != .preparing {
            cancelAddAccount(id)
        }
    }


    func openApp(_ id: ProviderID, action: OpenAction) {
        let opened = registry[id].openApp(action)
        mutate(id) { $0.notice = opened ? nil : "\(action.appName) was not found in /Applications." }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.setEnabled(enabled)
            launchAtLoginEnabled = LaunchAtLogin.isEnabled

            if enabled && !launchAtLoginEnabled {
                settingsNotice = "Launch at login needs approval in System Settings > General > Login Items."
            } else if !enabled && launchAtLoginEnabled {
                settingsNotice = "Launch at login could not be disabled."
            } else {
                settingsNotice = nil
            }
        } catch {
            launchAtLoginEnabled = LaunchAtLogin.isEnabled
            settingsNotice = "Launch at login unavailable: \(error.localizedDescription)"
        }
    }

    private func mutate(_ id: ProviderID, _ change: (inout ProviderState) -> Void) {
        change(&states[id, default: ProviderState()])
    }

    private func applyLaunchAtLoginDefaultIfNeeded() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }

        guard !defaults.bool(forKey: Keys.launchDefault) else {
            launchAtLoginEnabled = LaunchAtLogin.isEnabled
            return
        }

        defaults.set(true, forKey: Keys.launchDefault)
        if !LaunchAtLogin.isEnabled {
            try? LaunchAtLogin.setEnabled(true)
        }
        launchAtLoginEnabled = LaunchAtLogin.isEnabled
    }
}

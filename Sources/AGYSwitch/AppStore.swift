import Foundation
import Observation

enum SwitchError: Error, LocalizedError {
    case noProfile(String)
    case verificationFailed(expected: String, actual: String?)

    var errorDescription: String? {
        switch self {
        case .noProfile(let email):
            "No saved profile for \(email)."
        case .verificationFailed(let expected, let actual):
            "The backend reports \(actual ?? "no account") instead of \(expected)."
        }
    }
}

@MainActor
@Observable
final class AppStore {
    enum AddAccountState: Equatable {
        case idle
        case watching(previousEmail: String?)
        case detected(email: String)
    }

    private enum Keys {
        static let compliance = "agySwitch.complianceAcknowledged"
        static let dontAskAgain = "agySwitch.dontAskAgain"
        static let launchDefault = "agySwitch.launchAtLoginDefaultApplied"
    }

    private let tokenStore: TokenStore
    private let backend: BackendController
    private let labels: ProfileLabels
    private let defaults: UserDefaults

    private var addTask: Task<Void, Never>?
    private var switchAttempts: [Date] = []

    private(set) var phase: SwitchPhase = .idle
    private(set) var liveProfile: Profile?
    private(set) var liveSource: TokenSource?
    private(set) var profiles: [Profile] = []
    private(set) var addState: AddAccountState = .idle
    private(set) var launchAtLoginEnabled = false
    private(set) var notice: String?
    private(set) var rateWarning: String?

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
        tokenStore: TokenStore = KeychainTokenStore(),
        backend: BackendController = BackendController(),
        labels: ProfileLabels = ProfileLabels(),
        defaults: UserDefaults = .standard
    ) {
        self.tokenStore = tokenStore
        self.backend = backend
        self.labels = labels
        self.defaults = defaults
        self.complianceAcknowledged = defaults.bool(forKey: Keys.compliance)
        self.storedDontAskAgain = defaults.bool(forKey: Keys.dontAskAgain)
        self.launchAtLoginEnabled = LaunchAtLogin.isEnabled
    }

    func start() {
        applyLaunchAtLoginDefaultIfNeeded()
    }

    var isBusy: Bool { phase.isBusy }

    var statusText: String {
        var text = notice ?? phase.statusText
        if let rateWarning { text += " " + rateWarning }
        return text
    }

    func acknowledgeCompliance() {
        complianceAcknowledged = true
        defaults.set(true, forKey: Keys.compliance)
    }

    func refresh() async {
        launchAtLoginEnabled = LaunchAtLogin.isEnabled

        do {
            let live = try await tokenStore.readLive()
            let liveEmail = live?.bundle.email
            liveSource = live?.source

            liveProfile = liveEmail.map { email in
                Profile(
                    email: email,
                    label: labels.label(for: email),
                    isLive: true,
                    expiry: live?.bundle.expiryDate
                )
            }

            let emails = try await tokenStore.listProfiles()
            profiles = emails.map { email in
                Profile(
                    email: email,
                    label: labels.label(for: email),
                    isLive: email == liveEmail,
                    expiry: email == liveEmail ? live?.bundle.expiryDate : nil
                )
            }

            if notice?.hasPrefix("Could not read accounts") == true {
                notice = nil
            }
        } catch {
            notice = "Could not read accounts: \(error.localizedDescription)"
        }
    }

    func switchTo(email: String) async {
        guard complianceAcknowledged, !isBusy else { return }
        guard email != liveProfile?.email else { return }
        guard profiles.contains(where: { $0.email == email }) else {
            notice = "No saved profile for \(email)."
            return
        }

        if addState != .idle { cancelAddAccount() }
        notice = nil
        phase = reduce(phase, .reset)
        phase = reduce(phase, .beginSwitch)
        recordSwitchAttempt()

        do {
            // Refresh tokens rotate, so the outgoing copy must be re-vaulted first.
            if let outgoing = try await tokenStore.readLive() {
                _ = try await tokenStore.save(outgoing.bundle)
            }
            phase = reduce(phase, .outgoingSaved)

            guard let target = try await tokenStore.loadProfile(email: email) else {
                throw SwitchError.noProfile(email)
            }
            try await tokenStore.writeLive(target)
            phase = reduce(phase, .installed)

            let stopped = await backend.stopAll()
            phase = reduce(phase, .backendsStopped)

            if !stopped.hub.isEmpty {
                var respawned = await backend.waitForRespawn(oldHub: stopped.hub, timeout: 15)
                if !respawned {
                    let launched = backend.openAntigravity()
                    if launched {
                        respawned = await backend.waitForRespawn(oldHub: stopped.hub, timeout: 10)
                    }
                }
            }

            phase = reduce(phase, .restartObserved)

            let live = try? await tokenStore.readLive()
            guard let liveEmail = live?.bundle.email, liveEmail == email else {
                throw SwitchError.verificationFailed(expected: email, actual: live?.bundle.email)
            }

            phase = reduce(phase, .verified(email: email))
            await refresh()
        } catch {
            phase = reduce(phase, .failed(message: error.localizedDescription))
            await refresh()
        }
    }

    func saveCurrent(label: String? = nil) async {
        do {
            guard let live = try await tokenStore.readLive(), let email = live.bundle.email else {
                notice = "Not signed in — nothing to save."
                return
            }
            _ = try await tokenStore.save(live.bundle)
            if let label { labels.setLabel(label, for: email) }
            await refresh()
            notice = "Saved \(email)."
            if case .detected = addState { cancelAddAccount() }
        } catch {
            notice = "Could not save: \(error.localizedDescription)"
        }
    }

    func savePendingAdd(label: String?) async {
        guard case .detected(let email) = addState else { return }

        do {
            guard let live = try await tokenStore.readLive(), live.bundle.email == email else {
                notice = "Sign in with \(email) again to save it."
                return
            }

            _ = try await tokenStore.save(live.bundle)
            if let label { labels.setLabel(label, for: email) }
            await refresh()
            notice = "Saved \(email)."
            cancelAddAccount()
        } catch {
            notice = "Could not save: \(error.localizedDescription)"
        }
    }

    func remove(email: String) async {
        guard !isBusy else { return }
        do {
            try await tokenStore.remove(email: email)
            labels.remove(email: email)
            await refresh()
            notice = "Removed \(email)."
        } catch {
            notice = "Could not remove \(email): \(error.localizedDescription)"
        }
    }

    func beginAddAccount() {
        guard !isBusy else { return }
        addTask?.cancel()

        let baseline = liveProfile?.email
        addState = .watching(previousEmail: baseline)
        notice = nil

        addTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                guard let live = try? await self.tokenStore.readLive(),
                      let email = live.bundle.email,
                      email != baseline
                else { continue }

                self.addState = .detected(email: email)
                self.addTask = nil
                return
            }
        }
    }

    func cancelAddAccount() {
        addTask?.cancel()
        addTask = nil
        addState = .idle
    }

    func openAntigravity() {
        if backend.openAntigravity() {
            notice = nil
        } else {
            notice = "Antigravity.app was not found in /Applications."
        }
    }

    func openAntigravityIDE() {
        if backend.openAntigravityIDE() {
            notice = nil
        } else {
            notice = "Antigravity IDE.app was not found in /Applications."
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.setEnabled(enabled)
            launchAtLoginEnabled = LaunchAtLogin.isEnabled

            if enabled && !launchAtLoginEnabled {
                notice = "Launch at login needs approval in System Settings > General > Login Items."
            } else if !enabled && launchAtLoginEnabled {
                notice = "Launch at login could not be disabled."
            } else {
                notice = nil
            }
        } catch {
            launchAtLoginEnabled = LaunchAtLogin.isEnabled
            notice = "Launch at login unavailable: \(error.localizedDescription)"
        }
    }

    private func recordSwitchAttempt() {
        let now = Date()
        switchAttempts.append(now)
        switchAttempts.removeAll { now.timeIntervalSince($0) > 60 }

        if switchAttempts.count > 3 {
            rateWarning = "More than 3 switches in a minute — Antigravity may stop auto-restarting its backend."
        } else {
            rateWarning = nil
        }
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

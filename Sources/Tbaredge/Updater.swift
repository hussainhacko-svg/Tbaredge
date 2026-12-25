import Foundation
import Observation
import Sparkle

/// Wraps Sparkle's updater so development / unbundled runs stay quiet and
/// Settings can bind to update state cleanly on the main actor.
@MainActor
@Observable
final class Updater {
    /// True only when running from a `.app` bundle with both `SUFeedURL` and
    /// `SUPublicEDKey` configured in Info.plist.
    let isConfigured: Bool
    private(set) var canCheckForUpdates = false
    /// Follows Sparkle's own value, which its permission prompt can change too.
    var automaticallyChecksForUpdates: Bool {
        get { automaticChecks }
        set {
            automaticChecks = newValue
            controller?.updater.automaticallyChecksForUpdates = newValue
        }
    }
    /// Version of an update found in the background and not seen yet; shown
    /// quietly in the menu bar instead of an alert behind other windows.
    private(set) var waitingVersion: String? {
        didSet { if waitingVersion != oldValue { onWaitingUpdateChange?() } }
    }
    @ObservationIgnored var onWaitingUpdateChange: (() -> Void)?

    private var automaticChecks = false
    /// Strong reference: Sparkle keeps its delegate weakly.
    @ObservationIgnored private let reminder = UpdateReminder()
    @ObservationIgnored private var automaticChecksObserver: NSKeyValueObservation?

    @ObservationIgnored private let controller: SPUStandardUpdaterController?
    @ObservationIgnored private var canCheckObserver: NSKeyValueObservation?

    /// Display string like "0.3.0 (3)" from the app bundle, or "dev" when unbundled.
    var versionLabel: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (short, build) {
        case let (s?, b?) where !s.isEmpty && !b.isEmpty: return "\(s) (\(b))"
        case let (s?, _) where !s.isEmpty: return s
        default: return "dev"
        }
    }

    init() {
        let configured = Self.hasFeedAndKey
        self.isConfigured = configured
        if configured {
            let controller = SPUStandardUpdaterController(
                startingUpdater: true,
                updaterDelegate: nil,
                userDriverDelegate: reminder
            )
            self.controller = controller
            self.automaticChecks = controller.updater.automaticallyChecksForUpdates
            self.canCheckForUpdates = controller.updater.canCheckForUpdates
            self.canCheckObserver = controller.updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] _, change in
                guard let value = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.canCheckForUpdates = value
                }
            }
            // Read back on the main actor rather than trusting queued values,
            // so quick on/off clicks can't leave an old one behind.
            self.automaticChecksObserver = controller.updater.observe(\.automaticallyChecksForUpdates) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, let updater = self.controller?.updater else { return }
                    self.automaticChecks = updater.automaticallyChecksForUpdates
                }
            }
            reminder.onChange = { [weak self] in self?.waitingVersion = $0 }
        } else {
            self.controller = nil
        }
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    private static var hasFeedAndKey: Bool {
        guard Bundle.main.bundleURL.pathExtension == "app",
              let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String, !feed.isEmpty,
              let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String, !key.isEmpty
        else { return false }
        return true
    }
}

/// Sparkle's "gentle reminders": right after launch or when the Mac is idle
/// Sparkle shows its alert in front; otherwise the update waits in the menu bar.
@MainActor
private final class UpdateReminder: NSObject, @MainActor SPUStandardUserDriverDelegate {
    /// Called with the waiting version, or nil once the user has seen it.
    var onChange: ((String?) -> Void)?

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                              andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                   state: SPUUserUpdateState) {
        if !handleShowingUpdate { onChange?(update.displayVersionString) }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { onChange?(nil) }

    func standardUserDriverWillFinishUpdateSession() { onChange?(nil) }
}

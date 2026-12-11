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
    var automaticallyChecksForUpdates: Bool {
        didSet { controller?.updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates }
    }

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
                userDriverDelegate: nil
            )
            self.controller = controller
            self.automaticallyChecksForUpdates = controller.updater.automaticallyChecksForUpdates
            self.canCheckForUpdates = controller.updater.canCheckForUpdates
            self.canCheckObserver = controller.updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] _, change in
                guard let value = change.newValue else { return }
                Task { @MainActor [weak self] in
                    self?.canCheckForUpdates = value
                }
            }
        } else {
            self.controller = nil
            self.automaticallyChecksForUpdates = false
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

import AppKit
import TbaredgeCore

/// One app's edge assignment, matched by bundle ID. The name is kept so a
/// rule for an app that has been deleted still reads well in Settings.
struct AppRule: Codable, Identifiable, Equatable {
    var bundleID: String
    var name: String
    var assignment: EdgeAssignment
    /// The custom rule in place before the panel switch turned this app off,
    /// put back when it is switched on again (nil: there was no rule).
    var beforeOff: EdgeAssignment?
    var id: String { bundleID }
}

/// The app in front (never Tbaredge itself).
struct FrontApp: Equatable {
    let bundleID: String
    let name: String
}

/// Saves the per-app rules and the default assignment in UserDefaults as JSON.
enum RuleStore {
    private static let rulesKey = "appRules", defaultKey = "defaultAssignment"

    static func loadRules(_ defaults: UserDefaults) -> [AppRule] {
        guard let data = defaults.data(forKey: rulesKey) else { return [] }
        return (try? JSONDecoder().decode([AppRule].self, from: data)) ?? []
    }

    static func save(_ rules: [AppRule], _ defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(rules), forKey: rulesKey)
    }

    static func loadDefault(_ defaults: UserDefaults) -> EdgeAssignment {
        guard let data = defaults.data(forKey: defaultKey) else { return .standard }
        return (try? JSONDecoder().decode(EdgeAssignment.self, from: data)) ?? .standard
    }

    static func save(_ assignment: EdgeAssignment, _ defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(assignment), forKey: defaultKey)
    }
}

/// App icons for the panel and Settings: the installed app's icon, or a
/// generic one when it is no longer installed. Cached by bundle ID to avoid
/// repeated LaunchServices lookups on SwiftUI view updates.
@MainActor
enum AppIcon {
    private static var cache: [String: NSImage] = [:]

    static func image(for bundleID: String) -> NSImage {
        if let cached = cache[bundleID] { return cached }
        let image: NSImage
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            image = NSWorkspace.shared.icon(for: .application)
        }
        cache[bundleID] = image
        return image
    }
}

extension EdgeAssignment {
    /// Short description for the panel row, e.g. "Both edges on" or "Left edge off".
    var summary: String {
        switch (left, right) {
        case (.off, .off): "Edges off"
        case (.off, _): "Left edge off"
        case (_, .off): "Right edge off"
        case (.brightness, .volume): "Both edges on"
        case (.volume, .brightness): "Both edges on · swapped"
        default: "Both edges on · custom"
        }
    }
}

extension EdgeAction {
    var title: String {
        switch self {
        case .volume: "Volume"
        case .brightness: "Brightness"
        case .off: "Off"
        }
    }
}

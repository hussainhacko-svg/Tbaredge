import AppKit

/// Light trackpad click. Only felt while a finger is on the trackpad, which is
/// always the case during an edge slide.
public enum Haptics {
    public static func tick() {
        DispatchQueue.main.async {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }
}

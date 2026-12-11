import SwiftUI

// Liquid Glass buttons on macOS 26+, bordered buttons before that. Surfaces get
// real window glass from makeGlassView (GlassHost.swift). Everything follows
// the system's light/dark appearance; there is no setting for it.
extension View {
    @ViewBuilder
    func tbGlassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }
}

/// Colours shared by the panel, the indicator and the welcome window.
enum EdgeStyle {
    static let volume = Color(red: 0.04, green: 0.42, blue: 0.86)
    static let brightness = Color(red: 0.91, green: 0.54, blue: 0.05)

    static func volumeSymbol(_ level: Double) -> String {
        level <= 0 ? "speaker.slash.fill" : level < 0.34 ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
    }
}

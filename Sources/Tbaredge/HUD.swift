import AppKit
import Observation
import SwiftUI

/// Small volume/brightness indicator in the top-right corner.
/// The panel is created on first use and never takes focus or clicks.
@MainActor
final class HUDController {
    private var panel: NSPanel?
    private let state = HUDState()

    func show(control: String, level: Double) {
        state.control = control
        state.level = level
        let panel = self.panel ?? makePanel()
        position(panel)
        if panel.alphaValue < 1 || !panel.isVisible {
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                panel.animator().alphaValue = 1
            }
        }
    }

    /// Fades out with an animation (no timer).
    func fadeOut() {
        guard let panel, panel.alphaValue > 0 else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.9
            panel.animator().alphaValue = 0
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 240, height: 44),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.alphaValue = 0
        panel.contentView = NSHostingView(rootView: HUDView(state: state))
        self.panel = panel
        return panel
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.maxX - size.width - 16, y: frame.maxY - size.height - 12))
    }
}

@MainActor
@Observable
final class HUDState {
    var control = "volume"
    var level = 0.0

    var symbol: String {
        if control == "brightness" { return "sun.max.fill" }
        return level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
    }
}

struct HUDView: View {
    let state: HUDState

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: state.symbol)
                .frame(width: 22)
            ProgressView(value: state.level)
                .progressViewStyle(.linear)
            Text("\(Int((state.level * 100).rounded()))%")
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
        .font(.system(size: 13, weight: .semibold))
        .padding(.horizontal, 14)
        .frame(width: 240, height: 44)
        .background(.regularMaterial, in: Capsule())
    }
}

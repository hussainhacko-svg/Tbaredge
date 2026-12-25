import AppKit
import Observation
import SwiftUI
import TbaredgeCore

/// Edge indicator in the macOS (Control Center) slider style: a thick
/// rounded track on real window glass, filled from the bottom with the
/// system's primary colour, icon inside the track. It stays beside the screen
/// edge that matches the trackpad edge (right = volume, left = brightness).
/// Created on first use; never takes clicks or focus; fades with an animation.
@MainActor
final class HUDController {
    private var panel: NSPanel?
    private let state = HUDState()
    /// Whether the indicator should be on screen. Kept separately because the
    /// window's alpha is still 0 when a quick slide ends before the fade-in starts.
    private var isShown = false
    private var isFadingIn = false
    static let size = NSSize(width: 64, height: 232)

    func show(edge: TbaredgeCore.Edge, control: String, level: Double) {
        state.control = control
        state.level = level
        let panel = self.panel ?? makePanel()
        position(panel, edge: edge)
        guard !isShown else { return }
        isShown = true
        panel.orderFrontRegardless()
        guard !isFadingIn else { return }
        isFadingIn = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isFadingIn = false
                if !self.isShown { self.animateOut() }
            }
        }
    }

    /// Fades out; a fade-in still running finishes first, so a quick slide shows briefly.
    func fadeOut() {
        guard isShown else { return }
        isShown = false
        if !isFadingIn { animateOut() }
    }

    private func animateOut() {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 1.0
            panel.animator().alphaValue = 0
        }
    }

    private func makePanel() -> NSPanel {
        let panel = GlassPanel(size: Self.size)
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior.insert(.stationary)
        panel.alphaValue = 0
        let hosting = NSHostingView(rootView: HUDView(state: state))
        panel.contentView = makeGlassView(content: hosting, cornerRadius: Self.size.width / 2)
        self.panel = panel
        return panel
    }

    /// Vertically centred on the screen with the cursor, 14 pt in from the edge.
    private func position(_ panel: NSPanel, edge: TbaredgeCore.Edge) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let frame = screen.visibleFrame
        let x = edge == .right ? frame.maxX - Self.size.width - 14 : frame.minX + 14
        panel.setFrameOrigin(NSPoint(x: x, y: frame.midY - Self.size.height / 2))
    }
}

@MainActor
@Observable
final class HUDState {
    var control = "volume"
    var level = 0.0

    var symbol: String { control == "brightness" ? "sun.max.fill" : EdgeStyle.volumeSymbol(level) }
    var accessibilityLabel: String {
        "\(control == "brightness" ? "Brightness" : "Volume") \(Int((level * 100).rounded())) percent"
    }
}

private struct HUDView: View {
    let state: HUDState
    private let trackWidth: CGFloat = 40
    private let iconZone: CGFloat = 44

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let fill = max(0, min(1, state.level)) * height
            ZStack(alignment: .bottom) {
                // Track and fill, like a Control Center slider.
                Capsule().fill(.primary.opacity(0.14))
                Rectangle()
                    .fill(.primary.opacity(0.92))
                    .frame(height: fill)
                // Icon inside the track; it flips colour when the fill covers it.
                Image(systemName: state.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(fill > iconZone * 0.6 ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                    .frame(height: iconZone)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: trackWidth)
            .clipShape(Capsule())
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 12)
        .frame(width: HUDController.size.width, height: HUDController.size.height)
        .animation(.easeOut(duration: 0.08), value: state.level)
        .accessibilityElement()
        .accessibilityLabel(state.accessibilityLabel)
    }
}

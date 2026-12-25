import AppKit
import SwiftUI

/// Menu-bar brackets icon and the glass panel it opens (design option B).
/// The outside-click monitor exists only while the panel is open.
@MainActor
final class StatusController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let model: AppModel
    private var panel: GlassPanel?
    private var hosting: NSHostingView<PanelView>?
    private var outsideClickMonitor: Any?

    init(model: AppModel) {
        self.model = model
        super.init()
        item.button?.target = self
        item.button?.action = #selector(toggle)
        model.onStateChange = { [weak self] in self?.updateIcon() }
        model.updater.onWaitingUpdateChange = { [weak self] in self?.updateIcon() }
        updateIcon()
    }

    private func updateIcon() {
        item.button?.image = MenuBarSymbol.image(active: model.isActive, updateWaiting: model.updater.waitingVersion != nil)
    }

    @objc private func toggle() {
        if panel?.isVisible == true { close() } else { open() }
    }

    private func open() {
        model.refreshLevels()
        let panel = self.panel ?? makePanel()
        if let hosting {
            hosting.layoutSubtreeIfNeeded()
            panel.setContentSize(hosting.fittingSize)
        }
        position(panel)
        panel.makeKeyAndOrderFront(nil)
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    func close() {
        panel?.orderOut(nil)
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }

    private func makePanel() -> GlassPanel {
        let view = PanelView(model: model, openSettings: { [weak self] in
            self?.close()
            self?.model.openSettings()
        }, showUpdate: { [weak self] in
            self?.close()
            self?.model.updater.checkForUpdates()
        })
        let hosting = NSHostingView(rootView: view)
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        let panel = GlassPanel(size: size)
        panel.level = .popUpMenu
        panel.onCancel = { [weak self] in self?.close() }
        panel.contentView = makeGlassView(content: hosting, cornerRadius: 22)
        self.hosting = hosting
        self.panel = panel
        return panel
    }

    /// Centred under the menu-bar icon, kept on screen.
    private func position(_ panel: NSPanel) {
        guard let button = item.button, let window = button.window else { return }
        let iconFrame = window.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let size = panel.frame.size
        var x = iconFrame.midX - size.width / 2
        x = min(max(x, screen.minX + 8), screen.maxX - size.width - 8)
        panel.setFrameOrigin(NSPoint(x: x, y: iconFrame.minY - size.height - 6))
    }
}

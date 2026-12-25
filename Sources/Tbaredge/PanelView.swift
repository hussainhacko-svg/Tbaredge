import SwiftUI
import TbaredgeCore

/// Menu-bar panel (design option B): on/off switch, a row for the app in
/// front with its own switch (Phase 3 option A), a card per edge with the live
/// level, Pause / Settings, and a one-line summary. It sits on the panel's
/// window glass (StatusController), so cards use light fills, not glass on glass.
struct PanelView: View {
    @Bindable var model: AppModel
    let openSettings: () -> Void
    let showUpdate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tbaredge").font(.headline)
                    Text(model.statusLine).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Enabled", isOn: $model.enabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            if let app = model.frontApp {
                HStack(spacing: 8) {
                    Image(nsImage: AppIcon.image(for: app.bundleID))
                        .resizable()
                        .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("In \(app.name)").font(.callout.weight(.semibold)).lineLimit(1)
                        Text(model.currentAssignment.summary).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Edges in \(app.name)", isOn: $model.isOnInFrontApp)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .labelsHidden()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 10) {
                card(side: "Left edge", model.currentAssignment.left)
                card(side: "Right edge", model.currentAssignment.right)
            }

            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            if let version = model.updater.waitingVersion {
                Button { showUpdate() } label: {
                    Label("Tbaredge \(version) is available…", systemImage: "arrow.down.circle.fill")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Button(model.isPaused ? "Resume" : "Pause 1 hour") { model.togglePause() }
                    .frame(maxWidth: .infinity)
                    .disabled(!model.enabled)
                Button("Settings…", action: openSettings)
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .tbGlassButton()

            Divider()

            HStack {
                Text(model.summaryLine).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private func card(side: String, _ action: EdgeAction) -> EdgeCard {
        switch action {
        case .volume:
            EdgeCard(side: side, title: "Volume", symbol: EdgeStyle.volumeSymbol(model.volumeLevel ?? 0),
                     level: model.volumeLevel, tint: EdgeStyle.volume)
        case .brightness:
            EdgeCard(side: side, title: "Brightness", symbol: "sun.max.fill",
                     level: model.brightnessLevel, tint: EdgeStyle.brightness)
        case .off:
            EdgeCard(side: side, title: "Off", symbol: "nosign", level: nil, tint: .secondary)
        }
    }
}

private struct EdgeCard: View {
    let side: String
    let title: String
    let symbol: String
    let level: Double?
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(side)
                Spacer()
                Text(level.map { "\(Int(($0 * 100).rounded()))%" } ?? (title == "Off" ? "" : "–")).monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Label(title, systemImage: symbol)
                .font(.callout.weight(.semibold))

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(tint).frame(width: geo.size.width * CGFloat(level ?? 0))
                }
            }
            .frame(height: 6)
        }
        .padding(10)
        .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(title == "Off" ? 0.55 : 1)
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

/// Menu-bar panel (design option B): on/off switch, a card per edge with the
/// live level, Pause / Settings, and a one-line summary. It sits on the
/// panel's window glass (StatusController), so cards use light fills, not
/// glass on glass.
struct PanelView: View {
    @Bindable var model: AppModel
    let openSettings: () -> Void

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

            HStack(spacing: 10) {
                EdgeCard(side: "Left edge", title: "Brightness", symbol: "sun.max.fill",
                         level: model.brightnessLevel, tint: EdgeStyle.brightness)
                EdgeCard(side: "Right edge", title: "Volume", symbol: EdgeStyle.volumeSymbol(model.volumeLevel ?? 0),
                         level: model.volumeLevel, tint: EdgeStyle.volume)
            }

            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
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
                Text(level.map { "\(Int(($0 * 100).rounded()))%" } ?? "–").monospacedDigit()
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
        .accessibilityElement(children: .combine)
    }
}

import AppKit
import SwiftUI

/// First-run window. Shown once; "Try it" closes it.
@MainActor
enum WelcomeWindow {
    private static var window: NSWindow?

    static func show(model: AppModel) {
        if let window { window.makeKeyAndOrderFront(nil); NSApp.activate(); return }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 520),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WelcomeView(model: model) { close() })
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    static func close() {
        window?.close()
        window = nil
    }
}

private struct WelcomeView: View {
    @Bindable var model: AppModel
    let done: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Text("Welcome to Tbaredge")
                .font(.title.bold())
            Text("Slide one finger up or down along the edge of your trackpad. No permissions needed.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            HStack(spacing: 20) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Brightness").fontWeight(.semibold).foregroundStyle(EdgeStyle.brightness)
                    Text("left edge").font(.caption).foregroundStyle(.secondary)
                }
                .frame(width: 100, alignment: .trailing)
                TrackpadDrawing()
                    .frame(width: 280, height: 172)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Volume").fontWeight(.semibold).foregroundStyle(EdgeStyle.volume)
                    Text("right edge").font(.caption).foregroundStyle(.secondary)
                }
                .frame(width: 100, alignment: .leading)
            }

            HStack(spacing: 10) {
                Tip(title: "Up = more", detail: "Full height = 0 to 100%")
                Tip(title: "Cursor stays put", detail: "Only while you slide")
                Tip(title: "Typing is safe", detail: "Edges pause after a key")
            }

            if let problem = model.loginProblem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Toggle("Launch at login", isOn: $model.launchAtLogin)
                    .toggleStyle(.checkbox)
                Spacer()
                Button("Try it", action: done)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .tbGlassButton(prominent: true)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 36)
        .padding(.bottom, 24)
        .frame(width: 600)
    }
}

private struct Tip: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).fontWeight(.semibold)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Trackpad with the two edge strips and up/down arrows.
private struct TrackpadDrawing: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.background.secondary)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.separator, lineWidth: 1.5))
            HStack {
                Capsule().fill(EdgeStyle.brightness.opacity(0.85)).frame(width: 11)
                Image(systemName: "arrow.up.and.down").font(.title2.weight(.semibold)).foregroundStyle(EdgeStyle.brightness)
                    .padding(.leading, 14)
                Spacer()
                Image(systemName: "arrow.up.and.down").font(.title2.weight(.semibold)).foregroundStyle(EdgeStyle.volume)
                    .padding(.trailing, 14)
                Capsule().fill(EdgeStyle.volume.opacity(0.85)).frame(width: 11)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 12)
        }
        .accessibilityLabel("Trackpad with the left edge for brightness and the right edge for volume")
    }
}

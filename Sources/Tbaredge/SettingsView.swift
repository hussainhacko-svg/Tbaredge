import SwiftUI
import TbaredgeCore

/// Settings window: a General tab and an Apps tab (per-app rules).
struct SettingsView: View {
    let model: AppModel

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettingsView(model: model) }
            Tab("Apps", systemImage: "square.grid.2x2") { AppsSettingsView(model: model) }
        }
        .frame(width: 520, height: 600)
    }
}

/// Edges, feedback, typing and status.
private struct GeneralSettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section("Edges") {
                LabeledContent {
                    HStack {
                        Slider(value: edgeBinding, in: 2...10, step: 1)
                            .frame(width: 170)
                        Text(String(format: "%d%% · %.1f mm", model.edgePercent, model.edgeMillimetres))
                            .monospacedDigit()
                            .frame(width: 92, alignment: .trailing)
                    }
                } label: {
                    Text("Edge width")
                    Text("How far in from the side a slide may start")
                }

                Picker(selection: $model.sensitivity) {
                    Text("100%").tag(1.0)
                    Text("75%").tag(0.75)
                    Text("50%").tag(0.5)
                } label: {
                    Text("Sensitivity")
                    Text("Change from one full-height slide")
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 400)
            }

            Section("Feedback") {
                Toggle("Haptic clicks", isOn: $model.hapticsEnabled)
                Picker("Click every", selection: $model.clickPercent) {
                    Text("10%").tag(10)
                    Text("20%").tag(20)
                    Text("25%").tag(25)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 400)
                .disabled(!model.hapticsEnabled)
            }

            Section("Typing & general") {
                LabeledContent {
                    HStack {
                        Slider(value: $model.typingPause, in: 0...2, step: 0.1)
                            .frame(width: 170)
                        Text(String(format: "%.1f s", model.typingPause))
                            .monospacedDigit()
                            .frame(width: 92, alignment: .trailing)
                    }
                } label: {
                    Text("Ignore edges after typing")
                    Text("Stops a resting palm from changing the volume")
                }
                Toggle("Launch at login", isOn: $model.launchAtLogin)
                if let problem = model.loginProblem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("Updates") {
                if model.updater.isConfigured {
                    Toggle("Check automatically", isOn: Bindable(model.updater).automaticallyChecksForUpdates)
                }
                LabeledContent {
                    if model.updater.isConfigured {
                        Button("Check for Updates…") { model.updater.checkForUpdates() }
                            .disabled(!model.updater.canCheckForUpdates)
                    } else {
                        Text("Development build")
                            .foregroundStyle(.secondary)
                    }
                } label: {
                    Text("Version \(model.updater.versionLabel)")
                    if !model.updater.isConfigured {
                        Text("Automatic updates are enabled in signed releases")
                    }
                }
            }

            Section {
                LabeledContent("Trackpad", value: model.trackpadStatus)
                LabeledContent("Brightness control", value: model.brightnessAvailable ? "Available" : "Unavailable")
            } header: {
                Text("Status")
            }
        }
        .formStyle(.grouped)
    }

    private var edgeBinding: Binding<Double> {
        Binding(get: { Double(model.edgePercent) }, set: { model.edgePercent = Int($0.rounded()) })
    }
}

/// Standard Settings window (macOS keeps window backgrounds solid; its
/// controls get the system's Liquid Glass styling).
@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show(model: AppModel) {
        model.refreshStatus()   // every time: the window is kept after closing
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 600),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Tbaredge Settings"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(model: model))
            window.center()
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }
}

import AppKit
import SwiftUI
import TbaredgeCore
import UniformTypeIdentifiers

/// Settings › Apps (Phase 3 option A): one row per app with a menu for each
/// edge, an "All other apps" row for the default, and + / − below the list.
struct AppsSettingsView: View {
    @Bindable var model: AppModel
    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What each edge does in an app. Apps not listed use the default.")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Text("App").frame(maxWidth: .infinity, alignment: .leading)
                Text("Left edge").frame(width: 130, alignment: .leading)
                Text("Right edge").frame(width: 130, alignment: .leading)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)

            List(selection: $selection) {
                RuleRow(icon: NSWorkspace.shared.icon(for: .application), name: "All other apps", note: "default",
                        assignment: $model.defaultAssignment, brightnessAvailable: model.brightnessAvailable)
                    .selectionDisabled()
                ForEach(model.appRules) { rule in
                    RuleRow(icon: AppIcon.image(for: rule.bundleID), name: rule.name, note: note(rule.assignment),
                            assignment: Binding(
                                get: { model.rule(for: rule.bundleID)?.assignment ?? rule.assignment },
                                set: { model.setRule($0, for: rule.bundleID, name: rule.name) }
                            ),
                            brightnessAvailable: model.brightnessAvailable)
                        .tag(rule.bundleID)
                        .contextMenu {
                            Button("Remove") {
                                if selection == rule.bundleID { selection = nil }
                                model.removeRule(rule.bundleID)
                            }
                        }
                }
            }
            .listStyle(.bordered)
            .alternatingRowBackgrounds()

            HStack(spacing: 0) {
                Button { addApps() } label: { Image(systemName: "plus").frame(width: 22, height: 18) }
                    .accessibilityLabel("Add app")
                Button {
                    if let selection { model.removeRule(selection); self.selection = nil }
                } label: { Image(systemName: "minus").frame(width: 22, height: 18) }
                    .accessibilityLabel("Remove app")
                    .disabled(selection == nil)
            }
            .buttonStyle(.bordered)
        }
        .padding(20)
    }

    private func note(_ assignment: EdgeAssignment) -> String {
        if assignment.isOff { return "off" }
        if assignment == EdgeAssignment(left: .volume, right: .brightness) { return "swapped" }
        return ""
    }

    /// App picker in /Applications; new rules start from the default.
    private func addApps() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier else { continue }
            if model.rule(for: id) != nil { selection = id; continue }
            let raw = FileManager.default.displayName(atPath: url.path)
            let name = raw.hasSuffix(".app") ? String(raw.dropLast(4)) : raw
            model.setRule(model.defaultAssignment, for: id, name: name)
            selection = id
        }
    }
}

private struct RuleRow: View {
    let icon: NSImage
    let name: String
    let note: String
    @Binding var assignment: EdgeAssignment
    let brightnessAvailable: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon).resizable().frame(width: 22, height: 22)
            HStack(spacing: 6) {
                Text(name).lineLimit(1)
                if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            picker("Left edge of \(name)", $assignment.left)
            picker("Right edge of \(name)", $assignment.right)
        }
        .padding(.vertical, 3)
    }

    private func picker(_ label: String, _ action: Binding<EdgeAction>) -> some View {
        let options = EdgeAction.allCases.filter {
            $0 != .brightness || brightnessAvailable || action.wrappedValue == .brightness
        }
        return Picker(label, selection: action) {
            ForEach(options, id: \.self) { choice in
                Text(choice.title)
                    .tag(choice)
                    .disabled(choice == .brightness && !brightnessAvailable)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: 130)
    }
}

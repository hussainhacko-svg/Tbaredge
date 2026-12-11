import SwiftUI

struct MenuView: View {
    @Bindable var model: AppModel

    var body: some View {
        Toggle("Enabled", isOn: $model.enabled)

        Picker("Edge width", selection: $model.edgePercent) {
            ForEach(AppModel.edgeChoices, id: \.self) { Text("\($0)%").tag($0) }
        }

        Toggle("Launch at login", isOn: $model.launchAtLogin)

        Divider()

        if let problem = model.problem {
            Text("⚠︎ \(problem)")
        }
        Button("Status…") { model.showStatus() }

        Divider()

        Button("Quit Tbaredge") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

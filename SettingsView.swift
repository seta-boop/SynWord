import SwiftUI

struct SettingsView: View {
    @Binding var isFeatureEnabled: Bool
    @ObservedObject var hotkeyManager: HotkeyManager

    var body: some View {
        Form {
            Toggle("Enable feature", isOn: $isFeatureEnabled)
            Text("Global hotkey: Cmd+Shift+S")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Last captured text: \(hotkeyManager.latestCapturedText)")
                .font(.caption)
                .lineLimit(4)
            Text("Groq result: \(hotkeyManager.latestGroqResult)")
                .font(.caption)
                .lineLimit(6)
            Text("This window appears from the menu bar app settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(width: 380)
    }
}

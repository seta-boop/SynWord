import SwiftUI

struct StatusMenuView: View {
    @Binding var isFeatureEnabled: Bool
    @ObservedObject var hotkeyManager: HotkeyManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SynWord")
                .font(.headline)

            Toggle("Enable feature", isOn: $isFeatureEnabled)

            VStack(alignment: .leading, spacing: 4) {
                Text("Hotkey: Cmd+Shift+S")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(hotkeyManager.latestCapturedText)
                    .font(.caption)
                    .lineLimit(3)
            }

            Divider()

            if hotkeyManager.synonyms.isEmpty {
                Text("Синонимы пока не получены")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(hotkeyManager.synonyms) { item in
                        Button {
                            hotkeyManager.copySynonymToPasteboard(item.word)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.word)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(item.hint)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            Button("Trigger capture now") {
                hotkeyManager.copySelectionAndReadPasteboard()
            }

            Button("Settings...") {
                NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            }

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(14)
        .frame(width: 240)
    }
}

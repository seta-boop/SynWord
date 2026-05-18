import SwiftUI

@main
struct MenuBarOnlyApp: App {
    @State private var isFeatureEnabled = true
    @StateObject private var hotkeyManager = HotkeyManager()

    var body: some Scene {
        MenuBarExtra("QuickToggle", systemImage: "text.bubble") {
            StatusMenuView(
                isFeatureEnabled: $isFeatureEnabled,
                hotkeyManager: hotkeyManager
            )
        }

        Settings {
            SettingsView(
                isFeatureEnabled: $isFeatureEnabled,
                hotkeyManager: hotkeyManager
            )
        }
    }
}

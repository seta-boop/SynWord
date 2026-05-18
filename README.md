# MenuBarOnlyApp (SwiftUI)

Minimal macOS SwiftUI menu bar app (no Dock icon).

## Open and run

1. Open `MenuBarOnlyApp.xcodeproj` in Xcode.
2. Select scheme `MenuBarOnlyApp`.
3. Build and run.

The project is already configured with:
- `Info.plist` containing `LSUIElement = YES` (no Dock icon)
- SwiftUI menu bar entry via `MenuBarExtra`
- shared scheme `MenuBarOnlyApp`

## API keys

Groq requests read `GROQ_API_KEY` from the process environment. In Xcode, set it under **Product → Scheme → Edit Scheme → Run → Environment Variables** (do not commit keys to the repository).

## Behavior

- App appears only in the menu bar.
- No Dock icon.
- Global hotkey `Cmd+Shift+S` sends `Cmd+C`, waits briefly, then reads text from `NSPasteboard`.
- Menu contains:
  - feature toggle
  - last captured pasteboard text
  - settings window
  - quit action

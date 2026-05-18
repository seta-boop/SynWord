import AppKit
import ApplicationServices
import Carbon
import Foundation
import UserNotifications

final class HotkeyManager: ObservableObject {
    @Published var latestCapturedText = "No captured text yet"
    @Published var latestGroqResult = "No Groq response yet"
    @Published var synonyms: [SynonymItem] = []

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private let hotKeyID = EventHotKeyID(signature: OSType(0x4D424152), id: 1) // "MBAR"
    private let synonymsPrompt = "Подбери 6 синонимов к слову или фразе которую я дам. Верни только JSON массив объектов с полями word и hint где hint это одно предложение чем этот синоним отличается. Без лишнего текста."
    private var didRequestNotificationPermission = false

    init() {
        registerGlobalHotkey()
    }

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    private func registerGlobalHotkey() {
        var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return noErr }

                var pressedHotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &pressedHotKeyID
                )

                guard status == noErr, pressedHotKeyID.id == 1 else { return noErr }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                manager.copySelectionAndReadPasteboard()
                return noErr
            },
            1,
            &eventSpec,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )

        RegisterEventHotKey(
            UInt32(kVK_ANSI_S),
            UInt32(cmdKey | shiftKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func copySelectionAndReadPasteboard() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [promptKey: true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options) else {
            latestCapturedText = "Grant Accessibility permission for hotkey automation"
            return
        }

        guard
            let source = CGEventSource(stateID: .hidSystemState),
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: false)
        else {
            latestCapturedText = "Failed to synthesize Cmd+C"
            return
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            let text = NSPasteboard.general.string(forType: .string) ?? ""
            guard let self else { return }
            self.latestCapturedText = text.isEmpty ? "Pasteboard is empty or non-text" : text
            guard !text.isEmpty else {
                self.latestGroqResult = "Skipped API request: pasteboard text is empty"
                return
            }

            Task {
                await self.sendTextToGroq(text)
            }
        }
    }

    @MainActor
    private func sendTextToGroq(_ inputText: String) async {
        latestGroqResult = "Request in progress..."
        synonyms = []
        let apiKey = ProcessInfo.processInfo.environment["GROQ_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !apiKey.isEmpty else {
            latestGroqResult = "Missing GROQ_API_KEY environment variable"
            return
        }

        guard let url = URL(string: "https://api.groq.com/openai/v1/chat/completions") else {
            latestGroqResult = "Invalid Groq URL"
            return
        }

        let userPrompt = """
        \(synonymsPrompt)

        Текст пользователя:
        \(inputText)
        """

        let requestBody = GroqChatRequest(
            model: "llama-3.3-70b-versatile",
            messages: [GroqMessage(role: "user", content: userPrompt)]
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        do {
            request.httpBody = try JSONEncoder().encode(requestBody)
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                latestGroqResult = "Unexpected response type"
                return
            }

            guard (200...299).contains(httpResponse.statusCode) else {
                let errorText = String(data: data, encoding: .utf8) ?? "Unknown API error"
                latestGroqResult = "Groq API error \(httpResponse.statusCode): \(errorText)"
                return
            }

            let decoded = try JSONDecoder().decode(GroqChatResponse.self, from: data)
            let textBlocks = decoded.choices
                .compactMap { $0.message.content }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            latestGroqResult = textBlocks.isEmpty ? "Groq returned empty text content" : textBlocks
            synonyms = parseSynonyms(from: textBlocks)
        } catch {
            latestGroqResult = "Request failed: \(error.localizedDescription)"
        }
    }

    func copySynonymToPasteboard(_ word: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(word, forType: .string)
        showCopiedNotification()
    }

    private func parseSynonyms(from rawText: String) -> [SynonymItem] {
        guard !rawText.isEmpty else { return [] }

        let directDecoded = decodeSynonymsJSON(rawText)
        if !directDecoded.isEmpty {
            return directDecoded
        }

        guard
            let arrayStart = rawText.firstIndex(of: "["),
            let arrayEnd = rawText.lastIndex(of: "]"),
            arrayStart <= arrayEnd
        else {
            return []
        }

        let jsonSlice = String(rawText[arrayStart...arrayEnd])
        return decodeSynonymsJSON(jsonSlice)
    }

    private func decodeSynonymsJSON(_ jsonString: String) -> [SynonymItem] {
        guard let data = jsonString.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([SynonymItem].self, from: data)) ?? []
    }

    private func showCopiedNotification() {
        let center = UNUserNotificationCenter.current()

        let postNotification = {
            let content = UNMutableNotificationContent()
            content.title = "Скопировано"
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            )
            center.add(request)
        }

        if didRequestNotificationPermission {
            postNotification()
            return
        }

        didRequestNotificationPermission = true
        DispatchQueue.main.async {
            center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                guard granted else { return }
                postNotification()
            }
        }
    }
}

private struct GroqChatRequest: Encodable {
    let model: String
    let messages: [GroqMessage]
}

private struct GroqMessage: Codable {
    let role: String
    let content: String
}

private struct GroqChatResponse: Decodable {
    let choices: [GroqChoice]
}

private struct GroqChoice: Decodable {
    let message: GroqMessage
}

struct SynonymItem: Decodable, Identifiable {
    let word: String
    let hint: String
    var id: String { word + "|" + hint }
}

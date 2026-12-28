import Foundation
import FoundationModels
import AppIntents

@Generable
struct MerchantResult {
    @Guide(description: "가맹점의 주된 업종", .anyOf(Finance.merchantCategories))
    var category: String
}

enum OnDevice {
    static var available: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }
    static func classify(_ name: String) async -> String? {
        guard available, UserDefaults.standard.object(forKey:"useAI") as? Bool != false else { return nil }
        guard let url = Bundle.main.url(forResource: "MerchantPrompt", withExtension: "txt"),
              let rules = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let allowed = Finance.merchantCategories
        let session = LanguageModelSession(instructions: rules + "\n허용 목록: " + allowed.joined(separator: ", "))
        guard let result = try? await session.respond(to:"가맹점 \(String(name.prefix(100)))", generating:MerchantResult.self),
              allowed.contains(result.content.category) else { return nil }
        return result.content.category
    }
}

struct ReceiveNotification: AppIntent {
    static var title: LocalizedStringResource = "shortcut.title"
    static var openAppWhenRun: Bool = false
    @Parameter(title:"inbox.raw") var message: String
    @Parameter(title:"shortcut.event") var event: String?
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        var id = UUID()
        if let event, !event.isEmpty {
            guard let parsed = UUID(uuidString:event) else { return .result(value:String(localized: "shortcut.invalidUUID")) }
            id = parsed
        }
        let db = try Database.shared.get()
        let status = try await db.receive(message, id:id)
        return .result(value:status)
    }
}
struct LedgerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent:ReceiveNotification(), phrases:["\(.applicationName)에 거래 등록"], shortTitle:"editor.new", systemImageName:"plus.circle")
    }
}

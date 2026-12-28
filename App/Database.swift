import SwiftData
import Foundation

@Model final class Record {
    @Attribute(.unique) var key: UUID
    var merchant = ""
    var amount: Decimal = 0
    var currency = "KRW"
    var date: Date
    var category = "미분류"
    var type = ""
    var raw: String?
    var received: Date
    init(id: UUID = UUID(), raw: String? = nil, now: Date = Date()) {
        key = id
        self.raw = raw
        received = now
        date = now
    }
    var entry: Entry? {
        guard let kind = Entry.Kind(rawValue:type) else { return nil }
        var e = Entry(merchant:merchant, amount:amount, currency:currency, date:date, category:category, kind:kind)
        e.id = key
        return e
    }
    func apply(_ row: Entry) {
        merchant = row.merchant
        amount = row.amount
        currency = row.currency
        date = row.date
        category = row.category
        type = row.kind.rawValue
    }
}
@Model final class ImportMarker {
    @Attribute(.unique) var name: String
    init() { name = "ledger.json" }
}

@MainActor final class Database {
    static let shared = Result { try Database() }
    let container: ModelContainer
    var context: ModelContext { container.mainContext }
    var processing = Set<UUID>()
    init(memory: Bool = false, legacy: URL? = nil) throws {
        container = try ModelContainer(for: Record.self, ImportMarker.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: memory))
        context.autosaveEnabled = false
        if !memory || legacy != nil {
            try migrate(legacy ?? URL.applicationSupportDirectory.appending(path:"ledger.json"))
        }
    }
    func migrate(_ url: URL) throws {
        guard try context.fetchCount(FetchDescriptor<ImportMarker>()) == 0 else { return }
        let data: Data
        do { data = try Data(contentsOf:url) }
        catch CocoaError.fileReadNoSuchFile { return }
        let rows = try JSONDecoder().decode([Entry].self,from:data)
        var ids = Set(try context.fetch(FetchDescriptor<Record>()).map(\.key))
        for e in rows where ids.insert(e.id).inserted {
            let r = Record(id:e.id)
            r.apply(e)
            context.insert(r)
        }
        context.insert(ImportMarker())
        try save()
    }
    func save() throws {
        do { try context.save() }
        catch { context.rollback(); throw error }
    }
    func record(_ id: UUID) throws -> Record? {
        try context.fetch(FetchDescriptor<Record>(predicate:#Predicate { $0.key == id })).first
    }
    func receive(_ raw: String, id: UUID = UUID(), now: Date = Date()) async throws -> String {
        guard !Finance.ignore(raw), !raw.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return String(localized: "status.excluded") }
        guard try record(id) == nil else { return String(localized: "status.duplicate") }
        let r = Record(id:id, raw:raw, now:now)
        context.insert(r)
        try save()
        return try await retry(r)
    }
    func analyze(_ raw: String, at received: Date) async -> Entry? {
        guard var entry = Finance.parse(raw, at: received), Ledger.valid(entry) else { return nil }
        if Finance.canClassify(entry), let category = await OnDevice.classify(entry.merchant) {
            entry.category = category
        }
        return entry
    }

    func retry(_ r: Record) async throws -> String {
        let id = r.key
        guard let raw = r.raw, r.type.isEmpty, processing.insert(id).inserted else { return String(localized: "status.processing") }
        defer { processing.remove(id) }
        guard let entry = await analyze(raw, at: r.received) else { return String(localized: "status.review") }
        guard let current = try record(id), current.type.isEmpty, current.raw == raw else { return String(localized: "status.changed") }
        current.apply(entry)
        try save()
        return entry.category == "미분류" ? String(localized: "status.needsCategory") : String(localized: "status.saved")
    }
}

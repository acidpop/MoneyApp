import SwiftUI
import SwiftData

struct Editor: View {
    let db: Database
    let item: Record?
    @State private var row: Entry
    @State private var amount: String
    @State private var message = ""
    @State private var confirm = false
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss
    init(db:Database,draft:Draft) {
        self.db = db
        item = draft.item
        _row = State(initialValue:draft.row)
        _amount = State(initialValue:draft.row.amount > 0 ? NSDecimalNumber(decimal:draft.row.amount).stringValue : "")
    }
    var body: some View {
        NavigationStack {
            Form {
                if let item, let raw = item.raw {
                    Section(String(localized: "inbox.raw")) {
                        Text(raw).font(.callout).textSelection(.enabled)
                        if item.type.isEmpty {
                            Button(String(localized: "inbox.retry")) {
                                busy = true
                                Task {
                                    defer { busy = false }
                                    do {
                                        message = try await db.retry(item)
                                        if item.entry != nil { dismiss() }
                                    } catch { message = error.localizedDescription }
                                }
                            }
                        } else {
                            Button(String(localized: "inbox.reclassify")) {
                                busy = true
                                Task { @MainActor in
                                    defer { busy = false }
                                    guard let next = await db.analyze(raw, at: item.received),
                                          next.category != "미분류" else {
                                        message = String(localized: "inbox.noSuggestion")
                                        return
                                    }
                                    row.merchant = next.merchant
                                    row.category = next.category
                                    row.kind = next.kind
                                    message = String(localized: "inbox.previewSuggestion")
                                }
                            }
                            Button(String(localized: "inbox.deleteRaw"),role:.destructive) {
                                item.raw = nil
                                commit()
                            }
                        }
                    }
                }
                TextField(String(localized: "editor.merchant"),text:$row.merchant)
                Picker(String(localized: "editor.kind"),selection:$row.kind) {
                    ForEach(Entry.Kind.allCases,id:\.self) { Text($0.displayName).tag($0) }
                }
                Picker(String(localized: "currency.title"),selection:$row.currency) {
                    Text(String(localized: "currency.krw")).tag("KRW")
                    Text(String(localized: "currency.usd")).tag("USD")
                }.pickerStyle(.segmented)
                TextField(String(localized: "editor.amount"),text:$amount).keyboardType(.decimalPad)
                if !amount.isEmpty && Finance.number(amount,row.currency) == nil {
                    Text(row.currency == "USD" ? String(localized: "editor.usdHint") : String(localized: "editor.krwHint")).foregroundStyle(.orange)
                }
                DatePicker(String(localized: "editor.date"),selection:$row.date)
                HStack {
                    TextField(String(localized: "editor.category"),text:$row.category)
                    Menu(String(localized: "editor.select")) {
                        ForEach(Finance.categories,id:\.self) { name in Button(name) { row.category = name } }
                    }
                }
                if !message.isEmpty { Text(message).foregroundStyle(.orange) }
                if let item {
                    Button(item.type.isEmpty ? String(localized: "inbox.delete") : String(localized: "editor.delete"),role:.destructive) { confirm = true }
                        .confirmationDialog(String(localized: "editor.confirmDelete"),isPresented:$confirm,titleVisibility:.visible) {
                            Button(String(localized: "action.delete"),role:.destructive) { db.context.delete(item); commit() }
                        }
                }
            }
            .navigationTitle(item?.entry == nil ? String(localized: "editor.new") : String(localized: "editor.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(String(localized: "action.cancel")) { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(String(localized: "action.save")) {
                        guard let n = Finance.number(amount,row.currency) else { return }
                        row.amount = n
                        row.merchant = row.merchant.trimmingCharacters(in:.whitespacesAndNewlines)
                        if row.category.isEmpty { row.category = "미분류" }
                        let target = item ?? Record(id:row.id)
                        target.apply(row)
                        if item == nil { db.context.insert(target) }
                        commit()
                    }.disabled(Finance.number(amount,row.currency) == nil || row.merchant.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }.disabled(busy)
        }
    }
    private func commit() {
        do { try db.save(); dismiss() } catch { message = error.localizedDescription }
    }
}

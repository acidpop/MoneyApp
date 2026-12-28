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
                    Section("알림 원문") {
                        Text(raw).font(.callout).textSelection(.enabled)
                        if item.type.isEmpty {
                            Button("다시 분석") {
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
                            Button("원문만 삭제",role:.destructive) {
                                item.raw = nil
                                commit()
                            }
                        }
                    }
                }
                TextField("사용처 또는 상대방",text:$row.merchant)
                Picker("종류",selection:$row.kind) {
                    ForEach(Entry.Kind.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
                Picker("통화",selection:$row.currency) {
                    Text("원화").tag("KRW")
                    Text("미국 달러").tag("USD")
                }.pickerStyle(.segmented)
                TextField("금액",text:$amount).keyboardType(.decimalPad)
                if !amount.isEmpty && Finance.number(amount,row.currency) == nil {
                    Text(row.currency == "USD" ? "소수점 둘째 자리까지 입력하세요." : "양의 정수로 입력하세요.").foregroundStyle(.orange)
                }
                DatePicker("거래 일시",selection:$row.date)
                HStack {
                    TextField("카테고리",text:$row.category)
                    Menu("선택") {
                        ForEach(Finance.categories,id:\.self) { name in Button(name) { row.category = name } }
                    }
                }
                if !message.isEmpty { Text(message).foregroundStyle(.orange) }
                if let item {
                    Button(item.type.isEmpty ? "알림 삭제" : "거래 삭제",role:.destructive) { confirm = true }
                        .confirmationDialog("연결된 원문과 거래를 삭제할까요?",isPresented:$confirm,titleVisibility:.visible) {
                            Button("삭제",role:.destructive) { db.context.delete(item); commit() }
                        }
                }
            }
            .navigationTitle(item?.entry == nil ? "거래 등록" : "거래 수정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("저장") {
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

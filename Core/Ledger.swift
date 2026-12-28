import Foundation

public struct Entry: Codable, Identifiable, Equatable {
    public var id = UUID()
    public var merchant: String
    public var amount: Decimal
    public var currency: String
    public var date: Date
    public var category: String
    public var kind: Kind
    public enum Kind: String, Codable, CaseIterable { case expense = "지출", income = "수입", refund = "환불", pendingIn = "입금", pendingOut = "출금", transfer = "이체" }
    public init(merchant: String, amount: Decimal, currency: String = "KRW", date: Date = Date(), category: String = "미분류", kind: Kind = .expense) {
        self.merchant = merchant; self.amount = amount; self.currency = currency; self.date = date; self.category = category; self.kind = kind
    }
    public var spending: Decimal { kind == .expense ? amount : kind == .refund ? -amount : 0 }
}
public enum Ledger {
    public static func total(_ entries: [Entry], currency: String) -> Decimal {
        entries.filter { $0.currency == currency }.reduce(0) { $0 + $1.spending }
    }
    public static func month(_ entries: [Entry], date: Date, calendar: Calendar = .current) -> [Entry] {
        entries.filter { calendar.isDate($0.date, equalTo: date, toGranularity: .month) }
    }
    public static func valid(_ entry: Entry) -> Bool {
        !entry.merchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && entry.amount > 0 && ["KRW", "USD"].contains(entry.currency)
    }
}

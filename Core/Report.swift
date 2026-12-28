import Foundation

struct Spending {
    struct Point: Identifiable {
        let id: Date
        let value: Decimal
    }
    let rows: [Entry]
    let days: [Point]
    let total: Decimal
    let income: Decimal
    let groups: [(name:String,amount:Decimal)]
    init(_ entries:[Entry], unit:String, date:Date, weekly:Bool) {
        let c = Finance.calendar
        let span = c.dateInterval(of: weekly ? .weekOfYear : .month, for:date)!
        let filtered = entries.filter { $0.currency == unit && $0.date >= span.start && $0.date < span.end }
        rows = filtered
        total = Ledger.total(filtered,currency:unit)
        income = filtered.filter { $0.kind == .income }.reduce(Decimal.zero) { $0 + $1.amount }
        let expenses = filtered.filter { $0.spending != 0 }
        let byDay = Dictionary(grouping:expenses) { c.startOfDay(for:$0.date) }
        let count = c.dateComponents([.day],from:span.start,to:span.end).day ?? 0
        days = (0..<count).compactMap { index in
            guard let d = c.date(byAdding:.day,value:index,to:span.start) else { return nil }
            return Point(id:d,value:Ledger.total(byDay[d] ?? [],currency:unit))
        }
        groups = Dictionary(grouping:expenses,by:\.category).map {
            (name:$0.key,amount:Ledger.total($0.value,currency:unit))
        }.sorted { $0.amount == $1.amount ? $0.name < $1.name : $0.amount > $1.amount }
    }
}

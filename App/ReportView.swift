import SwiftUI
import Charts

struct Period: View {
    @Binding var date: Date
    var weekly = false
    private var label: String {
        if weekly, let span = Finance.calendar.dateInterval(of:.weekOfYear,for:date) {
            return span.start.formatted(.dateTime.month().day()) + " – " + span.end.addingTimeInterval(-1).formatted(.dateTime.month().day())
        }
        return date.formatted(.dateTime.year().month(.wide))
    }
    var body: some View {
        HStack {
            arrow(-1)
            Spacer()
            Button(label) { date = Date() }.font(.headline).foregroundStyle(.primary)
            Spacer()
            arrow(1)
        }
    }
    func arrow(_ n:Int) -> some View {
        Button {
            let cal = Finance.calendar
            date = cal.date(byAdding:weekly ? .weekOfYear : .month,value:n,to:date) ?? date
        } label: { Image(systemName:n < 0 ? "chevron.left" : "chevron.right").frame(width:32,height:32) }
        .buttonStyle(.bordered).buttonBorderShape(.circle).accessibilityLabel(n < 0 ? String(localized: "period.previous") : String(localized: "period.next"))
    }
}

struct Report: View {
    let rows: [Entry]
    @State private var date = Date()
    @State private var weekly = false
    @State private var unit = "KRW"
    private let colors: [Color] = [.teal,.indigo,.orange,.pink,.blue,.purple]
    @Environment(\.horizontalSizeClass) private var size
    private var spendingTitle: String {
        let calendar = Finance.calendar
        let now = Date()
        if weekly {
            let current = calendar.dateInterval(of: .weekOfYear, for: now)
            return current.map { date >= $0.start && date < $0.end } == true
                ? String(localized: "dashboard.week.current") : String(localized: "dashboard.week.other")
        }
        if calendar.isDate(date, equalTo: now, toGranularity: .month) {
            return String(localized: "dashboard.month.current")
        }
        let month = date.formatted(.dateTime.month(.wide))
        return String.localizedStringWithFormat(String(localized: "dashboard.month.other"), month)
    }
    var body: some View {
        let report = Spending(rows,unit:unit,date:date,weekly:weekly)
        ScrollView {
            VStack(spacing:16) {
                HStack {
                    Picker(String(localized: "period.title"),selection:$weekly) {
                        Text(String(localized: "period.month")).tag(false)
                        Text(String(localized: "period.week")).tag(true)
                    }.pickerStyle(.segmented).frame(maxWidth:180)
                    Spacer()
                    Picker(String(localized: "currency.title"),selection:$unit) {
                        Text("KRW").tag("KRW")
                        Text("USD").tag("USD")
                    }.pickerStyle(.segmented).frame(maxWidth:145)
                }
                Period(date:$date,weekly:weekly)
                VStack(alignment:.leading,spacing:10) {
                    Label(spendingTitle,systemImage:"wallet.bifold")
                    Text(price(report.total,unit)).font(.largeTitle.bold()).minimumScaleFactor(0.6).lineLimit(1)
                        .contentTransition(.numericText())
                    Divider().overlay(.white.opacity(0.3))
                    HStack { Text(String(localized: "kind.income")); Spacer(); Text(price(report.income,unit)).bold() }
                }.monospacedDigit().padding(22).foregroundStyle(.white)
                    .background(LinearGradient(colors:[Color(red:0.07,green:0.23,blue:0.28),Color(red:0.05,green:0.43,blue:0.42)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:24))
                if report.groups.isEmpty {
                    ContentUnavailableView(String(localized: "dashboard.empty"),systemImage:"chart.bar",description:Text(String(localized: "dashboard.emptyHint")))
                } else {
                    let layout = size == .regular ? AnyLayout(HStackLayout(alignment:.top,spacing:16)) : AnyLayout(VStackLayout(spacing:16))
                    layout {
                        GroupBox {
                            Chart(report.days) { p in
                                BarMark(x:.value(String(localized: "chart.date"),p.id,unit:.day), y:.value(String(localized: "kind.expense"),NSDecimalNumber(decimal:p.value).doubleValue))
                                    .foregroundStyle(p.value < 0 ? Color.orange.gradient : Color.teal.gradient)
                                    .cornerRadius(4)
                            }.chartXAxis { AxisMarks(values:.stride(by:.day,count:weekly ? 1 : 5)) { AxisValueLabel(format:.dateTime.day()) } }
                                .frame(height:190).padding(.top,16)
                        } label: { Text(String(localized: "chart.daily")) }.frame(maxWidth:.infinity)
                        GroupBox {
                            ForEach(report.groups.indices,id:\.self) { i in
                                let g = report.groups[i]
                                HStack {
                                    Circle().fill(colors[i % colors.count]).frame(width:9,height:9)
                                    Text(g.name).lineLimit(1)
                                    Spacer()
                                    Text(price(g.amount,unit)).monospacedDigit().bold()
                                }.font(.subheadline).padding(.top,10)
                            }
                        } label: { Text(String(localized: "chart.categories")) }.frame(maxWidth:.infinity)
                    }
                }
            }.padding().frame(maxWidth:1000)
        }.background(Color(uiColor:.systemGroupedBackground))
    }
}

struct MonthView: View {
    let rows:[Entry]
    let limit:Int
    @State private var date = Date()
    private let cal = Finance.calendar
    var body: some View {
        let month = Ledger.month(rows,date:date,calendar:cal)
        let days = Dictionary(grouping:month) { cal.component(.day,from:$0.date) }
        let start = cal.dateInterval(of:.month,for:date)!.start
        let offset = cal.component(.weekday,from:start) - 1
        let count = cal.range(of:.day,in:.month,for:start)!.count
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Period(date:$date)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:3,alignment:.top),count:7),spacing:6) {
                    ForEach(0..<7, id:\.self) { day in
                        Text(Calendar.current.shortStandaloneWeekdaySymbols[day]).font(.caption.bold()).foregroundStyle(day == 0 ? Color.red : Color.secondary)
                    }
                    ForEach(0..<(offset+count),id:\.self) { i in
                        if i < offset { Color.clear.frame(height:1) }
                        else {
                            let n = i-offset+1
                            let entries = (days[n] ?? []).filter { $0.spending != 0 }
                            Button { date = cal.date(byAdding:.day,value:n-1,to:start) ?? date } label: {
                                cell(n,entries)
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Divider()
                Text(date.formatted(.dateTime.month().day().weekday())).font(.headline)
                let selected = days[cal.component(.day,from:date)] ?? []
                if selected.isEmpty { Text(String(localized: "transactions.empty")).foregroundStyle(.secondary) }
                ForEach(selected) { row in TransactionLine(row:row) }
            }.padding(.horizontal,10).frame(maxWidth:1000)
        }
    }
    private func cell(_ day:Int,_ entries:[Entry]) -> some View {
        let visible = limit == 0 ? entries.count : min(limit,entries.count)
        return VStack(spacing:3) {
            Text("\(day)").font(.caption.bold()).frame(height:23).frame(maxWidth:.infinity)
                .background(day == cal.component(.day,from:date) ? Color.teal.opacity(0.23) : Color.clear,in:Capsule())
            ForEach(entries.prefix(visible)) { e in
                VStack(alignment:.leading,spacing:2) {
                    Text(e.merchant).lineLimit(1)
                    Text(price(e.spending,e.currency)).lineLimit(1).minimumScaleFactor(0.6).bold()
                }.font(.caption2).padding(.vertical,4).padding(.leading,4).frame(maxWidth:.infinity,alignment:.leading)
                    .background(.teal.opacity(0.08)).overlay(alignment:.leading) { Capsule().fill(e.spending < 0 ? Color.orange : Color.teal).frame(width:2) }
            }
            if visible < entries.count { Text("+\(entries.count-visible)").font(.caption2) }
        }.frame(maxWidth:.infinity,minHeight:54,alignment:.top).contentShape(Rectangle())
    }
}

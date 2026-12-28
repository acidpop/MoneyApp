import SwiftUI
import Combine
import Charts

@main struct MoneyApp: App {
    var body: some Scene { WindowGroup { RootView() } }
}

private enum PreviewMode {
    static var screen: String? {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--preview-screen"), i + 1 < args.count {
            return args[i + 1]
        }
        #endif
        return nil
    }
}

@MainActor final class Store: ObservableObject {
    @Published private(set) var rows: [Entry] = []
    @Published var error: String?
    private let url = URL.applicationSupportDirectory.appending(path: "ledger.json")
    private var readable = true
    init() {
        if PreviewMode.screen != nil {
            let cal = Calendar.current
            let start = cal.dateInterval(of: .month, for: Date())?.start ?? Date()
            rows = [("이디야커피", 4500, "카페"), ("편의점", 8200, "편의점"), ("마트", 58300, "쇼핑"), ("점심 식사", 12500, "식비"), ("충전소", 18000, "교통")].enumerated().map { i, item in
                Entry(merchant: item.0, amount: Decimal(item.1), date: cal.date(byAdding: .day, value: i, to: start) ?? start, category: item.2)
            }
            return
        }
        do { rows = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: url)) }
        catch let e as NSError where e.domain == NSCocoaErrorDomain && e.code == NSFileReadNoSuchFileError { }
        catch { readable = false; self.error = "저장 데이터 읽기 실패: \(error.localizedDescription)" }
    }
    func save(_ next: [Entry]) -> Bool {
        if PreviewMode.screen != nil { rows = next; return true }
        guard readable else { error = "기존 데이터 보호를 위해 저장을 중단했습니다."; return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            rows = next; return true
        } catch { self.error = error.localizedDescription; return false }
    }
}
struct RootView: View {
    @StateObject private var store = Store()
    @State private var add = false
    @State private var selectedTab = 0
    @State private var currency = "KRW"
    @State private var month = Date()
    @AppStorage("theme") private var theme = "system"
    var monthly: [Entry] { Ledger.month(store.rows, date: month) }
    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack {
                            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                            Spacer(); Text(month.formatted(.dateTime.year().month())).font(.headline); Spacer()
                            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                        }
                        Picker("통화", selection: $currency) { Text("원화").tag("KRW"); Text("달러").tag("USD") }.pickerStyle(.segmented)
                        VStack(alignment: .leading) {
                            Text("월간 순지출").foregroundStyle(.secondary)
                            Text(Ledger.total(monthly, currency: currency).formatted(.currency(code: currency))).font(.largeTitle.bold())
                        }
                        Text("날짜별 소비 흐름").font(.headline)
                        Chart(daily, id: \.day) { item in
                            BarMark(x: .value("날짜", item.day, unit: .day), y: .value("순지출", NSDecimalNumber(decimal: item.value).doubleValue)).cornerRadius(4).foregroundStyle(Color.teal.gradient)
                        }.frame(height: 220)
                        Text("어디에 사용했을까요?").font(.headline)
                        ForEach(categories, id: \.name) { item in
                            HStack { Text(item.name); Spacer(); Text(item.value.formatted(.currency(code: currency))) }
                        }
                    }.padding()
                }.navigationTitle("어따씀").toolbar { Button { add = true } label: { Image(systemName: "plus.circle.fill") } }
            }.tabItem { Label("대시보드", systemImage: "chart.bar.xaxis") }.tag(0)
            NavigationStack {
                List {
                    ForEach(store.rows.sorted { $0.date > $1.date }) { row in
                        HStack { VStack(alignment: .leading) { Text(row.merchant); Text("\(row.category) · \(row.date.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary) }; Spacer(); VStack(alignment: .trailing) { Text(row.amount.formatted(.currency(code: row.currency))); Text(row.kind.rawValue).font(.caption) } }
                    }.onDelete { offsets in
                        let sorted = store.rows.sorted { $0.date > $1.date }; let ids = Set(offsets.map { sorted[$0].id }); _ = store.save(store.rows.filter { !ids.contains($0.id) })
                    }
                }.navigationTitle("거래 내역").toolbar { Button { add = true } label: { Image(systemName: "plus") } }
            }.tabItem { Label("거래", systemImage: "list.bullet.rectangle") }.tag(1)
            NavigationStack { Form { Picker("테마", selection: $theme) { Text("시스템").tag("system"); Text("라이트").tag("light"); Text("다크").tag("dark") }; Text("로컬 개발용 MVP · 서버 미사용") } .navigationTitle("설정") }.tabItem { Label("설정", systemImage: "gearshape") }.tag(2)
        }.preferredColorScheme(PreviewMode.screen == "dark" ? .dark : PreviewMode.screen != nil ? .light : theme == "light" ? .light : theme == "dark" ? .dark : nil)
        .onAppear {
            switch PreviewMode.screen {
            case "transactions": selectedTab = 1
            case "settings": selectedTab = 2
            case "add": selectedTab = 0; add = true
            default: break
            }
        }
        .sheet(isPresented: $add) { AddView(store: store) }
        .alert("저장 오류", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) { Button("확인") { store.error = nil } } message: { Text(store.error ?? "") }
    }
    func shift(_ n: Int) { month = Calendar.current.date(byAdding: .month, value: n, to: month) ?? month }
    struct Day { let day: Date; let value: Decimal }
    var daily: [Day] {
        let cal = Calendar.current
        guard let interval = cal.dateInterval(of: .month, for: month), let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        return range.compactMap { n in cal.date(byAdding: .day, value: n-1, to: interval.start).map { day in Day(day: day, value: Ledger.total(monthly.filter { cal.isDate($0.date, inSameDayAs: day) }, currency: currency)) } }
    }
    struct Category { let name: String; let value: Decimal }
    var categories: [Category] { Dictionary(grouping: monthly.filter { $0.currency == currency && $0.kind != .income }, by: \.category).map { Category(name: $0.key, value: Ledger.total($0.value, currency: currency)) }.sorted { $0.value > $1.value } }
}
struct AddView: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var merchant = ""
    @State private var amount = ""
    @State private var currency = "KRW"
    @State private var category = "미분류"
    @State private var kind = Entry.Kind.expense
    @State private var date = Date()
    var entry: Entry { Entry(merchant: merchant, amount: Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) ?? 0, currency: currency, date: date, category: category, kind: kind) }
    var body: some View {
        NavigationStack { Form {
            TextField("사용처", text: $merchant)
            TextField("금액 (예: 9.27)", text: $amount).keyboardType(.decimalPad)
            Picker("통화", selection: $currency) { Text("KRW").tag("KRW"); Text("USD").tag("USD") }
            Picker("종류", selection: $kind) { ForEach(Entry.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            TextField("카테고리", text: $category)
            DatePicker("거래 일시", selection: $date)
            if let error = store.error { Text(error).foregroundStyle(.red) }
        }.navigationTitle("거래 등록").toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("저장") { if store.save(store.rows + [entry]) { dismiss() } }.disabled(!Ledger.valid(entry)) }
        } }
    }
}

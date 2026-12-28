import SwiftUI
import SwiftData

@main @MainActor struct MoneyApp: App {
    private let storage: Result<Database,Error> = {
        guard PreviewMode.screen != nil else { return Database.shared }
        return Result {
            let db = try Database(memory:true)
            let cal = Finance.calendar
            let start = cal.dateInterval(of:.month,for:Date())!.start
            let samples = [("온기커피",4500,"카페"),("봄마켓",25800,"마트"),("나무식당",12000,"식비"),("충전소",18700,"EV충전"),("동네서점",16000,"문화"),("하늘커피",5200,"카페"),("새봄식당",23000,"식비")]
            for (i,item) in samples.enumerated() {
                let r = Record()
                r.apply(Entry(merchant:item.0, amount:Decimal(item.1),date:cal.date(byAdding:.day,value:i*3,to:start)!, category:item.2))
                db.context.insert(r)
            }
            db.context.insert(Record(raw:"카드 승인 내역 확인 요청"))
            try db.save()
            return db
        }
    }()
    var body: some Scene {
        WindowGroup {
            switch storage {
            case .success(let db): RootView(db:db).modelContainer(db.container)
            case .failure(let error):
                ContentUnavailableView(String(localized: "storage.error"),systemImage:"externaldrive.badge.exclamationmark",description:Text(error.localizedDescription))
            }
        }
    }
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

func price(_ n: Decimal, _ unit: String) -> String {
    let value = unit == "USD" ? n.formatted(.number.precision(.fractionLength(2))) : n.formatted(.number)
    return String.localizedStringWithFormat(unit == "USD" ? String(localized: "money.usd") : String(localized: "money.krw"), value)
}

extension Entry.Kind {
    var displayName: String {
        switch self {
        case .expense: return String(localized: "kind.expense")
        case .income: return String(localized: "kind.income")
        case .refund: return String(localized: "kind.refund")
        case .pendingIn: return String(localized: "kind.pendingIn")
        case .pendingOut: return String(localized: "kind.pendingOut")
        case .transfer: return String(localized: "kind.transfer")
        }
    }
}

struct Draft: Identifiable {
    var id = UUID()
    var item: Record?
    var row: Entry
    init(_ r: Record? = nil) {
        item = r
        row = r?.entry ?? Entry(merchant:"",amount:0,date:r?.received ?? Date())
    }
}

struct RootView: View {
    let db: Database
    @Query(sort:\Record.date, order:.reverse) private var items: [Record]
    @State private var tab = 0
    @State private var search = ""
    @State private var draft: Draft?
    @State private var input = ""
    @State private var busy = false
    @State private var status = ""
    @AppStorage("theme") private var theme = "system"
    @AppStorage("useAI") private var ai = true
    @AppStorage("limit") private var limit = 4
    private var rows: [Entry] { items.compactMap(\.entry) }
    private var filtered: [Record] {
        items.filter { !$0.type.isEmpty && (search.isEmpty || [$0.merchant,$0.category,$0.type].contains { $0.localizedCaseInsensitiveContains(search) }) }
    }
    private var inbox: [Record] { items.filter { $0.raw != nil }.sorted { $0.received > $1.received } }
    private var scheme: ColorScheme? {
        if let screen = PreviewMode.screen { return screen == "dark" ? .dark : .light }
        return theme == "light" ? .light : theme == "dark" ? .dark : nil
    }
    var body: some View {
        TabView(selection:$tab) {
            NavigationStack {
                Report(rows:rows).navigationTitle(String(localized: "app.title")).toolbar { add }
            }.tabItem { Label(String(localized: "tab.home"),systemImage:"chart.bar.fill") }.tag(0)
            NavigationStack {
                List(filtered) { item in
                    Button { draft = Draft(item) } label: {
                        if let row = item.entry { TransactionLine(row:row) }
                    }.buttonStyle(.plain)
                }
                .overlay { if filtered.isEmpty { ContentUnavailableView(String(localized: "transactions.empty"),systemImage:"tray") } }
                .searchable(text:$search,prompt:String(localized: "transactions.search"))
                .navigationTitle(String(localized: "transactions.title")).toolbar { add }
            }.tabItem { Label(String(localized: "tab.transactions"),systemImage:"list.bullet.rectangle") }.tag(1)
            NavigationStack {
                MonthView(rows:rows,limit:limit).navigationTitle(String(localized: "calendar.title")).toolbar { add }
            }.tabItem { Label(String(localized: "tab.calendar"),systemImage:"calendar") }.tag(2)
            NavigationStack { inboxView.navigationTitle(String(localized: "inbox.title")) }
                .tabItem { Label(String(localized: "inbox.title"),systemImage:"tray") }.tag(3)
            NavigationStack {
                Form {
                    Picker(String(localized: "settings.theme"),selection:$theme) {
                        Text(String(localized: "theme.system")).tag("system")
                        Text(String(localized: "theme.light")).tag("light")
                        Text(String(localized: "theme.dark")).tag("dark")
                    }.pickerStyle(.segmented)
                    Picker(String(localized: "calendar.limit"),selection:$limit) {
                        ForEach(2...5,id:\.self) { Text(String.localizedStringWithFormat(String(localized: "calendar.count"), Int64($0))).tag($0) }
                        Text(String(localized: "calendar.all")).tag(0)
                    }
                    Section(String(localized: "settings.analysis")) {
                        Toggle("Apple Intelligence",isOn:$ai)
                        Text(ai && OnDevice.available ? String(localized: "settings.aiHint") : String(localized: "settings.rulesHint")).foregroundStyle(.secondary)
                        Text(String(localized: "settings.shortcutHint"))
                        Text(String(localized: "settings.totalsHint"))
                    }
                }.navigationTitle(String(localized: "tab.settings"))
            }.tabItem { Label(String(localized: "tab.settings"),systemImage:"gearshape") }.tag(4)
        }
        .tint(.teal)
        .preferredColorScheme(scheme)
        .sheet(item:$draft) { Editor(db:db,draft:$0) }
        .onAppear {
            guard let screen = PreviewMode.screen else { return }
            tab = ["transactions":1,"calendar":2,"inbox":3,"settings":4][screen] ?? 0
            if screen == "add" { draft = Draft() }
        }
    }
    private var add: some View {
        Button { draft = Draft() } label: { Label(String(localized: "editor.add"),systemImage:"plus") }
    }
    private var inboxView: some View {
        List {
            Section(String(localized: "inbox.paste")) {
                TextField(String(localized: "inbox.placeholder"),text:$input,axis:.vertical).lineLimit(2...6)
                Button(busy ? String(localized: "inbox.busy") : String(localized: "inbox.analyze")) {
                    busy = true
                    let raw = input
                    Task {
                        defer { busy = false }
                        do {
                            status = try await db.receive(raw)
                            if input == raw { input = "" }
                        } catch { status = error.localizedDescription }
                    }
                }.disabled(busy || input.isEmpty)
                if !status.isEmpty { Text(status).font(.caption) }
            }
            Section(String(localized: "inbox.recent")) {
                ForEach(inbox) { item in
                    Button { draft = Draft(item) } label: {
                        VStack(alignment:.leading,spacing:6) {
                            Text(item.type.isEmpty ? String(localized: "status.review") : item.category == "미분류" ? String(localized: "status.uncategorized") : String(localized: "status.saved"))
                                .font(.caption.bold()).foregroundStyle(item.type.isEmpty ? Color.orange : Color.teal)
                            Text(item.raw ?? "").lineLimit(2)
                            Text(item.received.formatted()).font(.caption).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct TransactionLine: View {
    let row: Entry
    var body: some View {
        HStack {
            VStack(alignment:.leading) {
                Text(row.merchant).lineLimit(1)
                Text(row.category + " · " + row.date.formatted(date:.abbreviated,time:.omitted)).foregroundStyle(.secondary).font(.caption)
            }
            Spacer()
            VStack(alignment:.trailing) {
                Text(price(row.amount,row.currency)).bold().monospacedDigit()
                Text(row.kind.displayName).font(.caption).foregroundStyle(.secondary)
            }.layoutPriority(1)
        }
    }
}

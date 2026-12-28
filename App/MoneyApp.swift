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
                ContentUnavailableView("가계부를 열 수 없어요",systemImage:"externaldrive.badge.exclamationmark",description:Text(error.localizedDescription))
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
    unit == "USD" ? "$" + n.formatted(.number.precision(.fractionLength(2))) : n.formatted(.number) + "원"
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
                Report(rows:rows).navigationTitle("어따씀").toolbar { add }
            }.tabItem { Label("홈",systemImage:"chart.bar.fill") }.tag(0)
            NavigationStack {
                List(filtered) { item in
                    Button { draft = Draft(item) } label: {
                        if let row = item.entry { TransactionLine(row:row) }
                    }.buttonStyle(.plain)
                }
                .overlay { if filtered.isEmpty { ContentUnavailableView("거래가 없어요",systemImage:"tray") } }
                .searchable(text:$search,prompt:"사용처, 분류, 거래 종류")
                .navigationTitle("거래 내역").toolbar { add }
            }.tabItem { Label("거래",systemImage:"list.bullet.rectangle") }.tag(1)
            NavigationStack {
                MonthView(rows:rows,limit:limit).navigationTitle("소비 달력").toolbar { add }
            }.tabItem { Label("달력",systemImage:"calendar") }.tag(2)
            NavigationStack { inboxView.navigationTitle("수신함") }
                .tabItem { Label("수신함",systemImage:"tray") }.tag(3)
            NavigationStack {
                Form {
                    Picker("테마",selection:$theme) {
                        Text("시스템").tag("system")
                        Text("라이트").tag("light")
                        Text("다크").tag("dark")
                    }.pickerStyle(.segmented)
                    Picker("날짜별 표시",selection:$limit) {
                        ForEach(2...5,id:\.self) { Text("\($0)개").tag($0) }
                        Text("전체").tag(0)
                    }
                    Section("알림 분석") {
                        Toggle("Apple Intelligence",isOn:$ai)
                        Text(ai && OnDevice.available ? "업종이 불확실한 가맹점 이름만 기기에서 분석합니다." : "기본 규칙으로 분석합니다.").foregroundStyle(.secondary)
                        Text("단축어에서 ‘어따씀 거래 등록’을 추가하고 알림 원문을 연결하세요. 원문은 수신함에 보관됩니다.")
                        Text("목적이 불분명한 입금·출금과 이체는 소비 및 수입 합계에서 제외됩니다.")
                    }
                }.navigationTitle("설정")
            }.tabItem { Label("설정",systemImage:"gearshape") }.tag(4)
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
        Button { draft = Draft() } label: { Label("거래 추가",systemImage:"plus") }
    }
    private var inboxView: some View {
        List {
            Section("알림 한 건 붙여넣기") {
                TextField("카드·은행 알림 원문",text:$input,axis:.vertical).lineLimit(2...6)
                Button(busy ? "분석 중…" : "분석하고 등록") {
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
            Section("최근 알림") {
                ForEach(inbox) { item in
                    Button { draft = Draft(item) } label: {
                        VStack(alignment:.leading,spacing:6) {
                            Text(item.type.isEmpty ? "확인 필요" : item.category == "미분류" ? "분류 필요" : "등록 완료")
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
                Text(row.kind.rawValue).font(.caption).foregroundStyle(.secondary)
            }.layoutPriority(1)
        }
    }
}

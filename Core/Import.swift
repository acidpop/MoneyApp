import Foundation


enum Finance {
    static let categories = "식비 카페 배달 편의점 마트 쇼핑 생활용품 교통 자동차 주유충전 EV충전 주거 통신 공과금 의료 건강 교육 문화 여행 숙박 구독 디지털 의류 미용 반려동물 경조사 금융 기타 급여 상여 사업수입 이자 배당 기타수입 계좌이체 카드대금 환불 미분류".components(separatedBy: " ")
    static let merchantCategories = Array(categories.prefix { $0 != "급여" }) + ["미분류"]

    static func canClassify(_ entry: Entry) -> Bool {
        guard entry.category == "미분류", [.expense, .refund].contains(entry.kind) else { return false }
        let name = entry.merchant.filter { !$0.isWhitespace }.lowercased()
        return !["네이버페이","카카오페이","토스페이","naverpay","kakaopay","tosspay"].contains(name)
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = 1
        return c
    }
    static func number(_ text: String, _ currency: String) -> Decimal? {
        let pattern = #"^(?:\d{1,3}(?:,\d{3})+|\d+)"# + (currency == "USD" ? #"(?:\.\d{1,2})?$"# : "$")
        let value = text.replacingOccurrences(of: ",", with: "")
        guard text.range(of: pattern, options: .regularExpression) != nil, value.count <= 18,
              let n = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")), n > 0 else { return nil }
        return n
    }
    static func category(_ name: String) -> String {
        let rules = [("이브이시스|전기차충전","EV충전"),("주유소","주유충전"),("커피|카페|스타벅스","카페"),
                     ("씨유|GS25|CU편의점|세븐일레븐","편의점"),("감자탕|설렁탕|해장국|칼국수|삼겹살|팥죽|식당|케이에프씨|KFC|국밥","식비"),
                     ("aliexp|쿠팡","쇼핑"),("^APPLE$","디지털")]
        return rules.first { name.range(of: $0.0, options: [.regularExpression, .caseInsensitive]) != nil }?.1 ?? "미분류"
    }
    static func groups(_ regex: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: regex),
              let match = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<match.numberOfRanges).map { index in
            guard let r = Range(match.range(at: index), in: s) else { return "" }
            return String(s[r]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
    static func ignore(_ text: String) -> Bool {
        groups(#"^\s*\[\d{4}-\d\d-\d\d\s+\d\d:\d\d:\d\d\]\s*\[[^\]]+\]\s*\[[^\]]+\]|인증번호|인증코드|일회용 비밀번호|OTP|카드\s*간편결제|승인거절|거래실패|\(광고\)"#, text) != nil
    }
    static func parse(_ input: String, at now: Date) -> Entry? {
        let s = input.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !ignore(s), groups("예정|거절|실패|한도 안내|이벤트|이상 시|광고",s) == nil else { return nil }
        // Multiple notifications require separate event identifiers.
        if let markers = try? NSRegularExpression(pattern:#"(?:결제\s*완료|승인|취소|입금\]?|출금\]?)\s*(?:[^\s]+님\s*)?[\d,.]+\s*(?:원|\(USD\)|USD)"#),
           markers.numberOfMatches(in:s,range:NSRange(s.startIndex...,in:s)) > 1 { return nil }
        var date = now
        let stamp = #"(?:(\d{4})[./-])?(\d{1,2})/(\d{1,2})\s+(\d{1,2}):(\d{2})"#
        if let d = groups(stamp,s) {
            let c = calendar
            let y = Int(d[1]) ?? c.component(.year, from: now)
            let fields = DateComponents(year: y, month: Int(d[2]), day: Int(d[3]), hour: Int(d[4]), minute: Int(d[5]))
            guard let dt = c.date(from: fields), c.date(dt, matchesComponents: fields) else { return nil }
            date = dt
            if d[1].isEmpty && dt.timeIntervalSince(now) > 86400 {
                guard let prev = c.date(byAdding: .year, value: -1, to: dt), c.component(.day, from: prev) == fields.day else { return nil }
                date = prev
            }
        }
        // Regional prepaid cards put the card product and balance after the merchant.
        if let paid = groups(#"(?:^|\s)결제\s*완료\s+([\d,]+)\s*원\s+(.+?)\s+([^\s()]+)\s*카드(?:\s*\([^)]*\))?\s+(?:총\s*보유\s*)?잔액\s*[\d,]+\s*원?$"#, s) {
            guard let amount = number(paid[1], "KRW"),
                  !paid[2].isEmpty, !paid[2].contains("잔액"),
                  !paid[2].contains("결제 수단") else { return nil }
            return Entry(merchant: paid[2], amount: amount, date: date, category: category(paid[2]))
        }
        // Require the issuer debit marker, not just a card name or a recipient.
        if let debit = groups(#"(?:^|\s|\[)출금\]?\s*([\d,]+)\s*원\s+.*?((?:KB(?:국민)?|국민|신한|현대|삼성|하나|롯데|우리|NH(?:농협)?|농협|BC|비씨)\s*카드)\s*출금\s+카드\s*출금\s*\(\s*([\d,]+)\s*원?\s*\)?\s*잔액"#, s) {
            guard let amount = number(debit[1], "KRW"), number(debit[3], "KRW") == amount else { return nil }
            return Entry(merchant: debit[2], amount: amount, date: date, category: "카드대금", kind: .transfer)
        }
        if let b = groups(#"(?:^|\s|\[)(입금|출금)\]?\s*([\d,]+)원\s+(.+?)(?=\s*(?:잔액|->|$)|\s+(?:[\d*]{2,}-[\d*-]+|(?:\d{4}[./-])?\d{1,2}/\d{1,2}))"#,s),
           let amount = number(b[2],"KRW"), groups(#"^(?:잔액|[\d*]{2,}-[\d*-]+|\d{1,2}/\d{1,2}|->)"#,b[3]) == nil {
            let incoming = b[1] == "입금"
            var kind: Entry.Kind = incoming ? .pendingIn : .pendingOut
            var category = "미분류"
            if incoming && ["급여","이자","배당","상여"].contains(b[3]) { kind = .income; category = b[3] }
            if incoming && b[3].contains("환불") { kind = .refund; category = "환불" }
            if !incoming && b[3].contains("카드대금") { kind = .transfer; category = "카드대금" }
            if !incoming && b[3].contains("공과금") { kind = .expense; category = "공과금" }
            if b[3].contains("본인계좌이체") { kind = .transfer; category = "계좌이체" }
            return Entry(merchant: b[3], amount: amount, date: date, category: category, kind: kind)
        }
        if let p = groups(#"^(?:네이버페이\s+)?(.+?)에서\s*([\d,]+)원\s*결제\s*되었습니다.*결제\s*수단\s*:\s*네이버페이\s*(?:포인트|머니)"#,s),
           let n = number(p[2],"KRW") {
            return Entry(merchant:p[1],amount:n,date:date,category:category(p[1]))
        }
        guard let card = groups(#"(부분취소|취소|승인)\s*(?:[^\s]+님\s*)?([\d,.]+)\s*(원|\(USD\)|USD)(.*)"#,s),
              let merchant = groups(stamp + #"\s+(?:=A?\s*)?(.+?)(?=\s*(?:누적|잔액|https?://|e\.kbcard\.com|$))"#,card[4])?.last,
              !merchant.isEmpty, !merchant.hasPrefix("누적") else { return nil }
        let unit = card[3] == "원" ? "KRW" : "USD"
        guard let n = number(card[2],unit) else { return nil }
        return Entry(merchant: merchant, amount: n, currency: unit, date: date, category: category(merchant), kind: card[1] == "승인" ? .expense : .refund)
    }
}

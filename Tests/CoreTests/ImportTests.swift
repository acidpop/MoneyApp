import XCTest
@testable import LedgerCore

final class ImportTests: XCTestCase {
    private let now = Finance.calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!
    func testUSD() throws {
        let e = try XCTUnwrap(Finance.parse("테스트카드0001 해외승인 김*님 11.00(USD) 12/20 13:29 = www aliexp e.kbcard.com/paydetail", at: now))
        XCTAssertEqual(e.amount, 11)
        XCTAssertEqual(e.currency, "USD")
        XCTAssertEqual(e.merchant,"www aliexp")
        XCTAssertEqual(Finance.calendar.component(.year, from: e.date), 2026)
        XCTAssertEqual(Finance.number("27.04","USD"), Decimal(string:"27.04"))
        XCTAssertNil(Finance.number("1,00","KRW"))
        XCTAssertNil(Finance.number("1.234","USD"))
    }
    func testCard() throws {
        let e = try XCTUnwrap(Finance.parse("현대카드\n테스트 님, 현대 네이버 승인 9,900원 일시불, 12/20 8:39 케이에프씨테스트점 누적2,364,889원",at:now))
        XCTAssertEqual(e.category,"식비")
        XCTAssertEqual(e.merchant,"케이에프씨테스트점")
        XCTAssertEqual(e.amount,9900)
    }
    func testRefund() {
        let rows = ["승인 150,000","취소 150,000","승인 61,355"].compactMap {
            Finance.parse("카드\($0)원 일시불 12/20 18:01 예시주유소 누적829,052원",at:now)
        }
        XCTAssertEqual(rows.count,3)
        XCTAssertEqual(Ledger.total(rows,currency:"KRW"),61355)
    }
    func testBank() throws {
        let e = try XCTUnwrap(Finance.parse("입출금내역 알림 [입금] 10원 테스트 000-00**-** 12/23 22:20 / 잔액 45,962원",at:now))
        XCTAssertEqual(e.merchant,"테스트")
        XCTAssertEqual(e.amount,10)
        XCTAssertEqual(e.kind,.pendingIn)
        XCTAssertEqual(e.spending,0)
        XCTAssertEqual(Finance.parse("출금 1원 테스트 잔액 42원",at:now)?.kind,.pendingOut)
        XCTAssertEqual(Finance.parse("입금 1원\n테스트 -> 입출금통장(0000)\n잔액 100원",at:now)?.date,now)
    }
    func testAmbiguousText() {
        for raw in ["[입금] 10원 000-00**-** 12/23 22:20 / 잔액 45,962원", "이벤트 입금 100원 이상 시 혜택", "입금 10원 잔액 100원", "승인 11.00(EUR) 12/20 10:00 APPLE", "출금 1원 예시 잔액 10원\n출금 1원 예시 잔액 9원", "승인 100원 02/30 10:00 테스트"] {
            XCTAssertNil(Finance.parse(raw,at:now),raw)
        }
    }
    func testSkip() {
        XCTAssertTrue(Finance.ignore("[2026-12-25 18:00:21][test][MAJOR][카드 정상]"))
        XCTAssertTrue(Finance.ignore("결제 수단: 카드 간편결제"))
        XCTAssertNil(Finance.parse("승인거절 123원 12/01 12:34 테스트",at:now))
        XCTAssertNil(Finance.parse("잔액 45,962원",at:now))
    }
    func testPay() {
        let e = Finance.parse("네이버페이\n테스트커피에서 3,150원 결제 되었습니다. (결제 수단: 네이버페이 포인트•머니)",at:now)
        XCTAssertEqual(e?.category,"카페")
        XCTAssertEqual(e?.date,now)
        XCTAssertEqual(Finance.category("이브이시스"),"EV충전")
    }
}

final class SpendingTests: XCTestCase {
    func testSundayCrossesMonth() {
        let c = Finance.calendar
        let sunday = c.date(from:DateComponents(year:2026,month:12,day:27))!
        let friday = c.date(byAdding:.day,value:5,to:sunday)!
        let rows = [Entry(merchant:"A",amount:20,date:sunday),
                    Entry(merchant:"B",amount:10,date:friday,kind:.refund),
                    Entry(merchant:"C",amount:40,date:friday,kind:.income),
                    Entry(merchant:"D",amount:50,date:friday,kind:.pendingOut),
                    Entry(merchant:"E",amount:10,currency:"USD",date:friday),
                    Entry(merchant:"F",amount:60,date:c.date(byAdding:.day,value:7,to:sunday)!)]
        let week = Spending(rows,unit:"KRW",date:friday,weekly:true)
        XCTAssertEqual(week.days.count,7)
        XCTAssertEqual(week.days.first?.id,sunday)
        XCTAssertEqual(week.total,10)
        XCTAssertEqual(week.income,40)
        XCTAssertEqual(week.groups.first?.amount,10)
        XCTAssertEqual(Spending(rows,unit:"KRW",date:friday,weekly:false).total,50)
    }
}

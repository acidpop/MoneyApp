import XCTest
@testable import LedgerCore

final class PaymentTests: XCTestCase {
    let now = Finance.calendar.date(from: DateComponents(year: 2026, month: 12, day: 29))!

    func testCardDebit() throws {
        let text = """
        출금 361,076원
        김*테님 12/28 18:42 000000-**-***000 KB카드출금 카드출금(    361,076 잔액9,000,000
        """
        let row = try XCTUnwrap(Finance.parse(text, at: now))
        XCTAssertEqual(row.merchant, "KB카드")
        XCTAssertEqual(row.kind, .transfer)
        XCTAssertEqual(row.category, "카드대금")
        XCTAssertEqual(row.amount, 361076)
        XCTAssertEqual(row.spending, 0)
        XCTAssertEqual(Finance.calendar.component(.hour, from: row.date), 18)
        XCTAssertEqual(Finance.calendar.component(.minute, from: row.date), 42)
        XCTAssertNotEqual(Finance.parse(text.replacingOccurrences(of:"361,076 잔액",with:"90,000 잔액"),at:now)?.kind,.transfer)
    }

    func testMerchantScope() {
        XCTAssertFalse(Finance.canClassify(Entry(merchant:"네이버 페이", amount:100)))
        XCTAssertFalse(Finance.canClassify(Entry(merchant:"은행", amount:100,kind:.pendingOut)))
        XCTAssertTrue(Finance.canClassify(Entry(merchant:"미지상점", amount:100)))
        XCTAssertFalse(Finance.merchantCategories.contains("급여"))
    }
    func testLocalCard() throws {
        let text = "결제 완료 20,000원\n풍년감자탕\n서로e음 카드(교통) 총 보유 잔액 78,135원"
        for s in [text, text.replacingOccurrences(of:"\n",with:" "), "지역화폐\n"+text] {
            let row = try XCTUnwrap(Finance.parse(s, at:now))
            XCTAssertEqual(row.merchant, "풍년감자탕")
            XCTAssertEqual(row.category, "식비")
            XCTAssertEqual(row.spending, 20000)
            XCTAssertEqual(row.date, now)
        }
        XCTAssertNil(Finance.parse(text+"\n"+text,at:now))
        XCTAssertNil(Finance.parse(text.replacingOccurrences(of:"풍년감자탕\n",with:""),at:now))
        XCTAssertNil(Finance.parse(text.replacingOccurrences(of:"결제 완료",with:"결제 실패"),at:now))
        XCTAssertEqual(Finance.parse(text.replacingOccurrences(of:"풍년감자탕",with:"가상 상점"),at:now)?.merchant,"가상 상점")
    }
}

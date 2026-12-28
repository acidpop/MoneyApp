import XCTest
@testable import LedgerCore
final class LedgerTests: XCTestCase {
    func testCurrenciesAndRefunds() {
        let rows = [Entry(merchant: "A", amount: 1000), Entry(merchant: "B", amount: 200, kind: .refund), Entry(merchant: "C", amount: 500, kind: .income), Entry(merchant: "D", amount: Decimal(string: "9.27")!, currency: "USD")]
        XCTAssertEqual(Ledger.total(rows, currency: "KRW"), 800)
        XCTAssertEqual(Ledger.total(rows, currency: "USD"), Decimal(string: "9.27")!)
    }
    func testValidation() { XCTAssertFalse(Ledger.valid(Entry(merchant: " ", amount: 1))); XCTAssertFalse(Ledger.valid(Entry(merchant: "A", amount: -1))) }
    func testRoundTrip() throws { let row = Entry(merchant: "카페", amount: 4500); XCTAssertEqual(try JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(row)), row) }
    func testMonth() { let now = Date(); let old = Calendar.current.date(byAdding: .month, value: -1, to: now)!; XCTAssertEqual(Ledger.month([Entry(merchant: "A", amount: 1, date: now), Entry(merchant: "B", amount: 1, date: old)], date: now).count, 1) }
}

import AppIntents
import XCTest
import SwiftData
@testable import MoneyApp

final class DatabaseTests: XCTestCase {
    @MainActor func testMigrationAndDelete() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:url) }
        let old = Entry(merchant:"가상상점",amount:Decimal(string:"10.98")!,currency:"USD")
        let data = try JSONEncoder().encode([old])
        try data.write(to:url)
        let db = try Database(memory:true,legacy:url)
        let record = try XCTUnwrap(db.record(old.id))
        XCTAssertEqual(record.entry,old)
        record.amount = 11
        try db.save()
        let second = ModelContext(db.container)
        XCTAssertEqual(try second.fetch(FetchDescriptor<Record>()).first?.amount,11)
        db.context.delete(record)
        try db.save()
        try db.migrate(url)
        XCTAssertNil(try db.record(old.id))
        XCTAssertEqual(try Data(contentsOf:url),data)
    }
    @MainActor func testInbox() async throws {
        let db = try Database(memory:true)
        let raw = "테스트카드 승인 11.00(USD) 12/11 11:11 APPLE"
        let id = UUID()
        _ = try await db.receive(raw,id:id)
        _ = try await db.receive(raw,id:id)
        _ = try await db.receive("[2026-01-01 12:34:56][test][MAJOR] 점검")
        XCTAssertEqual(try db.context.fetchCount(FetchDescriptor<Record>()),1)
        XCTAssertEqual(try db.record(id)?.amount,11)
        XCTAssertEqual(try db.record(id)?.raw,raw)
        let other = UUID()
        _ = try await db.receive("판독 불가",id:other)
        let item = try XCTUnwrap(db.record(other))
        XCTAssertNil(item.entry)
        item.raw = "입금 10원 예시 잔액 50원"
        _ = try await db.retry(item)
        XCTAssertEqual(item.entry?.kind,.pendingIn)
        XCTAssertEqual(try db.context.fetchCount(FetchDescriptor<Record>()),2)
    }
    @MainActor func testIntent() async throws {
        let intent = ReceiveNotification()
        intent.message = "예시카드 승인 3,100원 12/21 11:00 테스트커피"
        let id = UUID()
        intent.event = id.uuidString
        _ = try await intent.perform()
        let db = try Database.shared.get()
        let saved = try XCTUnwrap(db.record(id))
        XCTAssertEqual(saved.category,"카페")
        db.context.delete(saved)
        try db.save()
    }
}

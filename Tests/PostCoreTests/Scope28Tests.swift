import Foundation
import XCTest
@testable import PostCore

final class Scope28Tests: XCTestCase {
    @MainActor func testGeneralDraftOnTaggedDayPreservesBothEntriesAcrossDateChanges() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let today = "2026-12-13"
        let prior = "2026-12-12"
        let item = LogItem(tag: "演習", text: "先に保存した記録", next: "来週も続ける")
        let original = DayLog(tagged: [item])
        let other = DayLog(text: "別の日")
        try JSONEncoder().encode([today: original, prior: other]).write(to: file)
        var editing = try XCTUnwrap(DayArchive.read(file)[today])
        editing.text = "🧪日本語\n開発記録"
        let draft = DayDraft(editing, base: try original.digest())
        let restored = try JSONDecoder().decode(DayDraft.self, from: JSONEncoder().encode(draft))
        XCTAssertEqual(try DayArchive.read(file)[today], original)
        guard case .saved = try DayArchive.commit(restored, date: today, at: file) else {
            return XCTFail("An unchanged tagged entry should not trigger review")
        }
        let days = try DayArchive.read(file)
        XCTAssertEqual(days[today]?.text, "🧪日本語\n開発記録")
        XCTAssertEqual(days[today]?.items, [item])
        XCTAssertEqual(days[prior], other)
        XCTAssertEqual(days.count, 2)
    }
}

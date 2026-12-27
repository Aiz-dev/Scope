import Foundation
import XCTest
@testable import PostCore

final class WindowDraftTests: XCTestCase {
    private final class Memory: DraftStorage {
        var values: [String: Any] = [:]
        var writes = 0
        func object(forKey key: String) -> Any? { values[key] }
        func set(_ value: Any?, forKey key: String) { values[key] = value; writes += 1 }
    }

    private let day = "Scope.day.2026-12-26"
    private let memo = MemoDraftScope.prefix(for: nil)

    @MainActor func testUntouchedWindowDoesNotDeleteDayOnNavigation() throws {
        let db = Memory()
        var a = WindowDraft<DayDraft>(day, storage: db)
        var b = WindowDraft<DayDraft>(day, storage: db)
        let input = DayDraft(DayLog(text: "変換後の本文", tagged: [.init(tag: "自由", text: "案件の内容")]), base: "base")
        try a.write(input)
        let before = db.writes
        try b.write(nil)
        XCTAssertEqual(db.writes, before)
        XCTAssertEqual(WindowDraft<DayDraft>(day, storage: db).value, input)
        XCTAssertEqual(try JSONDecoder().decode(DayDraft.self, from: XCTUnwrap(db.values[day] as? Data)), input)
    }

    @MainActor func testUntouchedCommonAndProjectMemosDoNotEraseOtherWindow() throws {
        let db = Memory()
        for key in [memo, "Scope.memo.byProject.ZmFrZQ==."] {
            var a = WindowDraft<MemoDraft>(key, storage: db)
            var b = WindowDraft<MemoDraft>(key, storage: db)
            let draft = MemoDraft(body: "本文 " + key, title: "題", project: "例", code: "let 例 = 1")
            try a.write(draft)
            let writes = db.writes
            try b.write(nil)
            XCTAssertEqual(db.writes, writes)
            XCTAssertEqual(db.values[key + "body"] as? String, draft.body)
            XCTAssertEqual(db.values[key + "title"] as? String, draft.title)
            XCTAssertEqual(WindowDraft<MemoDraft>(key, storage: db).value, draft)
        }
        XCTAssertEqual(WindowDraft<MemoDraft>(memo, storage: db).value?.body, "本文 " + memo)
    }

    @MainActor func testEditingTwoDayDraftsKeepsEachVersionAndItsSavedBase() throws {
        let db = Memory()
        var a = WindowDraft<DayDraft>(day, storage: db)
        var b = WindowDraft<DayDraft>(day, storage: db)
        let first = DayDraft(DayLog(text: "A"), base: "a")
        let second = DayDraft(DayLog(text: "B", tagged: [.init(tag: "例", text: "Bの詳細")]), base: "b")
        try a.write(first)
        try b.write(second)
        let copy = try XCTUnwrap(b.selected)
        XCTAssertEqual(try a.versions().map(\.value), [first, second])
        XCTAssertEqual(WindowDraft<DayDraft>(day, selecting: copy, storage: db).value, second)
        try a.write(nil)
        XCTAssertNil(db.values[day])
        XCTAssertEqual(WindowDraft<DayDraft>(day, storage: db).value, second)
        try b.write(nil)
        XCTAssertTrue(try a.versions().isEmpty)
    }

    @MainActor func testConcurrentMemoTypingUpdatesOnlyOwnCopyAndSavingDoesNotEraseTheOther() throws {
        let db = Memory()
        db.values[memo + "body"] = "旧下書き"
        db.values[memo + "ref"] = "旧参照"
        var a = WindowDraft<MemoDraft>(memo, storage: db)
        var b = WindowDraft<MemoDraft>(memo, storage: db)
        var first = try XCTUnwrap(a.value)
        var second = try XCTUnwrap(b.value)
        first.body = "A"
        second.body = "B"
        try a.write(first)
        try b.write(second)
        let id = try XCTUnwrap(b.selected)
        second.title = "日本語変換後"
        second.project = "案件B"
        second.code = "print(42)"
        try b.write(second)
        XCTAssertEqual(b.selected, id)
        XCTAssertEqual(try a.versions().map(\.value), [first, second])
        let restored = WindowDraft<MemoDraft>(memo, selecting: id, storage: db)
        XCTAssertEqual(restored.value, second)
        try b.write(nil)
        XCTAssertEqual(try a.versions().map(\.value), [first])
        XCTAssertEqual(db.values[memo + "ref"] as? String, "旧参照")
        XCTAssertEqual(db.values[memo + "body"] as? String, "A")
    }

    @MainActor func testStaleSaveCannotClearMoreRecentContent() throws {
        let db = Memory()
        var a = WindowDraft<MemoDraft>(memo, storage: db)
        try a.write(MemoDraft(body: "保存を開始"))
        var b = WindowDraft<MemoDraft>(memo, storage: db)
        let newer = MemoDraft(body: "保存中に別窓で追記")
        try b.write(newer)
        try a.write(nil)
        XCTAssertEqual(WindowDraft<MemoDraft>(memo, storage: db).value, newer)
        try a.write(MemoDraft(body: "別窓の追記も残す"))
        XCTAssertEqual(try b.versions().count, 2)
    }

    @MainActor func testUnreadableDayAndAlternatesCannotBeOverwritten() throws {
        let db = Memory()
        db.values[day] = Data("invalid".utf8)
        var draft = WindowDraft<DayDraft>(day, storage: db)
        XCTAssertThrowsError(try draft.write(DayDraft(DayLog(text: "編集"), base: nil)))
        XCTAssertEqual(db.writes, 0)
    }
}

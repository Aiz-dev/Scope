import XCTest
@testable import PostCore

final class LogJournalTests: XCTestCase {
    private let date = "2026-12-28"
    private let composed = "が  \r\n"
    private let decomposed = "か\u{3099}  \r\n"

    @MainActor func testUnicodeSourceChangeIsSavedEvenWhenItLooksIdentical() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let old = DayLog(text: composed, tagged: [LogItem(tag: "仮", text: composed)])
        _ = try DayArchive.commit(DayDraft(old, base: nil), date: date, at: file)
        var new = old
        new.text = decomposed
        new.items[0].text = decomposed
        _ = try DayArchive.commit(DayDraft(new, base: old.digest()), date: date, at: file)
        let after = try XCTUnwrap(DayArchive.read(file)[date])
        XCTAssertEqual(Data(after.text.utf8), Data(decomposed.utf8))
        XCTAssertEqual(Data(after.items[0].text.utf8), Data(decomposed.utf8))
        XCTAssertEqual(after.ancestors, [try old.digest()])
    }

    func testBothSourceVariantsSurviveExplicitMerge() throws {
        let old = DayLog(text: composed, tagged: [LogItem(tag: "仮", text: composed)])
        var new = old
        new.text = decomposed
        new.items[0].text = decomposed
        let draft = DayDraft(new, base: nil)
        XCTAssertTrue(draft.needsReview(old))
        let result = draft.retainingBoth(with: old)
        XCTAssertEqual(Data(result.text.utf8), Data((composed + "\n\n" + decomposed).utf8))
        XCTAssertEqual(result.items.map { Data($0.text.utf8) }, [Data(composed.utf8), Data(decomposed.utf8)])
    }
}

extension LogJournalTests {
    func testRowsSortShowEveryDayAndAvoidMixedFields() throws {
        let item = LogItem(tag: "星図", text: "  # 内容\r\n\r\n", next: "検証")
        let value = DayLog(text: "\n本文  ", refs: "関連", next: "予定", goal: "目標", tagged: [item,LogItem(tag:"空")])
        let days = Dictionary(uniqueKeysWithValues: (20...28).map { ("2026-12-\($0)",value) })
        let rows = LogJournal.rows(days, library: ProjectLibrary())
        XCTAssertEqual(rows.count, 18)
        XCTAssertEqual(Set(rows.map(\.id)).count, 18)
        XCTAssertEqual(rows.first?.date, date)
        XCTAssertEqual(rows.last?.date, "2026-12-20")
        XCTAssertEqual(rows[0].source(in: days), value.text)
        XCTAssertEqual(rows[1].source(in: days), item.text)
        XCTAssertNil(rows[1].source(in: [date: DayLog(text: "別のログ")]))
        XCTAssertEqual(LogHit.search(days, text: "関連", library: ProjectLibrary()).count, 9)
    }

    func testOptInTagDoesNotOverwriteSavedSummaryOrOtherEntries() throws {
        let old = LogItem(tag:"星図", text:"既存")
        var day = DayLog(text:"  長文 \n", refs:"関連", next:"次", goal:"目標", tagged:[old])
        let first = day.addJournalItem(tag:" 星図 ", movingSummary: true)
        XCTAssertEqual(day.items.map(\.text), ["既存","  長文 \n"])
        XCTAssertEqual(day.items.last?.next, "次")
        XCTAssertEqual(day.items.last?.tag, "星図")
        XCTAssertEqual(day.text, "")
        XCTAssertEqual(day.refs,"関連")
        XCTAssertEqual(day.goal,"目標")
        day.text = "昨日からのまとめ"
        let second = day.addJournalItem(tag:"星図", movingSummary:false)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(day.text, "昨日からのまとめ")
        XCTAssertEqual(day.recordable.items.count, 2)
        XCTAssertNil(day.addJournalItem(tag:"  ", movingSummary:true))
        XCTAssertEqual(day.items.first, old)
        XCTAssertEqual(day.text, "昨日からのまとめ")
    }

    @MainActor func testLongRawDraftReopenEditReplayAndConflict() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = folder.appendingPathComponent("a")
        let b = folder.appendingPathComponent("b")
        let source = "\u{feff}" + String(repeating: "# 星図 👩‍💻  \r\n\r\n```swift\n    print(42)\n\n```\r\n| A | B |\n", count: 1200) + "\n\n "
        let draft = DayDraft(DayLog(text: source), base: nil)
        let restored = try JSONDecoder().decode(DayDraft.self, from: JSONEncoder().encode(draft))
        _ = try DayArchive.commit(restored, date: date, at: a)
        let stored = try XCTUnwrap(DayArchive.read(a)[date])
        XCTAssertTrue(try DayArchive.accept(stored, date:date, at:b))
        XCTAssertFalse(try DayArchive.accept(stored, date:date, at:b))
        let other = try XCTUnwrap(DayArchive.read(b)[date])
        XCTAssertEqual(Data(other.text.utf8), Data(source.utf8))
        let edit = DayDraft(DayLog(text: other.text + decomposed), base: try other.digest())
        _ = try DayArchive.commit(edit, date:date, at:b)
        let updated = try XCTUnwrap(DayArchive.read(b)[date])
        XCTAssertTrue(try DayArchive.accept(updated, date:date, at:a))
        if case .review(let result) = try DayArchive.commit(restored, date:date, at:a) {
            XCTAssertEqual(Data(result.text.utf8), Data((source + decomposed).utf8))
        } else { XCTFail("古い下書きが保存版を上書き") }
        XCTAssertEqual(try DayArchive.read(a), try DayArchive.read(b))
    }
}

extension LogJournalTests {
    func testProjectActionOpensBlankWithoutReclassifyingAnotherDraft() throws {
        var day = DayLog(text: "# 別件A  \r\n", refs:"関連", next: "Aの予定")
        let id = try XCTUnwrap(day.startProjectLog("案件B",original:DayLog()))
        XCTAssertEqual(day.items.first?.text,"")
        XCTAssertEqual(day.items.first?.next,"")
        XCTAssertEqual(day.items.first?.id, id)
        XCTAssertEqual(day.startProjectLog("案件B",original:DayLog()),id)
        day.items[0].text = "Bの記録"
        let restored = try JSONDecoder().decode(DayDraft.self, from: JSONEncoder().encode(DayDraft(day,base:nil)))
        XCTAssertEqual(Data(restored.value.text.utf8),Data("# 別件A  \r\n".utf8))
        XCTAssertEqual(restored.value.next,"Aの予定")
        XCTAssertEqual(restored.value.items.map(\.text),["Bの記録"])
        XCTAssertNotEqual(day.startProjectLog("案件B",original:DayLog()), id)
    }

    func testReopenAfterIncomingDayHonorsLocalDraftAndCurrentSavedBase() throws {
        let remote = DayLog(text:"受信",tagged:[LogItem(tag:"受信先",text:"タグ付き")])
        let fresh = try LogJournal.reopened(saved: remote, draft: nil)
        XCTAssertEqual(fresh.value, remote)
        XCTAssertEqual(fresh.base, try remote.digest())
        let local = DayDraft(DayLog(text:"未送信"),base:nil)
        let chosen = try LogJournal.reopened(saved:remote,draft:local)
        XCTAssertEqual(chosen.value.text,"未送信")
        XCTAssertTrue(chosen.needsReview(remote))
        let same = try LogJournal.reopened(saved:remote,draft:DayDraft(remote,base:nil))
        XCTAssertEqual(same.base,try remote.digest())
    }

    func testExcerptLeavesSourceIntactAndSkipsEmptyHeadingGap() {
        let source = "  ## 開発ログ\n\n  1. 次に進む\n2. その次\n"
        XCTAssertEqual(LogJournal.excerpt(source), "開発ログ\n1. 次に進む")
        XCTAssertEqual(LogJournal.excerpt("C# コード"),"C# コード")
        XCTAssertEqual(LogJournal.excerpt("\n\n#見出し\n\n本文"),"見出し\n本文")
        XCTAssertEqual(LogJournal.excerpt(" #42 を解決"),"#42 を解決")
        XCTAssertLessThanOrEqual(LogJournal.excerpt(String(repeating:"x",count:10000)).count,240)
    }
}

extension LogJournalTests {
    func testTemporaryEmptyTagCannotDeleteEarlierEntryWhenOtherRowIsSaved() throws {
        let item = LogItem(tag:"星図",text:"# 議事録 \n\n")
        let old = DayLog(text:"日次A",tagged:[item])
        var edit = old
        edit.items[0].text = "  \n"
        edit.text = "日次B"
        let checkpoint = edit.preservingEntries(from:old)
        XCTAssertEqual(checkpoint.items,[item])
        XCTAssertEqual(checkpoint.text,"日次B")
        let restored = try JSONDecoder().decode(DayDraft.self, from: JSONEncoder().encode(DayDraft(checkpoint,base:old.digest())))
        XCTAssertEqual(restored.value.items,[item])
        edit.items.removeAll()
        XCTAssertTrue(edit.preservingEntries(from:old).items.isEmpty, "確認して削除した項目は戻さない")
        edit.items.append(LogItem(tag:"新規"))
        XCTAssertTrue(edit.preservingEntries(from:old).items.isEmpty, "未入力の新しい行は送信しない")
    }
}

extension LogJournalTests {
    func testNewProjectEntryCannotReuseEmptiedExistingIdentity() throws {
        let item = LogItem(tag:"星図",text:"元の内容")
        let existing = DayLog(tagged:[item])
        var day = existing
        day.items[0].text = ""
        let newID = try XCTUnwrap(day.startProjectLog("星図",original:existing))
        XCTAssertNotEqual(item.id, newID)
        let index = try XCTUnwrap(day.items.firstIndex { $0.id == newID })
        day.items[index].text = "別の記録"
        let saved = day.preservingEntries(from:existing)
        XCTAssertEqual(saved.items.map(\.text), ["元の内容","別の記録"])
        XCTAssertEqual(saved.items.first?.id, item.id)
    }

    @MainActor func testTwoWindowCopySelectionFollowsDateAndOwnSource() async throws {
        final class Memory: DraftStorage {
            var data = [String:Any]()
            func object(forKey key: String) -> Any? { data[key] }
            func set(_ value: Any?, forKey key: String) { data[key] = value }
        }
        let db = Memory()
        let key = "Scope.day." + date
        var one = WindowDraft<DayDraft>(key,storage:db)
        var two = one
        try one.write(DayDraft(DayLog(text:"A"),base:nil))
        try two.write(DayDraft(DayLog(text:"B",tagged:[LogItem(tag:"別",text:"別件")]),base:nil))
        var choices = [String:UUID]()
        choices[date] = try XCTUnwrap(two.selected)
        let active = WindowDraft<DayDraft>(key,selecting:choices[date],storage:db)
        let restored = try LogJournal.reopened(saved:nil,draft:active.value)
        let rows = LogJournal.rows([date:restored.value],library:ProjectLibrary())
        XCTAssertEqual(rows.compactMap { $0.source(in:[date:restored.value]) }, ["B","別件"])
        XCTAssertEqual(WindowDraft<DayDraft>(key,storage:db).value?.value.text,"A")
        XCTAssertNil(choices["2026-12-29"])
    }
}

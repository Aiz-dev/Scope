import Foundation
import XCTest
@testable import PostCore

final class Scope24Tests: XCTestCase {
    func testEachHomeRowIdentifiesItsOwnLogItemEvenWhenTagsRepeat() {
        let date = "2026-12-13"
        let a = LogItem(tag:"Study",text:"入力")
        let b = LogItem(tag:"Tools",next:"結果を確認")
        let c = LogItem(tag:"Study",text:"テスト")
        let log = DayLog(text:"まとめ",tagged:[a,b,c,LogItem(tag:"空欄")])
        let rows = LogHit.search([date:log],library:ProjectLibrary())
        XCTAssertEqual(Set(rows.map(\.id)).count,4)
        XCTAssertEqual(rows.first { $0.body == "入力" }?.itemID,a.id)
        XCTAssertEqual(rows.first { $0.next == "結果を確認" }?.itemID,b.id)
        XCTAssertEqual(rows.first { $0.body == "テスト" }?.itemID,c.id)
        XCTAssertEqual(rows.first { $0.itemID == nil }?.body,"まとめ")
    }

    @MainActor func testCompactEditorPreservesOptionalFieldsAndSiblingEntries() throws {
        let date = "2026-12-13"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        let original = DayLog(text:"まとめ",refs:"文書",next:"A\nB",goal:"目標",template:"標準",
                              tagged:[LogItem(tag:"A",text:"内容"),LogItem(tag:"B",next:"次")])
        try DayArchive.accept(original,date:date,at:file)
        var edited = original
        edited.items[0].text = "更新"
        edited.items.append(LogItem(tag:"未記入"))
        let draft = DayDraft(edited,base:try original.digest())
        guard case .saved = try DayArchive.commit(draft,date:date,at:file) else { return XCTFail("unexpected review") }
        var expected = original
        expected.items[0].text = "更新"
        expected.ancestors = [try original.digest()]
        XCTAssertEqual(try DayArchive.read(file)[date],expected)
    }
}

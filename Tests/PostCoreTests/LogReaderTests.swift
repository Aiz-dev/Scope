import Foundation
import XCTest
@testable import PostCore

final class LogReaderTests: XCTestCase {
    func testOneTitleInsteadOfIntroductionAndNextParagraph() {
        let source = "前置き\n\n## **夜空**を開く ###\n本文\n次回\n# 後の見出し"
        XCTAssertEqual(LogJournal.title(source), "夜空を開く")
    }

    func testCodeAndNumberSignAreNotTitles() {
        let source = "#42\n~~~sh\n# 偽の見出し\n~~~\n####日本語の題\n最後"
        XCTAssertEqual(LogJournal.title(source), "日本語の題")
        XCTAssertEqual(LogJournal.title("\u{feff}# 星図\r\n\r\n終わり"), "星図")
    }

    func testPlainTextTitleNeverWrapsIntoSecondParagraph() {
        XCTAssertEqual(LogJournal.title("\n  星を見る  \r\n帰宅\n"), "星を見る")
        XCTAssertEqual(LogJournal.title("   \n"), "")
        XCTAssertLessThanOrEqual(LogJournal.title(String(repeating: "🌗", count: 200)).count, 64)
    }

    func testHeadingInUnclosedFenceDoesNotReplacePlainTitle() {
        XCTAssertEqual(LogJournal.title("先頭\n```swift\n# 偽題"), "先頭")
        XCTAssertEqual(LogJournal.title("   ##   \n# [光](https://example.invalid) の記録\n"), "光 の記録")
    }

    func testTableAdaptsToAvailableWidthAndDynamicType() {
        XCTAssertTrue(LogMarkdown.stackedTable(columns: 4, width: 350, fontSize: 17))
        XCTAssertTrue(LogMarkdown.stackedTable(columns: 2, width: 268, fontSize: 30))
        XCTAssertFalse(LogMarkdown.stackedTable(columns: 3, width: 730, fontSize: 17))
        XCTAssertTrue(LogMarkdown.stackedTable(columns: 10, width: 730, fontSize: 17))
    }

    func testEveryLengthKeepsUnbrokenLinesAndEndMarker() {
        for n in [10, 50, 100] {
            let string = String(repeating: "長い1行。", count: n * 80)
            let code = String(repeating: "Swift", count: n * 8) + "END-CODE"
            let source = "# 試験\n\n" + string + "\n\n## MID\n\n~~~swift\n" + code + "\n~~~\n## END"
            let blocks = LogMarkdown.parse(source)
            XCTAssertEqual(blocks.count, 5)
            XCTAssertEqual(blocks[1], .paragraph(AttributedString(string)))
            XCTAssertEqual(blocks[3], .code(language: "swift", text: code))
            XCTAssertEqual(blocks.last, .heading(level: 2, "END"))
        }
    }

    func testExactSourceAfterSelectionAndReplacement() {
        var day = DayLog()
        let id = day.addJournalItem(tag: "星図", movingSummary: false)
        day.items[0].text = "# 調整\r\nか\u{3099}  \r\n"
        let history = ["2026-12-26": day]
        guard let hit = LogJournal.rows(history, library: ProjectLibrary()).first else { return XCTFail("row") }
        XCTAssertEqual(id, hit.itemID)
        XCTAssertEqual(LogJournal.title(hit.source(in: history) ?? ""), "調整")
        XCTAssertEqual(hit.source(in: history).map { Data($0.utf8) }, Data(day.items[0].text.utf8))
        day.items[0].text = "# 更新\nが\n"
        XCTAssertEqual(hit.source(in: ["2026-12-26": day]), day.items[0].text)
        day.items.removeAll()
        XCTAssertNil(hit.source(in: ["2026-12-26": day]))
    }

    func testCodeOnlyTitleUsesFirstNonemptyLineVerbatim() {
        XCTAssertEqual(LogJournal.title("~~~swift\n\nlet mark = 9\n~~~"), "let mark = 9")
        XCTAssertEqual(LogJournal.title("```js\n  # sample_with_two_marks\n```"), "# sample_with_two_marks")
        XCTAssertEqual(LogJournal.title("~~~\n# not a title\n~~~\n\n## 星図"), "星図")
    }

    func testSingleWideHeaderRowFitsWithoutAnyBodyRows() {
        let names = (1...24).map { "列\($0)" }
        let table = names.joined(separator: "|") + "\n" + Array(repeating: "---", count: 24).joined(separator: "|")
        guard case let .table(columns, rows) = LogMarkdown.parse(table).first else { return XCTFail("table") }
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].map { String($0.characters) }, names)
        XCTAssertTrue(LogMarkdown.stackedTable(columns: columns.count, width: 280, fontSize: 17))
    }

    func testInitialBOMDoesNotInvertCodeAndHeadings() {
        let source = "\u{feff}~~~swift\r\n# 偽の題\r\n~~~\r\n# 本題\r\n本文"
        XCTAssertEqual(LogJournal.title(source), "本題")
        XCTAssertEqual(LogMarkdown.parse(source), [
            .code(language: "swift", text: "# 偽の題"),
            .heading(level: 1, "本題"),
            .paragraph("本文")
        ])
        XCTAssertEqual(source.utf8.first, 0xef)
    }

    func testSkipRuleAndEmptyHeadingForTitle() {
        XCTAssertEqual(LogJournal.title("---\n意味のある段落"), "意味のある段落")
        XCTAssertEqual(LogJournal.title("# ###\n# 正しい見出し ###"), "正しい見出し")
        XCTAssertEqual(LogJournal.title("# C#"), "C#")
        XCTAssertEqual(LogJournal.title("###\n次の本文"), "次の本文")
        XCTAssertEqual(LogJournal.title("#\n次の本文"), "次の本文")
    }
}

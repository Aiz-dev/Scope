import Foundation
import XCTest
@testable import PostCore

final class LogMarkdownTests: XCTestCase {
    func testCodexReportKeepsJapaneseLineBreaksAndNestedMarkers() {
        let source = """
        # 検証結果
        絵文字 👩‍💻 と é
        次の行

        ##確認したこと
        - 保存
          3. 反映
             - [x] Mac
             + [ ] iPhone
          4) 復元
        * 再表示

        > 保留
        > 本人確認
        ---
        終わり
        """
        XCTAssertEqual(LogMarkdown.parse(source), [
            .heading(level: 1, "検証結果"),
            .paragraph("絵文字 👩‍💻 と é\n次の行"),
            .heading(level: 2, "確認したこと"),
            .item(indent: 0, .bullet, "保存"),
            .item(indent: 2, .number("3."), "反映"),
            .item(indent: 5, .check(true), "Mac"),
            .item(indent: 5, .check(false), "iPhone"),
            .item(indent: 2, .number("4)"), "復元"),
            .item(indent: 0, .bullet, "再表示"),
            .quote("保留\n本人確認"),
            .rule,
            .paragraph("終わり")
        ])
    }

    func testFencesKeepLanguageSpacingBlankLinesTabsAndNestedBackticks() {
        let body = "  let x = 1  \n\tprint(x)\n\n# 見出しではない\n```\n    "
        let source = "````swift\n" + body + "\n````\n\n```\n  A  \nB\n```\n~~~sh\necho 継続"
        XCTAssertEqual(LogMarkdown.parse(source), [
            .code(language: "swift", text: body),
            .code(language: nil, text: "  A  \nB"),
            .code(language: "sh", text: "echo 継続")
        ])
    }

    func testPipeTableHonorsAlignmentOptionalOuterPipesAndEscapes() {
        let source = """
        対象 | 説明 | 値
        :--- | :---: | ---:
        Mac | A\\|B | 1
        | iPhone | 可 | 2 |
        後続の段落
        """
        XCTAssertEqual(LogMarkdown.parse(source), [
            .table(alignments: [.leading, .center, .trailing], rows: [
                ["対象", "説明", "値"], ["Mac", "A|B", "1"], ["iPhone", "可", "2"]
            ]),
            .paragraph("後続の段落")
        ])
        XCTAssertEqual(LogMarkdown.parse("A | B\n--- | n/a"), [.paragraph("A | B\n--- | n/a")])
    }

    func testInlineFormattingCodeAndLink() throws {
        let source = "**強調** と *斜体* と `let x = 1`\n[詳細](https://example.invalid/report)"
        guard case let .paragraph(text) = try XCTUnwrap(LogMarkdown.parse(source).first) else {
            return XCTFail("段落として表示されません")
        }
        XCTAssertEqual(String(text.characters), "強調 と 斜体 と let x = 1\n詳細")
        let intents = text.runs.compactMap(\.inlinePresentationIntent)
        XCTAssertTrue(intents.contains(.stronglyEmphasized))
        XCTAssertTrue(intents.contains(.emphasized))
        XCTAssertTrue(intents.contains(.code))
        XCTAssertEqual(text.runs.compactMap(\.link).map(\.absoluteString), ["https://example.invalid/report"])
    }

    func testNoExternalImagesHTMLExecutionOrNonWebLinks() throws {
        let source = """
        ![画像](https://example.invalid/a.png) <script>alert(1)</script>
        [危険](javascript:alert(1)) [ローカル](file:///tmp/a) [相対](../log) [通常](https://example.invalid)
        """
        guard case let .paragraph(text) = try XCTUnwrap(LogMarkdown.parse(source).first) else {
            return XCTFail("段落として表示されません")
        }
        XCTAssertTrue(text.runs.compactMap(\.imageURL).isEmpty)
        XCTAssertFalse(text.runs.contains { $0.inlinePresentationIntent?.contains(.inlineHTML) == true })
        XCTAssertEqual(text.runs.compactMap(\.link).map(\.absoluteString), ["https://example.invalid"])
        XCTAssertTrue(String(text.characters).contains("画像"))
    }

    func testLargeCRLFReportWithoutLosingUnicodeOrWhitespace() {
        let snippet = "# 報告\r\n\r\n日本語A\r\n日本語B\r\n\r\n```\r\n  が  \r\n\r\n```\r\n"
        let source = String(repeating: snippet, count: 500)
        let blocks = LogMarkdown.parse(source)
        XCTAssertEqual(blocks.count, 1500)
        XCTAssertEqual(blocks.first, .heading(level: 1, "報告"))
        XCTAssertEqual(blocks.dropFirst().first, .paragraph("日本語A\n日本語B"))
        guard case let .code(nil, body) = blocks.last else { return XCTFail("末尾のコードがありません") }
        XCTAssertEqual(Array(body.utf8), Array("  が  \n".utf8))
    }
}

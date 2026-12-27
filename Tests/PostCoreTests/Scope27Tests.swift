import Foundation
import XCTest
@testable import PostCore

final class Scope27Tests: XCTestCase {
    @MainActor func testGeneralLogWithoutProjectSurvivesReloadAndLeavesTaggedLogIntact() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let date = "2026-12-13"
        let text = "日本語変換の確認。\n改行と絵文字🧪を含む。"
        let general = DayLog(text: text)
        guard case .saved = try DayArchive.commit(DayDraft(general, base: nil), date: date, at: url) else {
            return XCTFail("General log should save without a project or tag")
        }
        let stored = try XCTUnwrap(DayArchive.read(url)[date])
        XCTAssertEqual(stored.text, text)
        XCTAssertTrue(stored.items.isEmpty)
        XCTAssertTrue(ProjectOverview.collect(posts: [], days: [date: stored]).isEmpty)
        let tagged = LogItem(tag: "Dev Path", text: "既存ログ")
        var combined = stored
        combined.items = [tagged]
        _ = try DayArchive.commit(DayDraft(combined, base: try stored.digest()), date: date, at: url)
        let both = try XCTUnwrap(DayArchive.read(url)[date])
        XCTAssertEqual(both.text, text)
        XCTAssertEqual(both.items, [tagged])
    }
}

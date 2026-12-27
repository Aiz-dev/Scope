import Foundation
import XCTest
@testable import PostCore

final class LearningV1Tests: XCTestCase {
    private let chapters = [1,1,1,1,2,2,2,3,3,3,4,4,4,5,5,5,6,6,6,7,7,7,8,8,8,9,9,9,10,10,4,6,6,8]

    func testChapterAndUnitAgreementAndExplicitReportID() throws {
        for (offset, chapter) in chapters.enumerated() {
            let id = String(format: offset < 30 ? "U%02d" : "E%02d", offset < 30 ? offset + 1 : offset - 29)
            var entry = LearningEntry()
            entry.theme = "確認した内容"
            entry.unitID = id
            entry.chapter = chapter
            XCTAssertNoThrow(try entry.validate(), id)
            entry.chapter = chapter % 10 + 1
            XCTAssertThrowsError(try entry.validate(), id)
            var draft = ReportDraft.parse("単元ID：\(id)。章：第\(chapter)章。学習テーマ：確認した内容。")
            var data = DevData()
            XCTAssertThrowsError(try data.accept(draft))
            XCTAssertNil(data.learning)
            draft.confirmed = true
            try data.accept(draft)
            let saved = try XCTUnwrap(data.learning?.first)
            XCTAssertEqual(saved.unitID, id)
            XCTAssertEqual(saved.chapter, chapter)
            XCTAssertNil(saved.state)
            XCTAssertEqual(saved.attendance,.unknown)
            XCTAssertThrowsError(try data.accept(draft))
        }
    }

    func testInvalidReportUnitsAndConflictsStopBeforeWrite() {
        for text in ["単元ID：E05。学習テーマ：発展", "学習テーマ：U31 不明なID",
                     "単元ID：U19。章：第7章。学習テーマ：入力", "単元ID：U02。学習テーマ：U05 条件と境界",
                     "単元ID：U11。単元ID：U12。学習テーマ：確認", "学習テーマ：U09 U10",
                     "単元ID：E01。学習テーマ：条件と境界", "単元ID：U01。章：第11章。学習テーマ：入力"] {
            var draft = ReportDraft.parse(text)
            draft.confirmed = true
            var data = DevData()
            XCTAssertThrowsError(try data.accept(draft), text)
            XCTAssertEqual(data,DevData(),text)
        }
    }

    func testSameNamedUnitNotesDoNotOverwriteOtherUnits() throws {
        var entries: [LearningEntry] = []
        for id in ["U01","U02","E04"] {
            var entry = LearningEntry()
            entry.theme = "確認"
            entry.unitID = id
            entries.append(entry)
        }
        XCTAssertEqual(LearningEntry.latest(in:entries).count,3)
        var store = DevData()
        store.learning = entries
        var patch = ReportDraft.parse("テーマ：U02 開発環境から実行結果まで。復習予定：別の設定を試す。")
        patch.confirmed = true
        try store.accept(patch)
        let latest = LearningEntry.latest(in:store.learning ?? [])
        XCTAssertEqual(latest.count,3)
        XCTAssertEqual(latest.first?.revises,entries[1].id)
        XCTAssertEqual(latest.first?.unitID,"U02")
    }

    func testU01RequiresIndependentUnderstandingAndReading() {
        var entry = LearningEntry()
        entry.theme = LearningPlan.firstTheme
        entry.unitID = "U01"
        entry.chapter = 1
        entry.state = .independent
        entry.understanding = .init(level:.independent, note:"静的型検査と実行環境の役割を説明した")
        XCTAssertThrowsError(try entry.validate())
    }
}

extension LearningV1Tests {
    func testConfirmedCatalogAndUnstartedProgressAreIndependent() throws {
        let units = LearningPlan.units
        let summary = LearningSummary([])
        let minutes = [60,90,90,120,90,150,120,120,120,120,120,150,90,90,120,150,90,120,150,120,120,120,90,90,180,120,120,120,210,150,90,120,120,150]
        XCTAssertEqual(units.count,34)
        XCTAssertEqual(Set(units.map(\.id)).count,34)
        XCTAssertEqual(units.map(\.chapter),chapters)
        XCTAssertEqual(units.map(\.minutes),minutes)
        XCTAssertEqual(units.filter(\.required).reduce(0) { $0 + $1.minutes },3600)
        XCTAssertEqual(units.filter { !$0.required }.reduce(0) { $0 + $1.minutes },480)
        XCTAssertEqual(units.first?.action,"U01 誰が型を調べ、誰が実行するか（第1回）")
        XCTAssertEqual(summary.latest.count,0)
        XCTAssertEqual(summary.axes.map(\.known),[0,0,0,0])
        for unit in units {
            XCTAssertEqual(summary.state(for:unit),.notStarted)
            var draft = unit.draft()
            XCTAssertEqual(draft.unitID,unit.id)
            XCTAssertEqual(draft.chapter,unit.chapter)
            XCTAssertEqual(draft.theme,unit.title)
            XCTAssertNil(draft.state)
            XCTAssertEqual(draft.attendance,.unknown)
            XCTAssertNil(draft.attainedDay)
            XCTAssertTrue(draft.studiedDay.isEmpty && draft.reviewDay.isEmpty)
            try draft.validate()
            draft.state = .independent
            for skill in unit.skills {
                XCTAssertThrowsError(try draft.validate())
                let proof = LearningEntry.Evidence(level:.independent,note:"空の入力の場合に値が変わる条件を順に確認した",result:.correct)
                switch skill {
                case .understanding: draft.understanding = proof
                case .reading: draft.reading = proof
                case .implementation: draft.implementation = proof
                case .judgment: draft.judgment = proof
                }
            }
            try draft.validate()
            XCTAssertEqual(try JSONDecoder().decode(LearningEntry.self,from:JSONEncoder().encode(draft)),draft)
        }
    }

    func testExplicitUnitOnlyAndNextWorkAreReviewedWithoutAppointingAProject() throws {
        for unit in LearningPlan.units {
            var data = DevData()
            let text = "単元ID：\(unit.id)。次の作業：別の例で確かめる。"
            var draft = ReportDraft.parse(text)
            XCTAssertFalse(draft.needsProject)
            draft.confirmed = true
            try data.accept(draft)
            let item = try XCTUnwrap(data.learning?.first)
            XCTAssertEqual(item.theme,unit.title)
            XCTAssertEqual(item.unitID,unit.id)
            XCTAssertEqual(item.next,"別の例で確かめる")
            XCTAssertEqual(item.review,.unknown)
            XCTAssertTrue(data.cases.isEmpty)
            XCTAssertEqual(try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data)),data)
            XCTAssertThrowsError(try data.accept(draft))
        }
    }

    func testLaterDateMustFollowAttainmentAndAllRequiredSkillsMustBeCorrect() throws {
        var item = try XCTUnwrap(LearningPlan.unit("U01")).draft()
        item.state = .retained
        item.studiedDay = "2025-01-01"
        item.attainedDay = "2025-01-08"
        item.reviewDay = "2025-01-08"
        item.review = .done
        item.understanding = .init(level:.independent,note:"型検査が実行前に終わることを説明した",result:.correct)
        item.reading = .init(level:.independent,note:"短いコードで消える要素を指し示した",result:.correct)
        item.retention = .init(level:.independent,note:"別のコードでエラーの出所を特定した",result:.correct)
        XCTAssertThrowsError(try item.validate())
        item.reviewDay = "2025-01-09"
        try item.validate()
        item.reading.result = .partial
        XCTAssertThrowsError(try item.validate())
        item.reading.result = .correct
        item.reading.level = .hinted
        XCTAssertThrowsError(try item.validate())
    }

    func testOldUnitAndScorelessHistoryRemainReadable() throws {
        var item = LearningEntry()
        item.unitID = "old-unit"
        item.theme = "保管済みの項目"
        item.understanding = .init(level:.independent,note:"例を比較した")
        let restored = try JSONDecoder().decode([LearningEntry].self,from:JSONEncoder().encode([item]))
        XCTAssertEqual(restored,[item])
        XCTAssertEqual(LearningSummary(restored).latest,[item])
        XCTAssertEqual(LearningSummary(restored).axes.map(\.known),[0,0,0,0])
        XCTAssertThrowsError(try restored[0].validate())
    }

    func testFirstTitleWithPunctuationAndWrongInlineChapter() throws {
        var report = ReportDraft.parse("U01 誰が型を調べ、誰が実行するか。")
        report.confirmed = true
        let entry = try XCTUnwrap(report.studyEntry())
        XCTAssertEqual(entry.unitID, "U01")
        XCTAssertEqual(entry.theme, LearningPlan.firstTheme)
        report = ReportDraft.parse("学習テーマ：第3章 U01 誰が型を調べ、誰が実行するか。")
        XCTAssertThrowsError(try report.studyEntry())
    }
}

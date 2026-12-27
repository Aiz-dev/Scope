import Foundation
import XCTest
@testable import PostCore

final class LearningTests: XCTestCase {
    func testCurriculumKeepsTheFirstConfirmedIDAndDoesNotScheduleCatchup() {
        XCTAssertEqual(LearningPlan.start, "2026-12-27")
        XCTAssertEqual(LearningPlan.end, "2027-06-30")
        XCTAssertEqual(LearningPlan.chapters.count, 10)
        XCTAssertEqual(LearningPlan.required, 30)
        XCTAssertEqual(LearningPlan.advanced, 4)
        XCTAssertEqual(LearningPlan.materials, ["JS Primer", "TS Handbook", "MDN"])
        XCTAssertEqual(LearningPlan.firstUnit, "U01")
        XCTAssertEqual(LearningPlan.firstTheme, "誰が型を調べ、誰が実行するか")
        XCTAssertEqual(LearningPlan.phase(on: "2026-12-26"), .before)
        XCTAssertEqual(LearningPlan.phase(on: "2026-12-27"), .first)
        XCTAssertEqual(LearningPlan.phase(on: "2027-01-03"), .first)
        XCTAssertEqual(LearningPlan.phase(on: "2027-01-04"), .rest)
        XCTAssertEqual(LearningPlan.phase(on: "2027-01-10"), .rest)
        XCTAssertEqual(LearningPlan.phase(on: "2027-01-11"), .second)
        XCTAssertEqual(LearningPlan.phase(on: "2027-01-17"), .second)
        XCTAssertEqual(LearningPlan.phase(on: "2027-01-18"), .regular)
        XCTAssertEqual(LearningPlan.phase(on: "2027-06-30"), .regular)
        XCTAssertEqual(LearningPlan.phase(on: "2027-07-01"), .after)
    }

    func testUnconfirmedFieldsRemainUnconfirmedAndCannotProduceAnOfficialID() throws {
        var entry = LearningEntry()
        entry.theme = "　\n"
        XCTAssertThrowsError(try entry.validate())
        entry.theme = "型の絞り込み"
        entry.chapter = 4
        entry.material = "TS Handbook"
        try entry.validate()
        let data = try JSONEncoder().encode(entry)
        let copy = try JSONDecoder().decode(LearningEntry.self, from: data)
        XCTAssertEqual(copy, entry)
        XCTAssertNil(copy.state)
        XCTAssertTrue(copy.unitID.isEmpty && copy.studiedDay.isEmpty && copy.reviewDay.isEmpty)
        XCTAssertEqual(copy.attendance, .unknown)
        XCTAssertEqual(copy.review, .unknown)
        XCTAssertEqual(LearningSummary([copy]).axes.map(\.known), [0, 0, 0, 0])
        entry.unitID = "U04"
        XCTAssertThrowsError(try entry.validate())
        entry.unitID = "U01"
        XCTAssertThrowsError(try entry.validate())
        entry.unitID = ""
        entry.chapter = 0
        XCTAssertThrowsError(try entry.validate())
        entry.chapter = 11
        XCTAssertThrowsError(try entry.validate())
    }

    func testAssistedExplanationAndCodexTestsNeverCreditPersonalImplementation() throws {
        var sample = LearningEntry()
        sample.theme = "型検査"
        sample.attendance = .attended
        sample.understanding = .init(level: .hinted, note: "説明はヒントありでできた。")
        sample.practice = "01-ToDo"
        sample.implementation = .init(level: .notDone, note: "類題はCodexが実装し、テストは3件通った。")
        sample.review = .planned
        sample.next = "型検査と実行の違いを復習する。"
        sample.state = .review
        try sample.validate()
        let summary = LearningSummary([sample, sample])
        XCTAssertEqual(summary.latest.count, 1)
        XCTAssertEqual(summary.latest.first?.practice, "01-ToDo")
        XCTAssertEqual(summary.axes.map(\.known), [1, 1, 1, 1])
        XCTAssertEqual(summary.axes.map(\.achieved), [1, 0, 0, 0])
        XCTAssertEqual(summary.retained, 0)
        sample.state = .independent
        XCTAssertThrowsError(try sample.validate())
        sample.implementation.level = .ai
        XCTAssertThrowsError(try sample.validate())
        sample.implementation.level = .independent
        XCTAssertThrowsError(try sample.validate(), "AI作業との矛盾を自力扱いしない")
    }

    func testIndependentSkillNeedsPersonalEvidenceAndOnlyCreditsThatSkill() throws {
        var entry = LearningEntry()
        entry.theme = "関数"
        entry.state = .independent
        for note in ["", "  \n", "未確認", "できた", "ヒントありで正解", "テストが3件通った"] {
            entry.implementation = .init(level: .independent, note: note)
            XCTAssertThrowsError(try entry.validate(), note)
        }
        entry.implementation = .init()
        entry.reading = .init(level: .independent, note: "関数の引数が戻り値になるまでを追った")
        entry.judgment = .init(level: .hinted, note: "助言を受けて繰り返し処理よりmapを選んだ")
        try entry.validate()
        XCTAssertEqual(LearningSummary([entry]).axes.map(\.known), [0, 0, 0, 0])
        entry.implementation = .init(level: .independent, note: "入力値が空なら保存を中止する関数を書いた")
        try entry.validate()
        XCTAssertEqual(LearningSummary([entry]).axes.map(\.achieved), [0, 0, 1, 0])
        XCTAssertEqual(try JSONDecoder().decode(LearningEntry.self, from: JSONEncoder().encode(entry)), entry)
    }

    func testUnsupportedOrNegatedClaimsDoNotTurnIntoPersonalProof() {
        for claim in ["自力で実装した", "自分で説明できた。", "ヒントあり", "まだ自力で実装していない",
                      "この処理は未確認", "自力で説明する予定", "AIに委任した", "テスト3件が合格", "３件通った", "123"] {
            XCTAssertFalse(LearningEntry.Evidence(level: .independent, note: claim).personal, claim)
        }
        for proof in ["ヒントなしで型の役割を説明した", "mapの結果が新しい配列になることを説明できた",
                      "値が空のとき登録を止める処理を自力で書いた"] {
            XCTAssertTrue(LearningEntry.Evidence(level: .independent, note: proof).personal, proof)
        }
    }

    func testPlannedDatesAndAIOnlyWorkStayOutOfConfirmedPersonalResults() throws {
        var entry = LearningEntry()
        entry.theme = "先取りしたイベント処理"
        entry.chapter = 7
        entry.reviewDay = "2999-03-20"
        entry.review = .planned
        entry.implementation = .init(level: .ai, note: "AIがイベントの例を示した")
        try entry.validate()
        XCTAssertEqual(LearningSummary([entry]).axes.map(\.known), [0, 0, 0, 1])
        XCTAssertEqual(LearningSummary([entry]).axes.map(\.achieved), [0, 0, 0, 0])
        entry.review = .done
        XCTAssertThrowsError(try entry.validate())
        entry.reviewDay = ""
        entry.studiedDay = "2999-03-19"
        XCTAssertThrowsError(try entry.validate())
    }

    func testChangingReviewStatusNeverTurnsAPlanIntoAnObservedDay() throws {
        var planned = LearningEntry()
        planned.theme = "イベント"
        planned.review = .planned
        planned.studiedDay = "2026-05-01"
        planned.reviewDay = "2026-05-02"
        var observed = planned.revision()
        observed.selectReview(.planned)
        XCTAssertEqual(observed.reviewDay, planned.reviewDay)
        observed.selectReview(.done)
        XCTAssertEqual(observed.reviewDay, "")
        XCTAssertEqual(planned.reviewDay, "2026-05-02")
        observed.state = .retained
        observed.understanding = .init(level: .independent, note: "イベントの発火条件を説明した")
        observed.retention = .init(level: .independent, note: "別の画面でクリック処理を実装した")
        XCTAssertThrowsError(try observed.validate())
        observed.reviewDay = "2026-05-03"
        try observed.validate()
        observed.selectReview(.planned)
        XCTAssertEqual(observed.reviewDay, "")
    }

    func testRetentionNeedsDatedLaterIndependentEvidence() throws {
        var entry = LearningEntry()
        entry.theme = "配列"
        entry.state = .retained
        entry.understanding = .init(level: .independent, note: "mapが元の配列を変えないことを説明した")
        entry.review = .done
        entry.retention = .init(level: .independent, note: "別の配列で変換の結果を予測した")
        XCTAssertThrowsError(try entry.validate())
        entry.studiedDay = "2026-04-30"
        for invalid in ["", "2026-04-31", "2026-04-29", "2026-04-30", "2026-5-1", "2999-01-01"] {
            entry.reviewDay = invalid
            XCTAssertThrowsError(try entry.validate(), invalid)
        }
        entry.reviewDay = "2026-05-01"
        entry.retention.level = .hinted
        XCTAssertThrowsError(try entry.validate())
        entry.retention.level = .independent
        entry.review = .planned
        XCTAssertThrowsError(try entry.validate())
        entry.review = .done
        try entry.validate()
        XCTAssertEqual(LearningSummary([entry]).retained, 1)
        entry.retention.note = ""
        XCTAssertThrowsError(try entry.validate())
        XCTAssertEqual(LearningSummary([entry]).retained, 0, "不正な保存済み記録も達成にしない")
    }

    func testAppendPreservesHistoryAndUsesLatestPerThemeOrConfirmedUnit() throws {
        var first = LearningEntry()
        first.theme = "型検査"
        first.state = .notStarted
        first.attendance = .notStarted
        try first.validate()
        var second = LearningEntry()
        second.theme = " 型検査\n"
        second.state = .learning
        second.attendance = .attended
        second.unitID = "U01"
        try second.validate()
        var third = second.revision()
        third.theme = "誰が型を調べ、誰が実行するか"
        third.understanding = .init(level: .independent, note: "型を調べるのはTSで、動かすのはJS実行環境だと説明した")
        third.state = .independent
        // Curriculum v1.0 requires both understanding and reading for U01.
        XCTAssertThrowsError(try third.validate())
        third.understanding.result = .correct
        third.reading = .init(level: .independent, note: "型注釈が消えた後の出力を追った", result: .correct)
        try third.validate()
        XCTAssertNotEqual(second.id, third.id)
        var other = LearningEntry()
        other.theme = "エラー処理"
        var correction = other.revision()
        correction.theme = "例外処理"
        let history = [first, other, second, third, correction]
        let copy = try JSONDecoder().decode([LearningEntry].self, from: JSONEncoder().encode(history))
        XCTAssertEqual(copy, history)
        XCTAssertEqual(LearningEntry.latest(in: copy), [correction, third])
        XCTAssertEqual(LearningSummary(copy).axes.map(\.achieved), [1, 1, 0, 0])
        XCTAssertEqual(LearningEntry.State.allCases.map(\.rawValue), ["未履修", "学習中", "自力到達", "定着確認済み", "要復習"])
    }
}

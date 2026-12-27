import Foundation
import XCTest
@testable import PostCore

final class LearningAttributionTests: XCTestCase {
    func testQualifiedClaimsDoNotEarnPersonalCredit() throws {
        let cases = [
            ("解答を参照して、自分で値を返す関数を実装した", "解答参照"),
            ("解答参照、自力で値を返す関数を実装した", "解答参照"),
            ("支援ありで、自分で値を返す関数を実装した", "支援あり"),
            ("自分で値を返す関数を実装した、ただし未実行", "動作未確認"),
            ("自分で値を返す関数を実装したが未実行", "動作未確認")
        ]
        for (claim, expected) in cases {
            var draft = ReportDraft.parse("単元ID：U06。" + claim + "。")
            XCTAssertFalse(draft.candidates.contains { $0.kind == .implemented }, claim)
            var data = DevData()
            draft.confirmed = true
            try data.accept(draft)
            let entry = try XCTUnwrap(data.learning?.first)
            XCTAssertEqual(entry.implementation.level.rawValue,expected,claim)
            XCTAssertEqual(LearningSummary([entry]).axes[2].achieved,0,claim)
            XCTAssertNil(entry.implementation.result)
            XCTAssertFalse(entry.implementation.personal)
            XCTAssertEqual(try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data)),data)
        }
    }

    func testUnsupportedClaimsAtDirectEntry() throws {
        for note in ["解答を参照して関数を書いた","支援ありで型を説明した","関数を実装したが未実行",
                     "模範解答を見て関数を書いた","関数を書いたがまだ実行していない"] {
            let evidence = LearningEntry.Evidence(level:.independent,note:note,result:.correct)
            XCTAssertFalse(evidence.personal,note)
            var entry = try XCTUnwrap(LearningPlan.unit("U06")).draft()
            entry.implementation = evidence
            XCTAssertThrowsError(try entry.validate(),note)
        }
    }

    func testScoreAndAuthorshipAreSeparateForAConfirmedUnit() throws {
        var draft = ReportDraft.parse("単元ID：U06。自分で値を返す関数を実装した。")
        var data = DevData()
        draft.confirmed = true
        try data.accept(draft)
        var entry = try XCTUnwrap(data.learning?.first)
        XCTAssertEqual(entry.implementation.level,.independent)
        XCTAssertNil(entry.implementation.result)
        XCTAssertEqual(LearningSummary([entry]).axes[2].achieved,0)
        XCTAssertEqual(LearningSummary([entry]).axes[2].known,0)
        entry.implementation.result = .correct
        XCTAssertEqual(LearningSummary([entry]).axes[2].achieved,1)
        entry.implementation.result = .incorrect
        XCTAssertEqual(LearningSummary([entry]).axes[2].achieved,0)
    }

    func testEditingTheCategoryOrTextCannotDropSourceQualifiers() throws {
        for claim in ["解答を参照して、自分で値を返す関数を実装した",
                      "支援ありで、自分で値を返す関数を実装した",
                      "自分で値を返す関数を実装した、未実行"] {
            var draft = ReportDraft.parse("単元ID：U06。" + claim + "。")
            let idx = try XCTUnwrap(draft.candidates.firstIndex { $0.source.contains("実装した") })
            draft.candidates[idx].kind = .implemented
            draft.candidates[idx].included = true
            draft.candidates[idx].value = "自分で値を返す関数を実装した"
            draft.confirmed = true
            var store = DevData()
            XCTAssertThrowsError(try store.accept(draft), claim)
            XCTAssertEqual(store,DevData())
        }
    }

    func testExplanationSupportAndPermittedDocumentationAreDistinct() throws {
        for (description, expected) in [
            ("支援ありで、自分で関数の戻り値を説明した","支援あり"),
            ("解答を参照して、自分で関数の戻り値を説明した","解答参照"),
            ("公式資料を参照して、自分で関数の戻り値を説明した","自力"),
            ("解答を参照せず、自分で関数の戻り値を説明した","自力")
        ] {
            var draft = ReportDraft.parse("単元ID：U06。" + description + "。")
            draft.confirmed = true
            var store = DevData()
            try store.accept(draft)
            var item = try XCTUnwrap(store.learning?.first)
            XCTAssertEqual(item.understanding.level.rawValue,expected,description)
            XCTAssertNil(item.understanding.result,description)
            XCTAssertEqual(LearningSummary([item]).axes[1].achieved,0,description)
            item.understanding.result = .correct
            XCTAssertEqual(LearningSummary([item]).axes[1].achieved,expected == "自力" ? 1 : 0,description)
        }
    }

    func testLegacyEvidenceAndDetailedClassificationsRemainReadable() throws {
        let old = Data(#"{"level":"ヒントあり","note":"過去の記録"}"#.utf8)
        let legacy = try JSONDecoder().decode(LearningEntry.Evidence.self,from:old)
        XCTAssertEqual(legacy,.init(level:.hinted,note:"過去の記録"))
        for (level,coarse) in [(LearningEntry.Level.reference,"ヒントあり"),(.assisted,"ヒントあり"),(.untested,"未確認")] {
            var item = try XCTUnwrap(LearningPlan.unit("U06")).draft()
            item.implementation = .init(level:level,note:"関数を書いた")
            try item.validate()
            let encoded = try JSONEncoder().encode(item.implementation)
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with:encoded) as? [String:String])
            XCTAssertEqual(object["level"],coarse)
            XCTAssertEqual(object["support"],level.rawValue)
            XCTAssertEqual(try JSONDecoder().decode(LearningEntry.Evidence.self,from:encoded),item.implementation)
            item.implementation.result = .correct
            if level == .untested { XCTAssertThrowsError(try item.validate()) }
            else { try item.validate() }
            XCTAssertEqual(LearningSummary([item]).axes[2].achieved,0)
        }
    }
}

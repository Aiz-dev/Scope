import XCTest
@testable import PostCore

final class ReportTests:XCTestCase {
    let example = "型検査の授業を受けた。説明はヒントありでできた。01-ToDoの類題はCodexが実装し、テストは3件通った。自分ではまだ実装していない。次回、型検査と実行の違いを復習する。"

    func testApprovedReportNeedsConfirmationAndIsIdempotent() throws {
        var state = DevData()
        var draft = ReportDraft.parse(example)
        XCTAssertEqual(draft.original,example)
        XCTAssertTrue(draft.candidates.allSatisfy { example.contains($0.source) })
        XCTAssertThrowsError(try state.accept(draft))
        XCTAssertEqual(state,DevData())
        draft.confirmed = true
        try state.accept(draft)
        let snapshot = state
        let item = try XCTUnwrap(state.learning?.first)
        XCTAssertEqual(item.theme,"型検査")
        XCTAssertEqual(item.attendance,.attended)
        XCTAssertEqual(item.understanding.level,.hinted)
        XCTAssertEqual(item.implementation.level,.notDone)
        XCTAssertEqual(item.review,.planned)
        XCTAssertTrue(item.next.contains("型検査と実行の違い"))
        XCTAssertEqual(item.practice,"01-ToDo")
        XCTAssertEqual([item.unitID,item.studiedDay,item.reviewDay],["","",""])
        XCTAssertNil(item.state)
        XCTAssertEqual(LearningSummary(state.learning ?? []).axes.map(\.achieved),[1,0,0,0])
        XCTAssertEqual(state.reports?.first?.original,example)
        XCTAssertFalse(state.reports!.first!.selected.contains { $0.value.contains("3件") })
        XCTAssertThrowsError(try state.accept(draft))
        var copy = ReportDraft.parse("  "+example+"\n"); copy.confirmed = true
        XCTAssertThrowsError(try state.accept(copy))
        XCTAssertEqual(state,snapshot)
    }

    func testDifferentContextsWithinOneSentenceAndExcludedOrEditedFields() throws {
        var state = DevData()
        var draft = ReportDraft.parse("型検査の授業を受け、説明はヒントあり、実装はCodexが担当、次回は復習する。")
        let theme = try XCTUnwrap(draft.candidates.firstIndex { $0.kind == .theme })
        draft.candidates[theme].value = "型検査と実行"
        let hint = try XCTUnwrap(draft.candidates.firstIndex { $0.kind == .hint })
        draft.candidates[hint].included = false
        draft.confirmed = true
        try state.accept(draft)
        let entry = try XCTUnwrap(state.learning?.first)
        XCTAssertEqual(entry.theme,"型検査と実行")
        XCTAssertEqual(entry.understanding.level,.unknown)
        XCTAssertFalse(entry.implementation.personal)
        XCTAssertEqual(entry.review,.planned)
        XCTAssertTrue(state.reports!.first!.original.contains("ヒントあり"))
    }

    func testMixedProjectReportNoPartialWritesAndManualChangesAreRetained() throws {
        var state = DevData()
        let report = "学習テーマ：型検査。開発ログ：方針を比較した。段階：設計。完了条件：本人が説明する。次の作業：構造を図にする。判断待ち：必須か任意か。"
        var draft = ReportDraft.parse(report)
        draft.confirmed = true
        XCTAssertThrowsError(try state.accept(draft))
        XCTAssertEqual(state,DevData())
        draft.project = "scope"
        try state.accept(draft)
        XCTAssertEqual(state.cases["scope"]?.stage,"設計")
        XCTAssertEqual(state.cases["scope"]?.decision,"必須か任意か")
        XCTAssertEqual(state.cases["scope"]?.acceptance,"本人が説明する")
        XCTAssertEqual(state.cases["scope"]?.proposedNext,"構造を図にする")
        XCTAssertEqual(state.reports?.first?.project,"scope")
        XCTAssertEqual(state.learning?.first?.theme,"型検査")
        XCTAssertNil(state.learning?.first?.state)
        XCTAssertEqual(state.learning?.first?.attendance,.unknown)
    }

    func testUncertainNegatedAIAndNumericalResultsNeverProveAchievement() throws {
        for text in ["たぶんできたかも。","授業は未確認。","Codexが3件のテストに合格した。","AIが自力で実装した。","履修していない。","型検査の授業を受けていない。","型検査の授業を受けたか未確認。"] {
            let draft = ReportDraft.parse(text)
            XCTAssertFalse(draft.candidates.isEmpty)
            XCTAssertFalse(draft.candidates.contains { $0.included && [.attendance,.implemented,.explain].contains($0.kind) },text)
        }
    }

    func testCancelledAndInterruptedImportWritesNothingThenReopensExactlyOnce() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:url) }
        var draft = ReportDraft.parse(example)
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
        draft.confirmed = true
        XCTAssertThrowsError(try DevArchive.commit(at:url,from:DevData()) { data in
            try data.accept(draft)
            throw CocoaError(.fileWriteOutOfSpace)
        })
        XCTAssertFalse(FileManager.default.fileExists(atPath:url.path))
        let once = try DevArchive.commit(at:url,from:DevData()) { try $0.accept(draft) }
        XCTAssertThrowsError(try DevArchive.commit(at:url,from:once) { try $0.accept(draft) })
        XCTAssertEqual(try DevArchive.read(url),once)
        XCTAssertEqual(once.reports?.count,1)
    }
}

extension ReportTests {
    func testUncertainAttendanceDoesNotBecomeStudiedAfterReview() throws {
        for phrase in ["型検査の授業を受けたい。","型検査の授業を受けた？","型検査の講義を受ける予定。","型検査の授業を受けたかもしれない。","型検査の授業を受けよう。","型検査の授業を受けたかどうかは不明。"] {
            var draft = ReportDraft.parse("学習テーマ：型検査。"+phrase)
            draft.confirmed = true
            var data = DevData()
            try data.accept(draft)
            XCTAssertEqual(LearningSummary(data.learning ?? []).axes.map(\.achieved),[0,0,0,0],phrase)
            XCTAssertEqual(data.learning?.first?.attendance,.unknown,phrase)
        }
    }
    func testAttributionAndSupportCarryAcrossCommaButNotAcrossSubjects() throws {
        for (phrase,expected) in [
            ("ヒントをもらい、自分で型検査の役割を説明した。",LearningEntry.Level.hinted),
            ("ヒントなしで、自分で型検査の役割を説明した。",.independent),
            ("自力で型検査の役割を説明した。",.independent),
            ("Codexが型検査の役割を説明した。",.unknown)
        ] {
            var draft = ReportDraft.parse("学習テーマ：型検査。"+phrase)
            draft.confirmed = true
            var data = DevData()
            try data.accept(draft)
            XCTAssertEqual(data.learning?.first?.understanding.level,expected,phrase)
            XCTAssertEqual(LearningSummary(data.learning ?? []).axes.map(\.achieved),[0,expected == .independent ? 1:0,0,0],phrase)
        }
    }
    func testGeneratedCodeWithObjectBetweenSubjectAndVerbIsNeverPersonal() {
        for phrase in ["Codexが入力チェックを実装した","Codex生成コードのテスト3件が通った","AIが配列の処理を書いた","Codex に入力チェックの実装を依頼した","AI によるテストが３件通った","AIが実装したコードを自分で実装したと報告した"] {
            var entry = LearningEntry()
            entry.theme = "型検査"
            entry.implementation = .init(level:.independent,note:phrase)
            XCTAssertThrowsError(try entry.validate(),phrase)
            XCTAssertEqual(LearningSummary([entry]).axes.map(\.achieved),[0,0,0,0],phrase)
        }
    }
}

extension ReportTests {
    func testRetiredProjectReportsStayReadableAndNeverReattachToNewNamesake() throws {
        let original = ProjectPlan(name:"案件A")
        var library = ProjectLibrary(plans:[original])
        var draft = ReportDraft.parse("開発ログ：画面を比較した。段階：設計。")
        draft.project = original.identity; draft.confirmed = true
        var archive = DevData()
        try archive.accept(draft)
        let record = try XCTUnwrap(archive.reports?.first)
        var rename = original
        rename.name = "案件B"
        try library.save(rename,replacing:original.id,launch:false,records:[])
        let renamed = try XCTUnwrap(library.plan(rename.id))
        XCTAssertEqual(record.project,renamed.identity)
        library.remove(renamed.id)
        archive.retire(renamed)
        try library.save(ProjectPlan(name:"案件A"),replacing:nil,launch:false,records:[])
        XCTAssertNil(archive.cases[original.identity])
        XCTAssertNil(archive.reports?.first?.project)
        XCTAssertEqual(archive.reports?.first?.original,record.original)
        XCTAssertEqual(archive.reports?.first?.selected,record.selected)
        XCTAssertEqual(archive.reports?.first?.previousProject,"案件B")
        XCTAssertNotEqual(archive.reports?.first?.project,library.plans.first?.identity)
    }
}

extension ReportTests {
    func testPunctuationInsideTitleAndCriterionPreservedUntilNextLabel() throws {
        let input = "学習テーマ：誰が型を調べ、誰が実行するか。完了条件：型を定義し、テストを通す、段階：設計。"
        var draft = ReportDraft.parse(input)
        draft.confirmed = true; draft.project = "project"
        var store = DevData()
        try store.accept(draft)
        XCTAssertEqual(store.learning?.first?.theme,LearningPlan.firstTheme)
        XCTAssertEqual(store.cases["project"]?.acceptance,"型を定義し、テストを通す")
        XCTAssertEqual(store.cases["project"]?.stage,"設計")
    }
    func testFollowupReviewDoesNotEraseEarlierEvidenceOrInventProof() throws {
        var store = DevData()
        for text in [example,"学習テーマ：型検査。復習予定：再説明。"] {
            var draft = ReportDraft.parse(text); draft.confirmed = true
            try store.accept(draft)
        }
        let study = LearningSummary(store.learning ?? [])
        XCTAssertEqual(study.histories.count,1)
        XCTAssertEqual(study.histories.first?.count,2)
        let item = try XCTUnwrap(study.latest.first)
        XCTAssertEqual(item.attendance,.attended)
        XCTAssertEqual(item.practice,"01-ToDo")
        XCTAssertEqual(item.understanding.level,.hinted)
        XCTAssertEqual(item.implementation.level,.notDone)
        XCTAssertEqual(item.next,"再説明")
        XCTAssertEqual(study.axes.map(\.achieved),[1,0,0,0])
    }
}

extension ReportTests {
    func testProposedNextRetainsAttributionEvenAfterManualPromotion() throws {
        for phrase in ["Codexが入力チェックを実装する","未確認","AIに依頼する実装","Codex にロジックを実装してもらう"] {
            var draft = ReportDraft.parse("段階：設計。次の作業："+phrase+"。")
            draft.project = "scope"; draft.confirmed = true
            var store = DevData()
            try store.accept(draft)
            XCTAssertNil(store.cases["scope"]?.proposedNext,phrase)
            let i = try XCTUnwrap(draft.candidates.firstIndex { $0.source.contains(phrase) })
            draft.candidates[i].kind = .next; draft.candidates[i].included = true
            var retry = DevData()
            XCTAssertThrowsError(try retry.accept(draft))
            XCTAssertEqual(retry,DevData())
        }
        var personal = ReportDraft.parse("次の作業：Codexの成果を自分で確認する。")
        personal.project = "scope"; personal.confirmed = true
        var store = DevData(); try store.accept(personal)
        XCTAssertEqual(store.cases["scope"]?.proposedNext,"Codexの成果を自分で確認する")
    }
}

extension ReportTests {
    func testSeparateSupportForExplanationAndImplementation() throws {
        for (text,understanding,implementation) in [
            ("ヒントをもらい、自分で配列を変換する関数を実装できた",LearningEntry.Level.unknown,LearningEntry.Level.hinted),
            ("説明はヒントあり、実装はヒントなしで自分で配列を変換する関数を書いた",.hinted,.independent)
        ] {
            var draft = ReportDraft.parse("学習テーマ：配列。"+text+"。")
            draft.confirmed = true
            var state = DevData(); try state.accept(draft)
            let item = try XCTUnwrap(state.learning?.first)
            XCTAssertEqual(item.understanding.level,understanding)
            XCTAssertEqual(item.implementation.level,implementation)
            XCTAssertEqual(LearningSummary([item]).axes.map(\.achieved),[0,0,implementation == .independent ? 1:0,0])
        }
    }
}

extension ReportTests {
    func testUnconfirmedOrHintedSourceCannotBecomeProofByChangingTheCategory() throws {
        for (clause,initial,promoted) in [
            ("ヒントをもらい、自分で配列を変換する関数を実装できた。",ReportKind.implementationHint,ReportKind.implemented),
            ("ヒントをもらい、自分で型検査の役割を説明した。",.hint,.explain),
            ("型検査の授業を受けた？",.unclear,.attendance),
            ("型検査の授業を受けたい。",.unclear,.attendance),
            ("Codexが入力チェックを実装した。",.ai,.implemented)
        ] {
            var draft = ReportDraft.parse("学習テーマ：型検査。"+clause)
            let i = try XCTUnwrap(draft.candidates.firstIndex { $0.kind == initial })
            draft.candidates[i].kind = promoted
            draft.candidates[i].included = true
            draft.confirmed = true
            var data = DevData()
            XCTAssertThrowsError(try data.accept(draft),clause)
            XCTAssertEqual(data,DevData(),clause)
        }
    }
}

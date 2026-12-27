import Foundation
import XCTest
@testable import PostCore

final class LearningHistoryTests: XCTestCase {
    private var credited: LearningEntry {
        var row = LearningPlan.units[0].draft()
        row.studiedDay = "2025-02-01"
        row.attendance = .attended
        row.understanding = .init(level:.independent,note:"型検査を行うタイミングを説明した",result:.correct)
        row.reading = .init(level:.independent,note:"型注釈が消えても実行される命令を追った",result:.correct)
        row.implementation = .init(level:.independent,note:"空の入力を弾く分岐を書いた",result:.correct)
        row.review = .done
        row.reviewDay = "2025-02-02"
        row.retention = .init(level:.independent,note:"別のコードの型エラーを説明した",result:.correct)
        row.state = .retained
        return row
    }

    // This wire-format fixture also runs against the original Build 33.
    func testDeletedSourceAndNextOnlyReportDoNotKeepCreditOnReload() throws {
        let source = credited
        var child = source.revision()
        child.next = "型注釈を外したときの違いを説明する"
        let data = try JSONEncoder().encode([source,child])
        var rows = try XCTUnwrap(JSONSerialization.jsonObject(with:data) as? [[String:Any]])
        rows[0]["deletedAt"] = 1.0
        let restored = try JSONDecoder().decode([LearningEntry].self,from:JSONSerialization.data(withJSONObject:rows))
        let summary = LearningSummary(restored)
        XCTAssertEqual(summary.histories.first?.count,1)
        XCTAssertEqual(summary.latest.first?.next,child.next)
        XCTAssertEqual(summary.axes.map(\.known),[0,0,0,0])
        XCTAssertEqual(summary.retained,0)
        XCTAssertNotEqual(summary.state(for:LearningPlan.units[0]),.retained)
    }
}

extension LearningHistoryTests {
    private func roundTrip(_ data: DevData) throws -> DevData {
        try JSONDecoder().decode(DevData.self, from:JSONEncoder().encode(data))
    }

    func testEditDeleteRestoreAllAxesAndKeepReportLinkAndLocalData() throws {
        let original = credited
        let reports = [ConfirmedReport(original:"元の報告", selected:[],project:"P",learningID:original.id)]
        var data = DevData(personal:PersonalTasks(),activeTodo:"ongoing",learning:[original],
                           reports:reports,planCheckpoint:Data([1]),toolsCheckpoint:Data([2]))
        let originalArchive = data
        var edit = original
        edit.attendance = .notStarted
        edit.understanding = .init(level:.hinted)
        edit.implementation = .init(level:.assisted)
        edit.selectReview(.planned)
        edit.retention = .init()
        edit.state = .review
        try data.changeLearning(.edit(original,edit))
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.axes.map(\.achieved),[0,0,0,0])
        XCTAssertEqual(summary.axes.map(\.known),[1,1,1,1])
        XCTAssertEqual(summary.state(for:LearningPlan.units[0]),.review)
        let active = try XCTUnwrap(summary.latest.first)
        XCTAssertEqual(active.id,original.id)
        try data.changeLearning(.delete(active))
        data = try roundTrip(data)
        let gone = LearningSummary(data.learning ?? [])
        XCTAssertEqual(gone.latest.count,0)
        XCTAssertEqual(gone.state(for:LearningPlan.units[0]),.notStarted)
        XCTAssertEqual(gone.axes.map(\.known),[0,0,0,0])
        let removed = try XCTUnwrap(data.deletedLearning?.first)
        XCTAssertEqual(removed.id,original.id)
        XCTAssertEqual(removed.state,.review)
        try data.changeLearning(.restore(removed))
        let reloaded = try roundTrip(data)
        XCTAssertTrue(reloaded.deletedLearning?.isEmpty ?? true)
        XCTAssertEqual(LearningSummary(reloaded.learning ?? []).axes,summary.axes)
        XCTAssertEqual(reloaded.learning?.first?.id,original.id)
        var protected = reloaded
        protected.learning = originalArchive.learning
        XCTAssertEqual(protected,originalArchive)
    }

    func testDeletingRenamedMiddleAndRestoringInAnyOrderKeepsOneHistory() throws {
        let a = LearningEntry(theme:"基礎")
        var b = a.revision(); b.theme = "中間"
        var c = b.revision(); c.theme = "最新"
        var data = DevData(learning:[a,b,c])
        try data.changeLearning(.delete(b))
        XCTAssertEqual(LearningEntry.histories(in:data.learning ?? []).map { $0.map(\.id) },[[a.id,c.id]])
        try data.changeLearning(.delete(a))
        let other = LearningEntry(theme:"新しいテーマ")
        try data.addLearning(other)
        data = try roundTrip(data)
        for id in [b.id,a.id] {
            try data.changeLearning(.restore(XCTUnwrap(data.deletedLearning?.first { $0.id == id })))
        }
        XCTAssertEqual(data.learning?.map(\.id),[a.id,b.id,c.id,other.id])
        XCTAssertEqual(LearningSummary(data.learning ?? []).latest.map(\.id),[other.id,c.id])
    }

    func testDeleteAndRestoreLatestRevealsPriorEvidenceAndDoesNotReplaceLaterRecords() throws {
        let a = credited
        var b = a.revision(); b.state = .learning; b.implementation = .init(level:.hinted)
        var data = DevData(learning:[a,b])
        try data.changeLearning(.delete(b))
        let trash = try XCTUnwrap(data.deletedLearning?.first)
        XCTAssertEqual(LearningSummary(data.learning ?? []).retained,1)
        var c = a.revision()
        c.state = .review; c.next = "確認する"
        try data.addLearning(c)
        try data.changeLearning(.restore(trash))
        XCTAssertEqual(LearningSummary(data.learning ?? []).latest.first?.id,c.id)
        XCTAssertEqual(LearningSummary(data.learning ?? []).retained,0)
        XCTAssertEqual(data.learning?.map(\.id),[a.id,b.id,c.id])
        XCTAssertThrowsError(try data.changeLearning(.restore(trash)))
    }

    func testEditSourcePropagatesOnlyInheritedEvidenceAcrossFollowUps() throws {
        let a = credited
        var b = a.revision(); b.next = "型注釈の付いた関数を試す"
        b.implementation = .init(level:.independent,note:"分岐に応じて値を返す関数を書いた",result:.correct)
        var c = b.revision(); c.practice = "関数の入力"
        var data = DevData(learning:[a,b,c])
        var edited = a
        edited.understanding = .init(level:.hinted)
        edited.implementation = .init(level:.assisted)
        edited.state = .review
        try data.changeLearning(.edit(a,edited))
        var summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.axes.map(\.achieved),[1,0,1,1])
        XCTAssertEqual(summary.retained,0)
        XCTAssertEqual(summary.latest.first?.next,b.next)
        try data.changeLearning(.delete(XCTUnwrap(summary.histories.first?.first)))
        data = try roundTrip(data)
        summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.axes.map(\.achieved),[0,0,1,0])
        XCTAssertEqual(summary.latest.first?.implementation,b.implementation)
        XCTAssertEqual(summary.latest.first?.practice,c.practice)
        XCTAssertEqual(summary.latest.first?.id,c.id)
        try data.changeLearning(.restore(XCTUnwrap(data.deletedLearning?.first)))
        XCTAssertEqual(LearningSummary(data.learning ?? []).axes.map(\.achieved),[1,0,1,1])
    }

    func testReportAfterDeletionCannotCopyCreditAndReimportCannotReviveRecord() throws {
        let a = credited
        var data = DevData(learning:[a])
        var next = ReportDraft.parse("単元ID：U01。次の作業：型を説明する。")
        next.confirmed = true
        try data.accept(next)
        let firstReport = try XCTUnwrap(data.reports?.first)
        try data.changeLearning(.delete(a))
        XCTAssertEqual(LearningSummary(data.learning ?? []).axes.map(\.known),[0,0,0,0])
        let child = try XCTUnwrap(LearningSummary(data.learning ?? []).latest.first)
        try data.changeLearning(.delete(child))
        XCTAssertThrowsError(try data.accept(next))
        var second = ReportDraft.parse("単元ID：U01。次の作業：型を例で比較する。")
        second.confirmed = true
        try data.accept(second)
        let active = try XCTUnwrap(LearningSummary(data.learning ?? []).latest.first)
        XCTAssertNil(active.revises)
        XCTAssertEqual(active.attendance,.unknown)
        let trash = try XCTUnwrap(data.deletedLearning)
        for item in trash { try data.changeLearning(.restore(item)) }
        XCTAssertEqual(LearningSummary(data.learning ?? []).latest.first?.id,active.id)
        XCTAssertEqual(LearningSummary(data.learning ?? []).retained,0)
        XCTAssertEqual(data.reports?.first,firstReport)
        XCTAssertEqual(data.reports?.first?.learningID,child.id)
    }

    func testStaleEditorInvalidIdentityAndStaleAppendCannotOverwriteCorrection() throws {
        let source = credited
        var data = DevData(learning:[source])
        var edit = source; edit.next = "比較する"
        let stale = source.revision()
        try data.changeLearning(.edit(source,edit))
        let after = data
        XCTAssertThrowsError(try data.changeLearning(.edit(source,source)))
        XCTAssertThrowsError(try data.changeLearning(.delete(source)))
        XCTAssertThrowsError(try data.addLearning(stale))
        let current = try XCTUnwrap(data.learning?.first)
        var invalid = current; invalid.id = UUID()
        XCTAssertThrowsError(try data.changeLearning(.edit(current,invalid)))
        invalid = current; invalid.revises = current.id
        XCTAssertThrowsError(try data.changeLearning(.edit(current,invalid)))
        invalid = current; invalid.understanding = .init(level:.hinted)
        XCTAssertThrowsError(try data.changeLearning(.edit(current,invalid)))
        XCTAssertThrowsError(try data.changeLearning(.restore(current)))
        XCTAssertEqual(data,after)
        try data.changeLearning(.delete(current))
        XCTAssertThrowsError(try data.changeLearning(.delete(current)))
        XCTAssertThrowsError(try data.addLearning(current.revision()))
        XCTAssertThrowsError(try data.addLearning(current))
    }

    func testArchiveRoundTripAndCompetingWindowPreserveFilesAndReports() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:root) }
        let file = root.appendingPathComponent("scope-dev-v1.json")
        let fixtures = ["posts.json":Data("メモ".utf8),"scope-days-v1.json":Data("日報".utf8),"attachment":Data([1,2,3])]
        for (name,bytes) in fixtures { try bytes.write(to:root.appendingPathComponent(name)) }
        let source = credited
        let reports = [ConfirmedReport(original:"原文",selected:[],project:nil,learningID:source.id)]
        let initial = DevData(learning:[source],reports:reports)
        try JSONEncoder().encode(initial).write(to:file)
        let opened = try DevArchive.read(file)
        var edited = source; edited.next = "理解を確認する"
        let updated = try DevArchive.commit(at:file,from:opened) { try $0.changeLearning(.edit(source,edited)) }
        XCTAssertThrowsError(try DevArchive.commit(at:file,from:opened) { try $0.changeLearning(.delete(source)) })
        let current = try XCTUnwrap(updated.learning?.first)
        try DevArchive.commit(at:file,from:updated) { try $0.changeLearning(.delete(current)) }
        let removed = try DevArchive.read(file)
        let recover = try XCTUnwrap(removed.deletedLearning?.first)
        try DevArchive.commit(at:file,from:removed) { try $0.changeLearning(.restore(recover)) }
        let restored = try DevArchive.read(file)
        XCTAssertEqual(restored.reports,reports)
        XCTAssertEqual(restored.learning?.first?.next,edited.next)
        for (name,bytes) in fixtures { XCTAssertEqual(try Data(contentsOf:root.appendingPathComponent(name)),bytes) }
    }
}

extension LearningHistoryTests {
    func testEditingAnInheritedRowDuringDeletionKeepsItsOwnNewFieldsAfterRestoringParent() throws {
        let parent = credited
        var child = parent.revision()
        child.next = "違いを説明する"
        var data = DevData(learning:[parent,child])
        try data.changeLearning(.delete(parent))
        let reduced = try XCTUnwrap(LearningEntry.latest(in:data.learning ?? []).first)
        var corrected = reduced
        corrected.implementation = .init(level:.assisted,note:"支援あり")
        corrected.next = "型検査を先に行う"
        try data.changeLearning(.edit(reduced,corrected))
        data = try roundTrip(data)
        try data.changeLearning(.restore(XCTUnwrap(data.deletedLearning?.first)))
        let restored = LearningSummary(data.learning ?? [])
        XCTAssertEqual(restored.axes.map(\.achieved),[1,1,0,1])
        XCTAssertEqual(restored.latest.first?.next,corrected.next)
        XCTAssertEqual(restored.latest.first?.id,child.id)
    }

    func testBadLegacyEntryIsRestorableWithoutCountingAndDuplicateIdentityIsRejected() throws {
        var invalid = credited
        invalid.understanding.level = .hinted
        var data = DevData(learning:[invalid])
        try data.changeLearning(.delete(invalid))
        try data.changeLearning(.restore(XCTUnwrap(data.deletedLearning?.first)))
        XCTAssertEqual(LearningSummary(data.learning ?? []).retained,0)
        XCTAssertEqual(LearningSummary(data.learning ?? []).axes.map(\.known),[0,0,0,0])
        var malformed = DevData(learning:[invalid,invalid])
        let before = malformed
        XCTAssertThrowsError(try malformed.changeLearning(.delete(invalid)))
        XCTAssertEqual(malformed,before)
    }

    func testUndoNeverMovesAParentBeforeAVisibleLaterRevision() throws {
        let first = credited
        var middle = first.revision()
        middle.state = .learning
        middle.understanding = .init(level:.hinted)
        var child = middle.revision()
        child.next = "自分で説明する"
        var data = DevData(learning:[first,middle,child])
        let previouslyOpened = child.revision()
        try data.changeLearning(.delete(middle))
        XCTAssertThrowsError(try data.addLearning(previouslyOpened))
        let inherited = LearningSummary(data.learning ?? [])
        XCTAssertEqual(inherited.retained,1)
        XCTAssertEqual(inherited.latest.first?.id,child.id)
        XCTAssertEqual(inherited.latest.first?.next,child.next)
        let saved = try XCTUnwrap(data.deletedLearning?.first)
        try data.changeLearning(.restore(saved))
        let restored = LearningSummary(data.learning ?? [])
        XCTAssertEqual(restored.retained,0)
        XCTAssertEqual(restored.axes.map(\.achieved),[1,0,1,1])
        XCTAssertEqual(restored.latest.first?.id,child.id)
    }
}

extension LearningHistoryTests {
    private func confirmed(_ text: String) -> ReportDraft {
        var report = ReportDraft.parse(text)
        report.confirmed = true
        return report
    }

    func testTwoReportsExplicitlyConfirmingTheSameAttendanceAreIndependent() throws {
        var data = DevData()
        try data.accept(confirmed("型検査の授業を受けた。"))
        try data.accept(confirmed("型検査の講義を受けた。"))
        let first = try XCTUnwrap(data.learning?.first)
        let reports = try XCTUnwrap(data.reports)
        XCTAssertEqual(reports.count,2)
        XCTAssertEqual(data.learning?.last?.revises,first.id)
        try data.changeLearning(.delete(first))
        data = try roundTrip(data)
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.latest.first?.id,reports.last?.learningID)
        XCTAssertEqual(summary.axes[0].known,1)
        XCTAssertEqual(summary.axes[0].achieved,1)
        XCTAssertEqual(data.reports,reports)
        try data.changeLearning(.restore(XCTUnwrap(data.deletedLearning?.first)))
        XCTAssertEqual(LearningSummary(data.learning ?? []).axes[0].achieved,1)
    }

    func testUnselectedAttendanceAndNextOnlyReportCannotReplaceDeletedEvidence() throws {
        var data = DevData()
        try data.accept(confirmed("型検査の授業を受けた。"))
        var second = confirmed("型検査の講義を受けた。学習の次の作業：型注釈を外す。")
        let index = try XCTUnwrap(second.candidates.firstIndex { $0.kind == .attendance })
        second.candidates[index].included = false
        try data.accept(second)
        try data.changeLearning(.delete(XCTUnwrap(data.learning?.first)))
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.axes[0].known,0)
        XCTAssertEqual(summary.latest.first?.next,"型注釈を外す")
    }

    func testBuild33ConfirmedFieldsSurviveAnAncestorCorrectionThroughANextOnlyReport() throws {
        var data = DevData()
        try data.accept(confirmed("型検査の授業を受けた。復習予定：型注釈を外す。関連実践：型の確認。"))
        try data.accept(confirmed("学習テーマ：型検査。学習の次の作業：型注釈を外す。"))
        try data.accept(confirmed("型検査の講義を受けた。復習予定：型注釈を外す。関連実践：型の確認。"))
        for index in 0..<3 { data.learning?[index].inherited = nil }
        data = try roundTrip(data)
        let first = try XCTUnwrap(data.learning?.first)
        var changed = first
        changed.attendance = .notStarted
        changed.review = .unknown
        changed.next = "最初からやり直す"
        changed.practice = ""
        try data.changeLearning(.edit(first,changed))
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.axes[0].achieved,1)
        XCTAssertEqual(summary.axes[3].known,1)
        XCTAssertEqual(summary.latest.first?.practice,"型の確認")
        XCTAssertEqual(summary.latest.first?.next,"型注釈を外す")
        try data.changeLearning(.delete(XCTUnwrap(summary.latest.first)))
        let middle = try XCTUnwrap(LearningSummary(data.learning ?? []).latest.first)
        XCTAssertEqual(middle.attendance,.notStarted)
        XCTAssertEqual(middle.next,"型注釈を外す")
    }
}

extension LearningHistoryTests {
    func testChangingParentToNotStartedDoesNotInvalidateLaterConfirmedAttendance() throws {
        var data = DevData()
        try data.accept(confirmed("型検査の授業を受けた。"))
        try data.accept(confirmed("型検査の講義を受けた。"))
        let first = try XCTUnwrap(data.learning?.first)
        var changed = first
        changed.state = .notStarted
        changed.attendance = .notStarted
        try data.changeLearning(.edit(first,changed))
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.axes[0].achieved,1)
        XCTAssertNil(summary.latest.first?.state)
        XCTAssertEqual(summary.histories.first?.first?.state,.notStarted)
    }
}

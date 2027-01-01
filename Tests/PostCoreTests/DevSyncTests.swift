import Foundation
import XCTest
@testable import PostCore

final class DevSyncTests: XCTestCase {
    private let first = LearningPlan.start
    private let next = "2026-12-28"
    private let empty = ProjectLibrary()

    func testReceivedEvidenceKeepsItsCreditUntilThatClaimChanges() throws {
        let saved = Data(#"{"level":"自力","note":"","result":"○","syncedPersonal":true}"#.utf8)
        let evidence = try JSONDecoder().decode(LearningEntry.Evidence.self, from:saved)
        XCTAssertTrue(evidence.passed)
        var changed = evidence
        changed.level = .hinted
        changed.level = .independent
        XCTAssertFalse(changed.personal)
        changed = evidence
        changed.result = .incorrect
        changed.result = .correct
        XCTAssertFalse(changed.passed)
        changed = evidence
        changed.note = "解答を参照して関数を書いた"
        XCTAssertFalse(changed.personal)
        changed.note = "境界値の比較を実装した"
        XCTAssertTrue(changed.passed)
        let old = Data(#"{"level":"自力","note":"","result":"○"}"#.utf8)
        XCTAssertFalse(try JSONDecoder().decode(LearningEntry.Evidence.self,from:old).passed)
    }
}

extension DevSyncTests {
    private func reload<T: Codable>(_ value:T) throws -> T {
        try JSONDecoder().decode(T.self, from:JSONEncoder().encode(value))
    }

    private func prepared() -> DevData {
        var data = DevData()
        data.prepareStudy(library:empty)
        return data
    }

    private var credited: LearningEntry {
        var item = LearningPlan.units[0].draft()
        item.theme = "PRIVATE-THEME"
        item.material = "PRIVATE-MATERIAL"
        item.practice = "PRIVATE-PRACTICE"
        item.next = "PRIVATE-NEXT"
        item.studiedDay = "2025-09-11"
        item.attainedDay = "2025-09-12"
        item.reviewDay = "2025-09-13"
        item.review = .done
        item.attendance = .attended
        item.state = .retained
        item.understanding = .init(level:.independent,note:"PRIVATE-型を説明した",result:.correct)
        item.reading = .init(level:.independent,note:"PRIVATE-分岐を読んだ",result:.correct)
        item.implementation = .init(level:.independent,note:"PRIVATE-比較を実装した",result:.correct)
        item.judgment = .init(level:.assisted,note:"PRIVATE-助言を受けた",result:.partial)
        item.retention = .init(level:.independent,note:"PRIVATE-型の違いを示した",result:.correct)
        return item
    }

    func testOnlyStructuredLearningTravelsAndOldArchiveStillLoads() throws {
        let source = credited
        let report = ConfirmedReport(original:"PRIVATE-REPORT",selected:[],project:nil,learningID:source.id)
        var left = DevData(activeTodo:"PRIVATE-START", learning:[source,LearningEntry(theme:"PRIVATE-THEME-2")],
                           reports:[report],planCheckpoint:Data([1]),toolsCheckpoint:Data([2]))
        left = try reload(left)
        var right = DevData()
        let sent = try left.syncSnapshot(library:empty)
        let text = String(decoding:try JSONEncoder().encode(sent),as:UTF8.self)
        for forbidden in ["PRIVATE", "note", "theme", "practice", "material", "activeTodo", "reports", "Checkpoint"] {
            XCTAssertFalse(text.contains(forbidden),forbidden)
        }
        XCTAssertEqual(sent.count,1)
        XCTAssertEqual(try right.mergeSync(reload(sent),library:empty),0)
        right = try reload(right)
        let item = try XCTUnwrap(right.learning?.first)
        XCTAssertEqual(right.learning?.count,1)
        XCTAssertEqual(item.id,source.id)
        XCTAssertEqual(item.theme,source.unit?.title)
        XCTAssertEqual(item.attainedDay,source.attainedDay)
        XCTAssertEqual(item.judgment.level,.assisted)
        XCTAssertEqual(item.judgment.result,.partial)
        XCTAssertTrue(item.retention.passed)
        XCTAssertTrue(item.implementation.note.isEmpty)
        XCTAssertNil(right.reports)
        XCTAssertNil(right.activeTodo)
        XCTAssertEqual(LearningSummary([item]).retained,1)
        XCTAssertEqual(LearningSummary([item]).axes,LearningSummary([source]).axes)
        XCTAssertEqual(try right.syncSnapshot(library:empty),sent)
        var corrected = item
        corrected.implementation.level = .hinted
        try right.changeLearning(.edit(item,corrected))
        let reply = try right.syncSnapshot(library:empty)
        XCTAssertEqual(reply.changes(from:sent),1)
        XCTAssertEqual(try left.mergeSync(reply,library:empty),0)
        XCTAssertEqual(left.learning?.first?.implementation.level,.hinted)
        XCTAssertEqual(left.learning?.first?.implementation.note,source.implementation.note)
        XCTAssertEqual(left.learning?.first?.theme,source.theme)
        XCTAssertEqual(left.reports,[report])
        XCTAssertEqual(try left.syncSnapshot(library:empty),reply)
        XCTAssertEqual(try left.mergeSync(sent,library:empty),0)
        XCTAssertEqual(try left.syncSnapshot(library:empty),reply)
    }

    func testDeletionRestoreAndInheritanceSurviveOutOfOrderReplay() throws {
        let source = credited
        var followUp = source.revision()
        followUp.next = "PRIVATE-A"
        followUp.implementation.note = "PRIVATE-別途比較関数を実装した"
        var left = DevData(learning:[source])
        try left.addLearning(followUp)
        let original = try left.syncSnapshot(library:empty)
        var right = DevData()
        try right.mergeSync(reload(original),library:empty)
        try right.changeLearning(.delete(XCTUnwrap(right.learning?.first)))
        let deletion = try right.syncSnapshot(library:empty)
        try left.mergeSync(reload(deletion),library:empty)
        left = try reload(left)
        XCTAssertEqual(left.deletedLearning?.first?.id,source.id)
        XCTAssertEqual(left.learning?.map(\.id),[source.id,followUp.id])
        XCTAssertEqual(LearningSummary(left.learning ?? []).axes.map(\.achieved),[0,0,1,0])
        try left.mergeSync(original,library:empty)
        XCTAssertEqual(try left.syncSnapshot(library:empty),deletion)
        try left.changeLearning(.restore(XCTUnwrap(left.deletedLearning?.first)))
        let restored = try left.syncSnapshot(library:empty)
        try right.mergeSync(reload(restored),library:empty)
        try right.mergeSync(deletion,library:empty)
        XCTAssertEqual(right.learning?.map(\.id),[source.id,followUp.id])
        XCTAssertEqual(LearningSummary(right.learning ?? []).axes.map(\.achieved),[1,1,1,1])
        XCTAssertEqual(try right.syncSnapshot(library:empty),restored)
    }

    func testSeedsAndConcreteSuccessorsKeepOneTaskPerStageAfterBothInstallations() throws {
        var left = prepared()
        var right = prepared()
        let local = try XCTUnwrap(right.personal)
        XCTAssertNotEqual(left.personal?.plan.steps.first?.id,local.plan.steps.first?.id)
        right.activeTodo = "personal:" + local.plan.steps[0].id.uuidString
        try right.personal?.configure(restWeekday:3,pauses:[])
        for stage in StudyStage.allCases {
            let id = try XCTUnwrap(left.personal?.currentWork(stage)?.id)
            try left.personal?.toggle(id,on:first)
            try left.recordStudyInput(stage,input:stage.label + "の練習を続ける",target:nil,in:empty,today:first)
        }
        let initial = try left.syncSnapshot(library:empty)
        XCTAssertEqual(try right.mergeSync(reload(initial),library:empty),0)
        XCTAssertEqual(right.personal?.plan.steps.count,6)
        XCTAssertEqual(right.personal?.items(on:first).map(\.done),[true,true,true])
        XCTAssertEqual(right.personal?.items(on:next).map(\.title),StudyStage.allCases.map { $0.label + "の練習を続ける" })
        XCTAssertEqual(right.personal?.items(on:next).map(\.id),left.personal?.items(on:next).map(\.id))
        XCTAssertEqual(right.personal?.restWeekday,3)
        XCTAssertNil(right.activeTodo)
        XCTAssertEqual(try right.syncSnapshot(library:empty),initial)
        let before = right
        XCTAssertEqual(try right.mergeSync(reload(initial),library:empty),0)
        XCTAssertEqual(right,before)
        XCTAssertEqual(try right.syncSnapshot(library:empty).changes(from:initial),0)
    }

    func testPersonalSingleCompletionUndoAndStaleMergesRespectLocalSettings() throws {
        var left = prepared()
        var right = prepared()
        var tasks = try XCTUnwrap(left.personal)
        for _ in 0..<2 {
            var draft = TaskDraft(plan:tasks.plan,step:nil,info:TaskInfo(activity:.agentic,scheduledDay:first,
                time:"11:30",deadline:next,minutes:15,detail:"PRIVATE-DETAIL",handoff:"PRIVATE-HANDOFF",continuationDay:next))
            draft.title = "同名の単発"
            draft.priority = .high
            try tasks.apply(draft,on:first)
        }
        let id = try XCTUnwrap(tasks.plan.steps.last?.id)
        tasks.info[id]?.delegated = true
        let single = tasks.plan.steps[tasks.plan.steps.count - 2].id
        left.personal = tasks
        let initial = try left.syncSnapshot(library:empty)
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(initial),as:UTF8.self).contains("PRIVATE"))
        try right.mergeSync(reload(initial),library:empty)
        XCTAssertEqual(right.personal?.plan.steps.filter { $0.title == "同名の単発" }.count,2)
        XCTAssertEqual(right.personal?.plan.steps.last?.priority,.high)
        XCTAssertEqual(right.personal?.info[id]?.delegated,true)
        XCTAssertEqual(right.personal?.info[single]?.continuationDay,next)
        XCTAssertThrowsError(try right.personal?.toggle(id,on:next))
        try right.personal?.toggle(single,on:next)
        let done = try right.syncSnapshot(library:empty)
        try left.mergeSync(done,library:empty)
        try left.mergeSync(initial,library:empty)
        XCTAssertTrue(left.personal?.plan.steps.first { $0.id == single }?.wasCompleted(on:next) == true)
        try left.personal?.toggle(single,on:next)
        let undone = try left.syncSnapshot(library:empty)
        try right.mergeSync(undone,library:empty)
        right = try reload(right)
        try right.mergeSync(done,library:empty)
        XCTAssertFalse(right.personal?.plan.steps.first { $0.id == single }?.done == true)
        XCTAssertEqual(try right.syncSnapshot(library:empty),undone)
    }

    func testTaskInfoAndCaseActivityUsePlanAndStepScopeWithoutFreeText() throws {
        let step = ProjectPlan.Step(title:"手動の作業")
        let a = ProjectPlan(name:"A",steps:[step])
        let b = ProjectPlan(name:"B",steps:[step])
        let library = ProjectLibrary(plans:[a,b])
        let manual = TaskInfo(scheduledDay:first,deadline:next,minutes:20,theme:"PRIVATE-THEME",
                              detail:"PRIVATE-DETAIL",handoff:"PRIVATE-HANDOFF",continuationDay:first)
        let study = TaskInfo(activity:.practice,scheduledDay:first,theme:"U01",delegated:true,stage:.practice,additionalStudy:true)
        var left = DevData(info:[a.identity:[step.id:manual], b.identity:[step.id:study]],
                           cases:[b.identity:CaseDetails(activity:.theory,stage:"PRIVATE-STAGE",proposedNext:"PRIVATE-WORK")])
        var right = DevData(cases:[b.identity:CaseDetails(decision:"PRIVATE-LOCAL")])
        let snapshot = try left.syncSnapshot(library:library)
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(snapshot),as:UTF8.self).contains("PRIVATE"))
        XCTAssertEqual(try right.mergeSync(reload(snapshot),library:library),0)
        XCTAssertEqual(right.info[b.identity]?[step.id],study)
        XCTAssertEqual(right.cases[b.identity]?.activity,.theory)
        XCTAssertEqual(right.cases[b.identity]?.decision,"PRIVATE-LOCAL")
        XCTAssertNil(right.cases[b.identity]?.proposedNext)
        let queue = ProjectOverview.collect(posts:[],days:[:],library:library)
        let visible = Today.items(day:next,queue:queue,info:[:],activities:right.activities,scoped:right.info)
        XCTAssertEqual(visible.map(\.scopedID),[a.identity + "/" + step.id.uuidString])
        right.info[a.identity]?[step.id]?.scheduledDay = next
        right.cases[b.identity]?.activity = nil
        let changed = try right.syncSnapshot(library:library)
        XCTAssertEqual(changed.changes(from:snapshot),2)
        XCTAssertEqual(try left.mergeSync(changed,library:library),0)
        XCTAssertNil(left.cases[b.identity]?.activity)
        XCTAssertEqual(left.cases[b.identity]?.proposedNext,"PRIVATE-WORK")
        XCTAssertEqual(left.info[a.identity]?[step.id]?.scheduledDay,next)
        XCTAssertEqual(left.info[a.identity]?[step.id]?.handoff,manual.handoff)
        XCTAssertEqual(left.info[a.identity]?[step.id]?.detail,manual.detail)
        var fresh = DevData()
        var newer = b
        newer.incarnation = UUID()
        try fresh.mergeSync(snapshot,library:.init(plans:[newer]))
        XCTAssertTrue(fresh.info.isEmpty)
        XCTAssertTrue(fresh.cases.isEmpty)
        let before = fresh
        XCTAssertThrowsError(try fresh.mergeSync(snapshot,library:.init(managementGeneration:1)))
        XCTAssertEqual(fresh,before)
    }

    func testConcurrentEditsAndDeletionStayOnEachSideWithoutBlockingUnrelatedChanges() throws {
        var left = prepared()
        var right = prepared()
        let item = credited
        try left.addLearning(item)
        try right.mergeSync(left.syncSnapshot(library:empty),library:empty)
        try left.changeLearning(.delete(item))
        let received = try XCTUnwrap(right.learning?.first)
        var changed = received
        changed.attendance = .notStarted
        try right.changeLearning(.edit(received,changed))
        try left.personal?.setWork(.practice,input:"配列の比較を試す",on:first)
        try right.personal?.setWork(.practice,input:"配列から値を取り出す",on:first)
        try left.addLearning(LearningPlan.units[2].draft())
        let request = try right.syncSnapshot(library:empty)
        XCTAssertEqual(try left.mergeSync(request,library:empty),2)
        let response = try left.syncSnapshot(library:empty)
        XCTAssertEqual(try right.mergeSync(response,library:empty),2)
        XCTAssertEqual(left.deletedLearning?.first?.id,item.id)
        XCTAssertEqual(right.learning?.first?.attendance,.notStarted)
        XCTAssertEqual(right.learning?.count,2)
        XCTAssertEqual(left.personal?.currentWork(.practice)?.title,"配列の比較を試す")
        XCTAssertEqual(right.personal?.currentWork(.practice)?.title,"配列から値を取り出す")
        XCTAssertEqual(try left.mergeSync(request,library:empty),2)
    }

    func testSiblingRevisionsAndCompetingNextTasksAreConflicts() throws {
        var left = prepared()
        let firstRow = credited
        try left.addLearning(firstRow)
        let id = try XCTUnwrap(left.personal?.currentWork(.theory)?.id)
        try left.personal?.toggle(id,on:first)
        var right = prepared()
        try right.mergeSync(left.syncSnapshot(library:empty),library:empty)
        try left.recordStudyInput(.theory,input:"値と型を比較する",target:nil,in:empty,today:first)
        try right.recordStudyInput(.theory,input:"型注釈を試す",target:nil,in:empty,today:first)
        var a = firstRow.revision()
        var b = try XCTUnwrap(right.learning?.first).revision()
        a.implementation = .init(level:.hinted)
        b.implementation = .init(level:.reference)
        try left.addLearning(a)
        try right.addLearning(b)
        let snapshot = try left.syncSnapshot(library:empty)
        XCTAssertEqual(try right.mergeSync(snapshot,library:empty),2)
        XCTAssertEqual(try left.mergeSync(right.syncSnapshot(library:empty),library:empty),2)
        XCTAssertEqual(left.learning?.map(\.id),[firstRow.id,a.id])
        XCTAssertEqual(right.learning?.map(\.id),[firstRow.id,b.id])
        XCTAssertEqual(left.personal?.plan.steps.count,4)
        XCTAssertEqual(right.personal?.plan.steps.count,4)
    }
}

extension DevSyncTests {
    func testChangingUnitCannotTransferReceivedCreditToAnotherUnit() throws {
        var left = DevData(learning:[credited])
        var right = DevData()
        try right.mergeSync(left.syncSnapshot(library:empty),library:empty)
        let source = try XCTUnwrap(right.learning?.first)
        var moved = source
        moved.selectUnit("U02")
        XCTAssertFalse(moved.understanding.personal)
        XCTAssertThrowsError(try right.changeLearning(.edit(source,moved)))
        XCTAssertEqual(right.learning?.first,source)
    }

    func testUndoCompetingWithSuccessorDoesNotCreateTwoPendingStages() throws {
        var left = prepared()
        var right = prepared()
        let id = try XCTUnwrap(left.personal?.currentWork(.practice)?.id)
        try left.personal?.toggle(id,on:first)
        try right.mergeSync(left.syncSnapshot(library:empty),library:empty)
        try left.personal?.toggle(id,on:first)
        try right.recordStudyInput(.practice,input:"配列を1件ずつ表示する",target:nil,in:empty,today:first)
        let undo = try left.syncSnapshot(library:empty)
        let followUp = try right.syncSnapshot(library:empty)
        XCTAssertGreaterThan(try right.mergeSync(undo,library:empty),0)
        XCTAssertGreaterThan(try left.mergeSync(followUp,library:empty),0)
        XCTAssertEqual(try left.syncSnapshot(library:empty),undo)
        XCTAssertEqual(try right.syncSnapshot(library:empty),followUp)
        XCTAssertEqual(left.personal?.currentWork(.practice)?.id,id)
        XCTAssertEqual(right.personal?.currentWork(.practice)?.title,"配列を1件ずつ表示する")
    }

    func testConcurrentSameCompletionAndThenAnUndoConverge() throws {
        var left = prepared()
        var right = prepared()
        let a = try XCTUnwrap(left.personal?.currentWork(.review)?.id)
        let b = try XCTUnwrap(right.personal?.currentWork(.review)?.id)
        try left.personal?.toggle(a,on:first)
        try right.personal?.toggle(b,on:first)
        let before = try left.syncSnapshot(library:empty)
        XCTAssertEqual(try right.mergeSync(before,library:empty),0)
        XCTAssertEqual(try left.mergeSync(right.syncSnapshot(library:empty),library:empty),0)
        try left.personal?.toggle(a,on:first)
        XCTAssertEqual(try right.mergeSync(left.syncSnapshot(library:empty),library:empty),0)
        XCTAssertEqual(try right.mergeSync(before,library:empty),0)
        XCTAssertEqual(right.personal?.currentWork(.review)?.id,b)
        XCTAssertEqual(try left.syncSnapshot(library:empty),try right.syncSnapshot(library:empty))
    }

    func testPlanDivergenceHoldsOnlyItsOwnFieldsAndFreeTextDoesNotClearAUnit() throws {
        let step = ProjectPlan.Step(title:"教材確認")
        let plan = ProjectPlan(name:"参考",steps:[step])
        let library = ProjectLibrary(plans:[plan])
        var left = DevData(info:[plan.identity:[step.id:.init(activity:.theory,theme:"U01")]],learning:[credited])
        var right = DevData(info:[plan.identity:[step.id:.init(theme:"PRIVATE-NOTE")]])
        var local = plan
        local.goal = "別の目標"
        let sent = try left.syncSnapshot(library:library)
        XCTAssertEqual(try right.mergeSync(sent,library:.init(plans:[local])),1)
        XCTAssertEqual(right.learning?.first?.id,left.learning?.first?.id)
        XCTAssertEqual(right.info[plan.identity]?[step.id],TaskInfo(theme:"PRIVATE-NOTE"))
        XCTAssertEqual(try right.mergeSync(sent,library:library),1)
        XCTAssertEqual(right.info[plan.identity]?[step.id]?.theme,"PRIVATE-NOTE")
        XCTAssertEqual(try left.mergeSync(right.syncSnapshot(library:library),library:library),0)
        XCTAssertEqual(left.info[plan.identity]?[step.id]?.theme,"U01")
    }

    func testCorruptSharedFieldsRejectedBeforeChangingLocalState() throws {
        var left = prepared()
        try left.addLearning(credited)
        let snapshot = try left.syncSnapshot(library:empty)
        let text = String(decoding:try JSONEncoder().encode(snapshot),as:UTF8.self)
        for (valid, bad) in [("U01","U99"), ("2026-12-27","2026-12-32"), ("2025-09-13","PRIVATE-INVALID")] {
            let altered = text.replacingOccurrences(of:valid,with:bad)
            XCTAssertNotEqual(altered,text)
            let invalid = try JSONDecoder().decode(DevSyncSnapshot.self,from:Data(altered.utf8))
            var right = prepared()
            let original = right
            XCTAssertThrowsError(try right.mergeSync(invalid,library:empty))
            XCTAssertEqual(right,original)
        }
    }
}

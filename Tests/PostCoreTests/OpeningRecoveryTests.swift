import Foundation
import XCTest
@testable import PostCore

final class OpeningRecoveryTests: XCTestCase {
    private let first = LearningPlan.start
    private let second = "2026-12-28"
    private let library = ProjectLibrary()

    // The exact persisted shape from the old two-stage migration. No snapshot
    // of the user's archive or task identifiers is involved.
    private func legacy(_ entries: [LearningEntry]) throws -> DevData {
        var local = PersonalTasks()
        local.studyReady = true
        local.plan.studyRoutineInstalled = true
        for stage in [StudyStage.practice, .review] {
            try local.setWork(stage,input:stage.initial,on:first)
        }
        var data = DevData()
        data.personal = local
        data.learning = entries
        return data
    }

    private func reload(_ data: DevData) throws -> DevData {
        var loaded = try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data))
        loaded.prepareStudy(library:library)
        return loaded
    }

    func testBuild33UnconfirmedU01MigratesToThreeStagesWithoutGrantingCredit() throws {
        var data = DevData()
        let entry = LearningPlan.units[0].draft()
        XCTAssertNil(entry.state)
        data.learning = [entry]
        data.personal = PersonalTasks()
        XCTAssertTrue(data.personal?.plan.steps.isEmpty == true)
        data = try reload(data)
        let rows = data.studyRows(on:first,projects:[])
        XCTAssertEqual(rows.compactMap(\.info.stage),StudyStage.allCases)
        XCTAssertEqual(rows.map(\.title),StudyStage.allCases.map(\.initial))
        XCTAssertEqual(rows.compactMap(\.info.minutes),[30,40,20])
        XCTAssertEqual(Today.progress(in:rows,routines:false).done,0)
        XCTAssertEqual(Today.progress(in:rows,routines:false).total,3)
        XCTAssertEqual(Today.next(in:rows,started:nil)?.info.stage,.theory)
        XCTAssertEqual(data.learning,[entry])
        XCTAssertTrue(LearningSummary(data.learning ?? []).axes.allSatisfy { $0.known == 0 })
    }

    func testBuild35OnlyDeletedUnconfirmedU01RecoversOnceAcrossTwoRestarts() throws {
        let entry = LearningPlan.units[0].draft()
        var old = try legacy([entry])
        try old.changeLearning(.delete(entry))
        XCTAssertNotNil(old.learning?.first?.deletedAt)
        XCTAssertTrue(LearningEntry.latest(in:old.learning ?? []).isEmpty)
        let oldIDs = old.studyRows(on:first,projects:[]).map(\.id)
        XCTAssertEqual(oldIDs.count,2)
        let restored = try reload(old)
        let rows = restored.studyRows(on:second,projects:[])
        XCTAssertEqual(rows.compactMap(\.info.stage),StudyStage.allCases)
        XCTAssertEqual(rows.dropFirst().map(\.id),oldIDs)
        XCTAssertEqual(restored.learning,old.learning)
        let next = try reload(restored)
        XCTAssertEqual(next,restored)
        XCTAssertEqual(try reload(next),restored)
        XCTAssertTrue(restored.studyRows(on:"2027-01-04",projects:[]).isEmpty)
        XCTAssertEqual(restored.studyRows(on:"2027-01-11",projects:[]).map(\.id),rows.map(\.id))
    }
}

extension OpeningRecoveryTests {
    func testDeletedRecordRestoresItsOwnIDWithoutChangingTasksReportsOrCredit() throws {
        let entry = LearningPlan.units[0].draft()
        var data = try legacy([entry])
        let original = ConfirmedReport(original:"合成報告の原文",selected:[],project:nil,learningID:entry.id)
        data.reports = [original]
        data = try reload(data)
        let tasks = try XCTUnwrap(data.personal)
        XCTAssertEqual(tasks.currentWork(.theory)?.title,StudyStage.theory.initial)
        try data.changeLearning(.delete(entry))
        let removed = try XCTUnwrap(data.deletedLearning?.first)
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertTrue(summary.latest.isEmpty)
        XCTAssertTrue(summary.canOfferFirstLesson)
        XCTAssertEqual(summary.state(for:LearningPlan.units[0]),.notStarted)
        for date in [first,second,"2027-01-11"] {
            XCTAssertTrue(data.shouldOfferFirstLesson(on:date,in:library))
            XCTAssertTrue(data.hasTodaysFirstLesson(StudyStage.theory.initial,unit:"U01",on:date,in:library))
        }
        try data.changeLearning(.restore(removed))
        let active = LearningSummary(data.learning ?? [])
        XCTAssertEqual(active.latest.map(\.id),[entry.id])
        XCTAssertNil(active.state(for:LearningPlan.units[0]))
        XCTAssertEqual(data.personal,tasks)
        XCTAssertEqual(data.reports,[original])
        XCTAssertEqual(try reload(data),data)
    }

    func testAttendanceEvidenceExplicitNextAndLaterUnitsPreventAutomaticOpening() throws {
        var learned = LearningPlan.units[0].draft()
        learned.understanding = .init(level:.independent,note:"型検査が実行より前に起きることを説明した",result:.correct)
        learned.reading = .init(level:.independent,note:"型注釈のない出力の値を追った",result:.correct)
        var attended = LearningPlan.units[0].draft()
        attended.attendance = .attended
        var started = LearningPlan.units[0].draft()
        started.state = .learning
        var assigned = LearningPlan.units[0].draft()
        assigned.next = "次のコードで型の流れを追う"
        let partial = learned
        learned.state = .independent
        for entry in [attended,started,assigned,partial,learned,LearningPlan.units[1].draft()] {
            try entry.validate()
            for old in [DevData(learning:[entry]),try legacy([entry])] {
                let checked = try reload(old)
                XCTAssertNil(checked.personal?.currentWork(.theory))
                XCTAssertFalse(checked.shouldOfferFirstLesson(on:second,in:library))
                XCTAssertEqual(checked.learning,old.learning)
            }
        }
        var unstarted = LearningPlan.units[0].draft()
        unstarted.state = .notStarted
        unstarted.attendance = .notStarted
        let initial = try reload(DevData(learning:[unstarted]))
        XCTAssertEqual(initial.personal?.currentWork(.theory)?.title,StudyStage.theory.initial)
        XCTAssertTrue(initial.shouldOfferFirstLesson(on:second,in:library))
    }

    func testRemainingU02TakesPrecedenceAfterDeletingOrRestoringU01() throws {
        let firstEntry = LearningPlan.units[0].draft()
        var later = LearningPlan.units[1].draft()
        later.state = .learning
        later.next = "U02の演習を続ける"
        var data = try legacy([later,firstEntry])
        try data.changeLearning(.delete(firstEntry))
        data = try reload(data)
        XCTAssertEqual(LearningEntry.latest(in:data.learning ?? []),[later])
        XCTAssertNil(data.personal?.currentWork(.theory))
        XCTAssertFalse(data.shouldOfferFirstLesson(on:first,in:library))
        let removed = try XCTUnwrap(data.deletedLearning?.first)
        try data.changeLearning(.restore(removed))
        XCTAssertFalse(data.shouldOfferFirstLesson(on:second,in:library))
        XCTAssertEqual(try reload(data),data)
    }

    func testNoGeneralReseedingOfChangedRowsDeletedProjectOrCheckedTasks() throws {
        let entry = LearningPlan.units[0].draft()
        let emptyHistory = try legacy([])
        XCTAssertNil(try reload(emptyHistory).personal?.currentWork(.theory))
        var edited = try legacy([entry])
        try edited.personal?.setWork(.practice,input:"本人が決めた実装を続ける",on:first)
        let loaded = try reload(edited)
        XCTAssertNil(loaded.personal?.currentWork(.theory))
        XCTAssertEqual(loaded.personal?.plan,edited.personal?.plan)
        var deleted = try legacy([entry])
        let removed = ProjectLibrary(removed:[ProjectOverview.key(ManagedValues.seeds[0].name)])
        deleted.prepareStudy(library:removed)
        XCTAssertNil(deleted.personal?.currentWork(.theory))
        XCTAssertFalse(deleted.shouldOfferFirstLesson(on:first,in:removed))
        // Removing a project step can leave its metadata in the archive.
        let project = ProjectPlan(name:ManagedValues.seeds[0].name)
        let projects = ProjectLibrary(plans:[project])
        var removedStep = try legacy([entry])
        removedStep.info[project.identity] = [UUID():TaskInfo(activity:.theory,theme:"U02",stage:.theory)]
        removedStep.prepareStudy(library:projects)
        XCTAssertNil(removedStep.personal?.currentWork(.theory))
        XCTAssertFalse(removedStep.shouldOfferFirstLesson(on:first,in:projects))
        var recovered = try reload(legacy([entry]))
        let id = try XCTUnwrap(recovered.personal?.currentWork(.theory)?.id)
        recovered.personal?.plan.steps.removeAll { $0.id == id }
        recovered.personal?.info[id] = nil
        XCTAssertEqual(try reload(recovered),recovered)
    }

    func testOpeningNeverReusesCompletedRenamedReservedAdditionalOrDelegatedLessons() throws {
        var data = try reload(DevData())
        let id = try XCTUnwrap(data.personal?.currentWork(.theory)?.id)
        func visible(_ archive:DevData) -> Bool {
            archive.hasTodaysFirstLesson(StudyStage.theory.initial,unit:"U01",on:first,in:library)
        }
        XCTAssertTrue(visible(data))
        XCTAssertFalse(data.hasTodaysFirstLesson("別の演習",unit:"U01",on:first,in:library))
        XCTAssertFalse(data.hasTodaysFirstLesson(StudyStage.theory.initial,unit:"U02",on:first,in:library))
        var additional = data
        additional.personal?.info[id]?.additionalStudy = true
        XCTAssertFalse(visible(additional))
        var delegated = data
        delegated.personal?.info[id]?.delegated = true
        XCTAssertFalse(visible(delegated))
        try data.personal?.setWork(.theory,input:"途中の演習を続ける",on:first,target:id)
        XCTAssertFalse(visible(data))
        XCTAssertFalse(data.shouldOfferFirstLesson(on:first,in:library))
        try data.personal?.toggle(id,on:first)
        XCTAssertFalse(data.shouldOfferFirstLesson(on:first,in:library))
        try data.recordStudyInput(.theory,input:"U02を予約",target:nil,in:library,today:first)
        XCTAssertFalse(visible(data))
        XCTAssertFalse(data.shouldOfferFirstLesson(on:second,in:library))
        let ready = try reload(data)
        XCTAssertEqual(ready,data)
        XCTAssertTrue(ready.studyRows(on:first,projects:[]).first?.done == true)
        XCTAssertEqual(ready.studyRows(on:second,projects:[]).first?.title,"U02を予約")
    }

    func testCurrentAndFutureProjectTransfersDoNotDuplicateOrDisplaceWork() throws {
        for unit in LearningPlan.units.prefix(2) {
            var data = DevData(learning:[LearningPlan.units[0].draft()])
            let plan = ProjectPlan(name:ManagedValues.seeds[0].name)
            let transfer = try data.toToday(title:unit.action,unit:unit.id,plan:plan,on:second)
            data.info[plan.identity] = transfer.fields
            let projects = ProjectLibrary(plans:[transfer.plan])
            data.prepareStudy(library:projects)
            XCTAssertNil(data.personal?.currentWork(.theory))
            XCTAssertFalse(data.shouldOfferFirstLesson(on:first,in:projects))
            XCTAssertFalse(data.hasTodaysFirstLesson(StudyStage.theory.initial,unit:"U01",on:first,in:projects))
            XCTAssertEqual(data.shouldOfferFirstLesson(on:second,in:projects),unit.id == "U01")
            XCTAssertEqual(data.hasTodaysFirstLesson(StudyStage.theory.initial,unit:"U01",on:second,in:projects),unit.id == "U01")
            XCTAssertEqual(data.info[plan.identity]?[transfer.stepID]?.theme,unit.id)
        }
    }

    func testOpeningRespectsWeeklyRestVacationAndCustomPauses() throws {
        var data = try reload(legacy([LearningPlan.units[0].draft()]))
        for day in ["2026-12-26","2027-01-02","2027-01-04","2027-01-10"] {
            XCTAssertFalse(data.shouldOfferFirstLesson(on:day,in:library))
            XCTAssertFalse(data.hasTodaysFirstLesson(StudyStage.theory.initial,unit:"U01",on:day,in:library))
        }
        try data.personal?.configure(restWeekday:7,pauses:[.init(from:second,through:"2026-12-29")])
        XCTAssertFalse(data.shouldOfferFirstLesson(on:second,in:library))
        XCTAssertTrue(data.shouldOfferFirstLesson(on:"2026-12-30",in:library))
        XCTAssertFalse(data.shouldOfferFirstLesson(on:"2027-01-08",in:library))
    }
}

extension OpeningRecoveryTests {
    func testRestoredUnconfirmedU01DoesNotHideU02InProgressWithEmptyNext() throws {
        var next = LearningPlan.units[1].draft()
        next.state = .learning
        let first = LearningPlan.units[0].draft()
        var data = DevData(learning:[next,first])
        try data.changeLearning(.delete(first))
        let deleted = try XCTUnwrap(data.deletedLearning?.first)
        try data.changeLearning(.restore(deleted))
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertEqual(summary.latest.first?.id,first.id)
        XCTAssertEqual(summary.actionFocus(planned:nil)?.id,next.id)
        var assigned = LearningPlan.units[2].draft()
        assigned.next = "変数と型の例題を解く"
        XCTAssertEqual(LearningSummary([assigned,next,first]).actionFocus(planned:nil)?.id,assigned.id)
    }

    func testTodaysU02ActionTakesPrecedenceOverUnconfirmedU01() throws {
        let entry = LearningPlan.units[0].draft()
        var data = DevData(learning:[entry])
        let unit = LearningPlan.units[1]
        try data.addStudyAction(.theory,input:unit.action,unit:unit.id,project:nil,in:library,on:first)
        data.prepareStudy(library:library)
        let planned = try XCTUnwrap(data.studyRows(on:first,projects:[]).first)
        XCTAssertEqual(planned.info.theme,unit.id)
        let summary = LearningSummary(data.learning ?? [])
        XCTAssertFalse(data.shouldOfferFirstLesson(on:first,in:library))
        XCTAssertNil(summary.actionFocus(planned:planned))
        XCTAssertEqual(summary.actionFocus(planned:nil)?.id,entry.id)
    }
}

extension OpeningRecoveryTests {
    func testNewIndependentBlankDoesNotEraseEarlierU01ForOpeningOrReviveOldCredit() throws {
        var attended = LearningPlan.units[0].draft()
        attended.attendance = .attended
        var evidence = LearningPlan.units[0].draft()
        evidence.understanding = .init(level:.independent,note:"型と実行の順序を説明した",result:.correct)
        var assigned = LearningPlan.units[0].draft()
        assigned.next = "型注釈を外して差を比較する"
        for previous in [attended,evidence,assigned] {
            var data = DevData()
            try data.addLearning(previous)
            let blank = LearningPlan.units[0].draft()
            XCTAssertNil(blank.revises)
            try data.addLearning(blank)
            let summary = LearningSummary(data.learning ?? [])
            XCTAssertEqual(summary.latest,[blank])
            XCTAssertEqual(summary.actionFocus(planned:nil),blank)
            XCTAssertTrue(summary.axes.allSatisfy { $0.known == 0 })
            XCTAssertFalse(summary.canOfferFirstLesson)
            let restored = try reload(data)
            XCTAssertFalse(restored.shouldOfferFirstLesson(on:first,in:library))
            XCTAssertNil(restored.personal?.currentWork(.theory))
            XCTAssertEqual(restored.learning,data.learning)
        }
    }

    func testCorrectedOrDeletedEarlierRowDoesNotBlockOpeningWithBlankU01() throws {
        var old = LearningPlan.units[0].draft()
        old.attendance = .attended
        old.next = "以前の演習"
        let blank = LearningPlan.units[0].draft()
        var cleared = old
        cleared.attendance = .unknown
        cleared.next = ""
        for change in [LearningChange.edit(old,cleared),.delete(old)] {
            var data = DevData(learning:[old,blank])
            try data.changeLearning(change)
            let summary = LearningSummary(data.learning ?? [])
            XCTAssertEqual(summary.latest,[blank])
            XCTAssertTrue(summary.canOfferFirstLesson)
            let restored = try reload(data)
            XCTAssertEqual(restored.personal?.currentWork(.theory)?.title,StudyStage.theory.initial)
            XCTAssertTrue(restored.shouldOfferFirstLesson(on:first,in:library))
            XCTAssertEqual(restored.learning,data.learning)
        }
    }
}

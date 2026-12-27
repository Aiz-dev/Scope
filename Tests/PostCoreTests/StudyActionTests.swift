import Foundation
import XCTest
@testable import PostCore

final class StudyActionTests: XCTestCase {
    let first = "2026-12-27"
    let second = "2026-12-28"

    func testReconfigurationCreatesConcreteWorkNotRecurringChecks() throws {
        var state = try ManagementSnapshot().read()
        try state.reset()
        let personal = try XCTUnwrap(state.dev.personal)
        let rows = personal.items(on:first)
        XCTAssertEqual(rows.count,3)
        XCTAssertTrue(rows.allSatisfy { !$0.isRoutine && $0.isPersonal })
        for (row,fragment) in zip(rows,["U01","Node","progress.md"]) {
            XCTAssertTrue(row.title.contains(fragment), row.title)
        }
        var copy = personal
        try copy.toggle(try XCTUnwrap(rows.first?.id),on:first)
        XCTAssertEqual(copy.items(on:second).count,2)
        XCTAssertFalse(copy.items(on:second).contains { $0.id == rows.first?.id })
    }
}

// Build 33 fixture for the legacy round-trip and migration tests.
extension PersonalTasks {
    mutating func installRoutines() {
        guard !installed else { return }
        let rows: [(String, Int, DevActivity)] = [
            ("TS体系学習", 30, .theory), ("01-ToDo実践開発", 40, .practice), ("復習・学習記録", 20, .theory)
        ]
        let routines = rows.map { title, minutes, activity in
            let step = ProjectPlan.Step(title: title, repeatsDaily: true)
            info[step.id] = TaskInfo(activity: activity, scheduledDay: LearningPlan.start, minutes: minutes)
            return step
        }
        plan.steps.insert(contentsOf: routines, at: 0)
        plan.studyRoutineInstalled = true
    }

}

extension StudyActionTests {
    func testInterruptedWorkRoundTripsThenIsRetiredWithoutFabricatingSuccessor() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:dir) }
        let file = dir.appendingPathComponent("scope-dev-v1.json")
        var data = DevData()
        data.prepareStudy(library:.init())
        let tasks = try XCTUnwrap(data.personal)
        let rows = tasks.items(on:first)
        XCTAssertEqual(rows.compactMap(\.info.stage),StudyStage.allCases)
        XCTAssertEqual(rows.compactMap(\.info.minutes),[30,40,20])
        let initial = try XCTUnwrap(rows.first)
        data.activeTodo = initial.scopedID
        try DevArchive.commit(at:file,from:DevData()) { $0 = data }
        var loaded = try DevArchive.read(file)
        loaded.prepareStudy(library:.init())
        XCTAssertEqual(loaded,data)
        let resumed = loaded.studyRows(on:second,projects:[])
        XCTAssertEqual(resumed.map(\.id),rows.map(\.id))
        XCTAssertEqual(Today.next(in:resumed,started:loaded.activeTodo)?.id,initial.id)
        let after = try DevArchive.commit(at:file,from:loaded) {
            try $0.personal?.toggle(initial.id,on:second)
            $0.activeTodo = nil
        }
        XCTAssertEqual(try DevArchive.read(file),after)
        var updated = try XCTUnwrap(after.personal)
        XCTAssertNil(updated.currentWork(.theory))
        XCTAssertEqual(updated.items(on:"2026-12-29").count,2)
        let newID = try updated.setWork(.theory,input:"学習の次の作業：型エラーを説明する",on:second)
        XCTAssertNotEqual(newID,initial.id)
        XCTAssertEqual(updated.items(on:second).count,3)
        XCTAssertEqual(updated.items(on:second).first?.title,"型エラーを説明する")
        XCTAssertTrue(updated.plan.steps.first { $0.id == initial.id }?.wasCompleted(on:second) == true)
        XCTAssertThrowsError(try updated.toggle(initial.id,on:second))
        XCTAssertEqual(try updated.setWork(.theory,input:"型エラーを説明する",on:second),newID)
        XCTAssertEqual(updated.plan.steps.count,4)
        XCTAssertNil(after.learning)
    }

    func testRestSkipsOnlyStudyAndKeepsUnfinishedManualRows() throws {
        var data = DevData()
        data.prepareStudy(library:.init())
        var tasks = try XCTUnwrap(data.personal)
        let original = tasks.items(on:first)
        for activity:DevActivity? in [nil,.agentic] {
            var draft = TaskDraft(plan:tasks.plan,step:nil,info:TaskInfo(activity:activity,scheduledDay:first))
            draft.title = activity == nil ? "自分の作業" : "仕様を確認する"
            try tasks.apply(draft,on:first)
        }
        let manual = Array(tasks.items(on:first).suffix(2))
        for day in ["2027-01-02","2027-01-04","2027-01-10"] {
            XCTAssertEqual(tasks.items(on:day).map(\.id),manual.map(\.id))
            XCTAssertThrowsError(try tasks.toggle(original[0].id,on:day))
        }
        XCTAssertEqual(tasks.items(on:"2027-01-11").map(\.id),(original + manual).map(\.id))
        XCTAssertEqual(tasks.items(on:"2027-01-11").last?.activity,.agentic)
        try tasks.toggle(manual[0].id,on:"2027-01-11")
        XCTAssertEqual(tasks.items(on:"2027-01-12").count,4)
        try tasks.toggle(manual[0].id,on:"2027-01-11")
        XCTAssertEqual(tasks.items(on:"2027-01-12").count,5)
    }

    func testLegacyCalendarAndDailyCompletionArePreservedWithoutExtraChecks() throws {
        var old = PersonalTasks()
        old.installRoutines()
        let ids = old.plan.steps.map(\.id)
        try old.toggle(ids[2],on:first)
        try old.configure(restWeekday:3,pauses:[.init(from:"2027-01-20",through:"2027-01-22")])
        var data = DevData(personal:old)
        data.prepareStudy(library:.init())
        let migrated = try XCTUnwrap(data.personal)
        XCTAssertEqual(migrated.restWeekday,3)
        XCTAssertEqual(migrated.pauses,old.pauses)
        XCTAssertEqual(Array(migrated.plan.steps.prefix(3)),old.plan.steps)
        XCTAssertTrue(migrated.plan.steps[2].wasCompleted(on:first))
        XCTAssertEqual(migrated.items(on:second).compactMap(\.info.stage),[.theory,.practice])
        XCTAssertTrue(migrated.items(on:"2026-12-29").isEmpty)
        XCTAssertTrue(migrated.items(on:"2027-01-21").isEmpty)
        data.prepareStudy(library:.init())
        XCTAssertEqual(data.personal,migrated)
        XCTAssertNil(data.learning)
    }

    func testSpecificHandoffEditingKeepsIDAndRejectsVagueOrDelegatedText() throws {
        var data = DevData()
        data.prepareStudy(library:.init())
        var local = try XCTUnwrap(data.personal)
        let id = try XCTUnwrap(local.currentWork(.practice)?.id)
        let input = "体系学習：型検査を説明する\n実践開発：npmのバージョンを確認する\n復習：口頭で振り返る"
        XCTAssertEqual(try local.setWork(.practice,input:input,on:first),id)
        XCTAssertEqual(local.currentWork(.practice)?.title,"npmのバージョンを確認する")
        XCTAssertEqual(try StudyStage.review.action(from:input),"口頭で振り返る")
        let before = local
        for bad in [" ", "未定", "実践開発：", "Codexが担当", "復習：確認する", "実践：A\n実践：B","わからない？"] {
            XCTAssertThrowsError(try local.setWork(.practice,input:bad,on:first),bad)
            XCTAssertEqual(before,local)
        }
        try local.toggle(id,on:first)
        try local.toggle(id,on:first)
        XCTAssertEqual(local.currentWork(.practice)?.id,id)
        XCTAssertNil(data.learning)
    }

    func testExistingU01ProjectTransferKeepsOwnerAndIDWithoutAnotherRow() throws {
        var data = DevData()
        let plan = ProjectPlan(name:ManagedValues.seeds[0].name)
        let original = try data.toToday(title:LearningPlan.units[0].action,unit:"U01",plan:plan,on:first)
        data.info[plan.identity] = original.fields
        let library = ProjectLibrary(plans:[original.plan])
        data.prepareStudy(library:library)
        let projects = ProjectOverview.collect(posts:[],days:[:],library:library)
        let rows = Today.items(day:second,queue:projects,info:[:],activities:data.activities,scoped:data.info)
        let home = data.studyRows(on:second,projects:rows)
        XCTAssertEqual(home.count,3)
        XCTAssertEqual(home.first?.id,original.stepID)
        XCTAssertFalse(try XCTUnwrap(home.first).isPersonal)
        XCTAssertTrue(data.studyRows(on:"2027-01-04",projects:rows).isEmpty)
        XCTAssertNil(data.personal?.currentWork(.theory))
    }
}

extension StudyActionTests {
    func testSuggestionsNeedConfirmationDoNotGrantCreditOrRestoreCompletedWork() throws {
        var data = DevData()
        let project = ProjectPlan(name:ManagedValues.seeds[1].name)
        let library = ProjectLibrary(plans:[project])
        data.cases[project.identity] = .init(activity:.practice)
        data.prepareStudy(library:library)
        let tasks = try XCTUnwrap(data.personal)
        var ambiguous = ReportDraft.parse("単元ID：U01\n学習の次の作業：型の違いを説明する\n次の作業：npmでバージョンを確認する")
        ambiguous.project = project.identity
        ambiguous.confirmed = true
        XCTAssertThrowsError(try data.accept(ambiguous))
        var report = ReportDraft.parse("単元ID：U01\n学習の次の作業：型の違いを説明する\n現在の段階：環境確認\n次の作業：npmでバージョンを確認する")
        report.project = project.identity
        XCTAssertThrowsError(try data.accept(report))
        XCTAssertTrue(data.suggestedWork(.theory,library:library).isEmpty)
        report.confirmed = true
        try data.accept(report)
        XCTAssertEqual(data.suggestedWork(.theory,library:library),["型の違いを説明する"])
        XCTAssertEqual(data.suggestedWork(.practice,library:library),["npmでバージョンを確認する"])
        XCTAssertEqual(data.personal,tasks)
        let item = try XCTUnwrap(tasks.currentWork(.theory))
        try data.personal?.toggle(item.id,on:first)
        XCTAssertTrue(data.existingStudyAction(LearningPlan.units[0].action,in:library,stage:.theory))
        XCTAssertTrue(data.existingStudyAction(LearningPlan.units[0].taskTitle,in:library,stage:.theory))
        XCTAssertFalse(data.existingStudyAction("別の作業",in:library,stage:.theory))
        let id = try data.personal?.setWork(.theory,input:"型の違いを説明する",on:second)
        XCTAssertNotEqual(item.id,id)
        XCTAssertEqual(data.reports?.first?.original,report.original)
        XCTAssertEqual(LearningSummary(data.learning ?? []).axes.map(\.achieved),[0,0,0,0])
    }
}

extension StudyActionTests {
    func testRenameOfFirstLessonStillRecognizesBothTransfersAndNeverRevivesIt() throws {
        var data = DevData()
        data.prepareStudy(library:.init())
        let original = try XCTUnwrap(data.personal?.currentWork(.theory)?.id)
        let edited = try data.personal?.setWork(.theory,input:"U01 講義の2問目から再開",on:first)
        XCTAssertEqual(original,edited)
        XCTAssertTrue(data.existingStudyAction(LearningPlan.units[0].taskTitle,in:.init(),stage:.theory))
        try data.personal?.toggle(original,on:first)
        XCTAssertTrue(data.existingStudyAction(LearningPlan.units[0].action,in:.init(),stage:.theory))
        XCTAssertNil(data.personal?.currentWork(.theory))
    }

    func testExplicitAdditionalTransferRemainsVisibleAndEditsOnlyItsOwnID() throws {
        var data = DevData()
        data.prepareStudy(library:.init())
        let initial = try XCTUnwrap(data.personal?.currentWork(.theory))
        let text = "U02の例題を解く"
        try data.addStudyAction(.theory,input:text,unit:"U02",project:nil,in:.init(),on:first)
        XCTAssertThrowsError(try data.addStudyAction(.theory,input:text,unit:"U02",project:nil,in:.init(),on:first))
        let rows = data.studyRows(on:second,projects:[]).filter { $0.info.stage == .theory }
        XCTAssertEqual(rows.map(\.title),[initial.title,text])
        let secondRow = try XCTUnwrap(rows.last)
        XCTAssertTrue(data.studyRows(on:"2027-01-06",projects:[]).isEmpty)
        let id = try data.personal?.setWork(.theory,input:"U02 後半の例題",on:second,target:secondRow.id)
        XCTAssertEqual(id,secondRow.id)
        XCTAssertEqual(data.personal?.currentWork(.theory),initial)
        try data.personal?.toggle(initial.id,on:second)
        XCTAssertEqual(data.personal?.currentWork(.theory)?.id,id)
        XCTAssertThrowsError(try data.addStudyAction(.theory,input:text,unit:"U02",project:nil,in:.init(),on:second))
        try data.personal?.toggle(secondRow.id,on:second)
        XCTAssertThrowsError(try data.addStudyAction(.theory,input:text,unit:"U02",project:nil,in:.init(),on:"2026-12-29"))
        XCTAssertEqual(data.personal?.plan.steps.count,4)
    }

    func testProjectSuggestionConsumedWithStageAndProjectUndoBoundaries() throws {
        var data = DevData()
        var plan = ProjectPlan(name:ManagedValues.seeds[0].name)
        let firstAction = try data.toToday(title:LearningPlan.units[0].action,unit:"U01",plan:plan,on:first)
        plan = firstAction.plan
        data.info[plan.identity] = firstAction.fields
        let name = "U02の演習を続ける"
        data.cases[plan.identity] = .init(activity:.theory,proposedNext:name)
        data.prepareStudy(library:ProjectLibrary(plans:[plan]))
        let id = firstAction.stepID
        XCTAssertThrowsError(try data.checkStudyToggle(plan,step:id,in:.init(plans:[plan]),on:"2027-01-06"))
        try data.checkStudyToggle(plan,step:id,in:.init(plans:[plan]),on:first)
        plan.toggle(id,on:first)
        plan.steps[0].completedDay = first
        let library = ProjectLibrary(plans:[plan])
        try data.checkStudyToggle(plan,step:id,in:library,on:first)
        try data.addStudyAction(.theory,input:name,unit:nil,project:plan,in:library,on:first)
        XCTAssertNil(data.cases[plan.identity]?.proposedNext)
        XCTAssertThrowsError(try data.checkStudyToggle(plan,step:id,in:library,on:first))
        plan.toggle(id,on:first)
        plan.steps[0].completedDay = nil
        let restored = ProjectLibrary(plans:[plan])
        let queue = ProjectOverview.collect(posts:[],days:[:],library:restored)
        let projects = Today.items(day:second,queue:queue,info:[:],activities:data.activities,scoped:data.info)
        let rows = data.studyRows(on:second,projects:projects).filter { $0.info.stage == .theory }
        XCTAssertEqual(rows.count,2)
        XCTAssertEqual(Set(rows.map(\.scopedID)).count,2)
        for row in rows {
            let target = try data.editTarget(.theory,scopedID:row.scopedID,in:restored)
            XCTAssertEqual(target?.step.id,row.id)
            XCTAssertEqual(target?.plan == nil,row.isPersonal)
        }
        XCTAssertThrowsError(try data.editTarget(.theory,scopedID:nil,in:restored))
        XCTAssertThrowsError(try data.editTarget(.review,scopedID:rows.first?.scopedID,in:restored))
    }

    func testAgenticProjectCarriesOnHomeOnlyNotCalendar() throws {
        let step = ProjectPlan.Step(title:"レビュー調整")
        let plan = ProjectPlan(name:"Test",steps:[step])
        let projects = ProjectOverview.collect(posts:[],days:[:],library:.init(plans:[plan]))
        let fields = [step.id:TaskInfo(activity:.agentic,scheduledDay:first)]
        XCTAssertTrue(Today.items(day:second,queue:projects,info:fields,activities:[:]).isEmpty)
        XCTAssertEqual(Today.items(day:second,queue:projects,info:fields,activities:[:],carryOverdue:true).first?.id,step.id)
    }
}

extension StudyActionTests {
    func testHomeSelectionOfSuggestionConsumesOneSourceAndRefusesRepeat() throws {
        var data = DevData()
        let project = ProjectPlan(name:"01-ToDo")
        let library = ProjectLibrary(plans:[project])
        let title = "tscの出力を点検する"
        data.cases[project.identity] = .init(activity:.practice,proposedNext:title)
        data.prepareStudy(library:library)
        let initial = try XCTUnwrap(data.personal?.currentWork(.practice)?.id)
        try data.personal?.toggle(initial,on:first)
        try data.saveStudyInput(.practice,input:title,target:nil,in:library,on:first)
        XCTAssertNil(data.cases[project.identity]?.proposedNext)
        let next = try XCTUnwrap(data.personal?.currentWork(.practice)?.id)
        XCTAssertNotEqual(initial,next)
        try data.personal?.toggle(next,on:first)
        XCTAssertThrowsError(try data.saveStudyInput(.practice,input:title,target:nil,in:library,on:second))
        XCTAssertNil(data.personal?.currentWork(.practice))
    }
}

extension StudyActionTests {
    func testBuild33TransferOfLaterUnitKeepsItsOwnerWithoutRepeatingFirstDayOrAProposal() throws {
        var data = DevData()
        let project = ProjectPlan(name:ManagedValues.seeds[0].name)
        let unit = LearningPlan.units[1]
        let transfer = try data.toToday(title:unit.action,unit:unit.id,plan:project,on:first)
        data.info[project.identity] = transfer.fields
        data.cases[project.identity] = .init(activity:.theory,proposedNext:ManagedValues.seeds[0].next)
        let library = ProjectLibrary(plans:[transfer.plan])
        data.prepareStudy(library:library)
        XCTAssertNil(data.cases[project.identity]?.proposedNext)
        XCTAssertEqual(data.info[project.identity]?[transfer.stepID]?.stage,.theory)
        XCTAssertNil(data.personal?.currentWork(.theory))
        XCTAssertThrowsError(try data.addStudyAction(.theory,input:unit.action,unit:unit.id,project:transfer.plan,in:library,on:second))
        let queue = ProjectOverview.collect(posts:[],days:[:],library:library)
        let projects = Today.items(day:second,queue:queue,info:[:],activities:data.activities,scoped:data.info)
        XCTAssertEqual(data.studyRows(on:second,projects:projects).first?.id,transfer.stepID)
        XCTAssertTrue(data.studyRows(on:"2027-01-04",projects:projects).isEmpty)
    }
}

extension StudyActionTests {
    func testPlanEditorCannotRecurReopenDelegateOrSilentlyEraseStudy() throws {
        var data = DevData()
        let proposal = ProjectPlan(name:ManagedValues.seeds[0].name)
        let transfer = try data.toToday(title:LearningPlan.units[0].action,unit:"U01",plan:proposal,on:first)
        data.info[proposal.identity] = transfer.fields
        let plan = transfer.plan
        data.prepareStudy(library:.init(plans:[plan]))
        var edit = plan
        edit.steps[0].setRepeatsDaily(true,on:first)
        XCTAssertThrowsError(try data.validate(old:plan,new:edit,opened:first,today:first))
        edit = plan
        edit.steps[0].title = "Codexが担当"
        XCTAssertThrowsError(try data.validate(old:plan,new:edit,opened:first,today:first))
        edit.steps[0].title = "   "
        XCTAssertThrowsError(try data.validate(old:plan,new:edit,opened:first,today:first))
        edit.steps[0].title = "U01 演習2問目"
        try data.validate(old:plan,new:edit,opened:first,today:first)
        edit = plan
        edit.toggle(transfer.stepID,on:first)
        try data.validate(old:plan,new:edit,opened:first,today:first)
        XCTAssertThrowsError(try data.validate(old:plan,new:edit,opened:"2027-01-06",today:"2027-01-06"))
        edit.steps[0].completedDay = first
        try data.validate(old:edit,new:plan,opened:first,today:first)
        try data.personal?.setWork(.theory,input:"U02の例題を解く",on:first)
        XCTAssertThrowsError(try data.validate(old:edit,new:plan,opened:first,today:first))
        var duplicate = plan
        duplicate.steps[0].title = "U02の例題を解く"
        XCTAssertThrowsError(try data.validate(old:plan,new:duplicate,opened:first,today:first))
        var regular = ProjectPlan(name:"別のプロジェクト",steps:[.init(title:"ログを確認")])
        let before = regular
        regular.steps[0].setRepeatsDaily(true,on:first)
        try data.validate(old:before,new:regular,opened:first,today:first)
    }
}

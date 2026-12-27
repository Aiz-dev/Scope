import Foundation
import XCTest
@testable import PostCore

final class DailyProgressTests: XCTestCase {
    private let first = "2026-12-27"
    private let second = "2026-12-28"

    private func seeded() -> DevData {
        var data = DevData()
        data.prepareStudy(library:.init())
        return data
    }

    func testDotCompletedTheoryKeepsOneOfThreeAndPracticeNextAfterRecordingSuccessor() throws {
        var data = seeded()
        let initial = data.studyRows(on:first,projects:[])
        let theory = try XCTUnwrap(initial.first)
        try data.personal?.toggle(theory.id,on:first)
        let completed = data.studyRows(on:first,projects:[])
        XCTAssertEqual(completed.filter(\.done).count,1)
        XCTAssertEqual(Today.next(in:completed,started:nil)?.info.stage,.practice)
        try data.recordStudyInput(.theory,input:"書いて",target:nil,in:.init(),today:first)
        let today = data.studyRows(on:first,projects:[])
        XCTAssertEqual(today.count,3)
        XCTAssertEqual(today.filter(\.done).count,1)
        XCTAssertEqual(today.map(\.id),initial.map(\.id))
        XCTAssertEqual(Today.next(in:today,started:nil)?.info.stage,.practice)
        XCTAssertFalse(today.contains { $0.title == "書いて" })
        let next = try XCTUnwrap(data.personal?.currentWork(.theory))
        XCTAssertNotEqual(next.id,theory.id)
        XCTAssertEqual(data.personal?.info[next.id]?.scheduledDay,second)
        XCTAssertEqual(data.personal?.info[next.id]?.continuationDay,second)
        XCTAssertEqual(data.studyRows(on:second,projects:[]).map(\.id),[next.id]+initial.dropFirst().map(\.id))
    }
}

extension DailyProgressTests {
    func testEachSuccessorSurvivesReloadWithDailyOrderAndDifferentIDs() throws {
        var data = seeded()
        let stages = StudyStage.allCases
        let rows = data.studyRows(on:first,projects:[])
        var ids = [UUID]()
        for (index,stage) in stages.enumerated() {
            try data.personal?.toggle(rows[index].id,on:first)
            XCTAssertTrue(data.studyCompleted(stage,on:first,in:.init()))
            try data.recordStudyInput(stage,input:"次回の演習 \(index+1)",target:nil,in:.init(),today:first)
            data = try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data))
            let today = data.studyRows(on:first,projects:[])
            XCTAssertEqual(today.map(\.id),rows.map(\.id))
            XCTAssertEqual(today.filter(\.done).count,index+1)
            XCTAssertEqual(Today.next(in:today,started:nil)?.info.stage,stages.dropFirst(index+1).first)
            let next = try XCTUnwrap(data.personal?.currentWork(stage))
            XCTAssertNotEqual(next.id,rows[index].id)
            XCTAssertEqual(today[index].nextStudyID,"personal:" + next.id.uuidString)
            XCTAssertEqual(today[index].nextStudyDay,second)
            ids.append(next.id)
        }
        data.prepareStudy(library:.init())
        let tomorrow = data.studyRows(on:second,projects:[])
        XCTAssertEqual(tomorrow.map(\.id),ids)
        XCTAssertTrue(tomorrow.allSatisfy { !$0.done && !$0.isAdditionalStudy })
        XCTAssertEqual(tomorrow.compactMap(\.info.minutes),[30,40,20])
        XCTAssertEqual(Set(ids).count,3)
        XCTAssertNil(data.learning)
    }

    func testInterruptedWorkKeepsIDAndEmptyStageStartsToday() throws {
        var data = seeded()
        let firstRows = data.studyRows(on:first,projects:[])
        let item = try XCTUnwrap(firstRows.first)
        data.activeTodo = item.scopedID
        try data.recordStudyInput(.theory,input:"例題の2問目に戻る",target:item.id,in:.init(),today:first)
        data = try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data))
        let tomorrow = data.studyRows(on:second,projects:[])
        XCTAssertEqual(tomorrow.map(\.id),firstRows.map(\.id))
        XCTAssertEqual(Today.next(in:tomorrow,started:data.activeTodo)?.id,item.id)
        XCTAssertEqual(tomorrow.first?.title,"例題の2問目に戻る")
        try data.personal?.toggle(item.id,on:second)
        let later = "2026-12-29"
        XCTAssertFalse(data.studyCompleted(.theory,on:later,in:.init()))
        XCTAssertEqual(data.studyRows(on:later,projects:[]).count,2)
        try data.recordStudyInput(.theory,input:"空欄から今日の演習を始める",target:nil,in:.init(),today:later)
        XCTAssertEqual(data.studyRows(on:later,projects:[]).first?.title,"空欄から今日の演習を始める")
    }

    func testCalendarSkipsWeeklyBreakVacationAndAdjacentPauses() throws {
        var tasks = try XCTUnwrap(seeded().personal)
        XCTAssertEqual(try tasks.nextStudyDay(after:"2026-12-31"),"2027-01-01")
        XCTAssertEqual(try tasks.nextStudyDay(after:"2027-01-01"),"2027-01-03")
        XCTAssertEqual(try tasks.nextStudyDay(after:"2027-01-03"),"2027-01-11")
        XCTAssertEqual(try tasks.nextStudyDay(after:"2028-02-28"),"2028-02-29")
        try tasks.configure(restWeekday:2,pauses:[.init(from:"2027-01-03",through:"2027-01-05"),
                                               .init(from:"2027-01-06",through:"2027-01-10")])
        XCTAssertEqual(try tasks.nextStudyDay(after:"2027-01-02"),"2027-01-12")
        XCTAssertThrowsError(try tasks.nextStudyDay(after:"2027-02-29"))
        XCTAssertThrowsError(try tasks.nextStudyDay(after:"2027-1-3"))
    }

    func testVacationPreservesScheduledIDAfterEditingAndRefusesDuplicateOrEarlyToggle() throws {
        var data = seeded()
        let day = "2027-01-03", resume = "2027-01-11"
        let original = try XCTUnwrap(data.personal?.currentWork(.theory))
        try data.personal?.toggle(original.id,on:day)
        try data.recordStudyInput(.theory,input:"次の章を読む",target:nil,in:.init(),today:day)
        let id = try XCTUnwrap(data.personal?.currentWork(.theory)?.id)
        let row = try XCTUnwrap(data.studyRows(on:day,projects:[]).first)
        XCTAssertEqual(row.nextStudyDay,resume)
        XCTAssertEqual(try data.editTarget(.theory,scopedID:row.nextStudyID,in:.init())?.step.id,id)
        try data.recordStudyInput(.theory,input:"次の章の前半",target:id,in:.init(),today:day)
        XCTAssertEqual(data.personal?.info[id]?.scheduledDay,resume)
        XCTAssertEqual(data.personal?.info[id]?.continuationDay,resume)
        let snapshot = data
        XCTAssertThrowsError(try data.recordStudyInput(.theory,input:"次の章を読む",target:nil,in:.init(),today:day))
        XCTAssertThrowsError(try data.recordStudyInput(.theory,input:"二重の後続",target:nil,in:.init(),today:day))
        XCTAssertThrowsError(try data.personal?.toggle(id,on:day))
        XCTAssertThrowsError(try data.personal?.toggle(original.id,on:day))
        for date in ["2027-01-04","2027-01-09","2027-01-10"] {
            XCTAssertTrue(data.studyRows(on:date,projects:[]).isEmpty)
            XCTAssertThrowsError(try data.personal?.toggle(id,on:date))
        }
        XCTAssertEqual(data,snapshot)
        let later = data.studyRows(on:resume,projects:[])
        XCTAssertEqual(later.count,3)
        XCTAssertEqual(later.first?.id,id)
        XCTAssertEqual(later.first?.title,"次の章の前半")
    }

    func testProjectOwnedCompletionAlsoSchedulesPersonalSuccessorForNextStudyDay() throws {
        var data = DevData()
        let project = ProjectPlan(name:ManagedValues.seeds[0].name)
        let transfer = try data.toToday(title:LearningPlan.units[0].action,unit:"U01",plan:project,on:first)
        data.info[project.identity] = transfer.fields
        var plan = transfer.plan
        data.prepareStudy(library:.init(plans:[plan]))
        plan.toggle(transfer.stepID,on:first)
        plan.steps[0].completedDay = first
        let library = ProjectLibrary(plans:[plan])
        let projects = ProjectOverview.collect(posts:[],days:[:],library:library)
        let rows = Today.items(day:first,queue:projects,info:[:],activities:data.activities,scoped:data.info)
        XCTAssertTrue(data.studyCompleted(.theory,on:first,in:library))
        try data.recordStudyInput(.theory,input:"U02に進む",target:nil,in:library,today:first)
        let today = data.studyRows(on:first,projects:rows)
        XCTAssertEqual(today.filter(\.done).map(\.id),[transfer.stepID])
        XCTAssertEqual(today.first?.nextStudyDay,second)
        XCTAssertEqual(Today.next(in:today,started:nil)?.info.stage,.practice)
        XCTAssertEqual(today.first?.nextStudyID,data.studyRows(on:second,projects:[]).first?.scopedID)
        XCTAssertThrowsError(try data.checkStudyToggle(plan,step:transfer.stepID,in:library,on:first))
    }

    func testExplicitAdditionDoesNotRevokeOrEarnDailyProgress() throws {
        var data = seeded()
        let original = try XCTUnwrap(data.personal?.currentWork(.theory))
        try data.addStudyAction(.theory,input:"追加演習",unit:"U02",project:nil,in:.init(),on:first)
        let today = data.studyRows(on:first,projects:[])
        let extra = try XCTUnwrap(today.first { $0.title == "追加演習" })
        XCTAssertTrue(extra.isAdditionalStudy)
        XCTAssertEqual(today.last?.id,extra.id)
        try data.personal?.toggle(extra.id,on:first)
        XCTAssertFalse(data.studyCompleted(.theory,on:first,in:.init()))
        let marked = data.studyRows(on:first,projects:[])
        let daily = Today.progress(in:marked,routines:false)
        XCTAssertEqual(daily.done,0)
        XCTAssertEqual(daily.total,3)
        XCTAssertEqual(Today.next(in:marked,started:nil)?.id,original.id)
        try data.personal?.toggle(original.id,on:first)
        try data.addStudyAction(.theory,input:"追加の確認",unit:"U03",project:nil,in:.init(),on:first)
        try data.recordStudyInput(.theory,input:"翌日の例題",target:nil,in:.init(),today:first)
        let after = data.studyRows(on:first,projects:[])
        XCTAssertEqual(after.filter { !$0.isAdditionalStudy && $0.done }.map(\.id),[original.id])
        XCTAssertEqual(after.filter(\.isAdditionalStudy).count,2)
        XCTAssertEqual(Today.next(in:after,started:nil)?.info.stage,.practice)
        let later = try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data)).studyRows(on:second,projects:[])
        XCTAssertEqual(later.first?.title,"翌日の例題")
        XCTAssertEqual(later.filter(\.isAdditionalStudy).map(\.title),["追加の確認"])
        XCTAssertEqual(Set(later.map(\.id)).count,4)
    }

    func testExplicitAdditionCanBeCheckedAndUndoneIndependentlyOfDailyWork() throws {
        for scheduled in [false,true] {
            var data = seeded()
            let original = try XCTUnwrap(data.personal?.currentWork(.theory))
            if scheduled {
                try data.personal?.toggle(original.id,on:first)
                try data.recordStudyInput(.theory,input:"次の章",target:nil,in:.init(),today:first)
            }
            try data.addStudyAction(.theory,input:"追加の復習",unit:nil,project:nil,in:.init(),on:first)
            let before = data.studyRows(on:first,projects:[])
            let extra = try XCTUnwrap(before.first(where:\.isAdditionalStudy))
            try data.checkStudyToggle(nil,step:extra.id,in:.init(),on:first)
            try data.personal?.toggle(extra.id,on:first)
            XCTAssertThrowsError(try data.checkStudyToggle(nil,step:extra.id,in:.init(),on:second))
            XCTAssertThrowsError(try data.personal?.toggle(extra.id,on:second))
            XCTAssertNoThrow(try data.checkStudyToggle(nil,step:extra.id,in:.init(),on:first))
            XCTAssertNoThrow(try data.personal?.toggle(extra.id,on:first))
            let after = data.studyRows(on:first,projects:[])
            XCTAssertEqual(after.map(\.done),before.map(\.done))
            XCTAssertEqual(after.map(\.id),before.map(\.id))
            XCTAssertEqual(after.first?.nextStudyID,before.first?.nextStudyID)
            if scheduled {
                XCTAssertThrowsError(try data.checkStudyToggle(nil,step:original.id,in:.init(),on:first))
                XCTAssertThrowsError(try data.personal?.toggle(original.id,on:first))
            }
        }
    }

    func testOnlyTheDailyCompletionCanEditItsReservedSuccessor() throws {
        var data = seeded()
        let original = try XCTUnwrap(data.personal?.currentWork(.theory))
        try data.personal?.toggle(original.id,on:first)
        try data.recordStudyInput(.theory,input:"書いて",target:nil,in:.init(),today:first)
        let reserved = try XCTUnwrap(data.personal?.currentWork(.theory))
        try data.addStudyAction(.theory,input:"追加の演習",unit:nil,project:nil,in:.init(),on:first)
        let extra = try XCTUnwrap(data.studyRows(on:first,projects:[]).first(where:\.isAdditionalStudy))
        let editable = try data.editTarget(.theory,scopedID:extra.scopedID,in:.init())
        XCTAssertEqual(editable?.step.id,extra.id)
        try data.personal?.toggle(extra.id,on:first)
        let today = data.studyRows(on:first,projects:[])
        XCTAssertEqual(today.filter(\.canRecordSuccessor).map(\.id),[original.id])
        XCTAssertEqual(today.first(where:\.canRecordSuccessor)?.nextStudyID,"personal:" + reserved.id.uuidString)
        XCTAssertThrowsError(try data.editTarget(.theory,scopedID:extra.scopedID,in:.init()))
        XCTAssertEqual(data.personal?.currentWork(.theory),reserved)
    }

    func testRestoredUnmarkedRowsPreferTodaysCompletionAndKeepOtherIDs() throws {
        var data = seeded()
        let pending = try XCTUnwrap(data.personal?.currentWork(.theory))
        let completed = try XCTUnwrap(data.personal?.setWork(.theory,input:"復元された演習",on:first,enqueue:true))
        try data.personal?.toggle(completed,on:first)
        data = try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data))
        let today = data.studyRows(on:first,projects:[])
        XCTAssertEqual(today.first?.id,completed)
        XCTAssertEqual(today.first?.nextStudyID,"personal:" + pending.id.uuidString)
        XCTAssertEqual(try data.editTarget(.theory,scopedID:today.first?.nextStudyID,in:.init())?.step.id,pending.id)
        try data.recordStudyInput(.theory,input:"同じIDで継続",target:pending.id,in:.init(),today:first)
        XCTAssertEqual(data.personal?.currentWork(.theory)?.title,"同じIDで継続")
        XCTAssertEqual(data.studyRows(on:first,projects:[]).first?.id,completed)
        XCTAssertEqual(today.filter(\.isAdditionalStudy).map(\.id),[pending.id])
        XCTAssertEqual(Today.progress(in:today,routines:false).done,1)
        XCTAssertEqual(Today.progress(in:today,routines:false).total,3)
        XCTAssertEqual(Today.next(in:today,started:nil)?.info.stage,.practice)
        XCTAssertEqual(data.studyRows(on:second,projects:[]).first?.id,pending.id)
    }

    func testManualAndAgenticStillAppearDuringBreak() throws {
        var data = seeded()
        var local = try XCTUnwrap(data.personal)
        for kind:DevActivity? in [nil,.agentic] {
            var draft = TaskDraft(plan:local.plan,step:nil,info:.init(activity:kind,scheduledDay:first))
            draft.title = kind == nil ? "本人の作業" : "案件の確認"
            try local.apply(draft,on:first)
        }
        data.personal = local
        let rest = data.studyRows(on:"2027-01-04",projects:[])
        XCTAssertEqual(rest.map(\.title),["本人の作業","案件の確認"])
        XCTAssertTrue(rest.allSatisfy { !$0.isAdditionalStudy && $0.info.stage == nil })
        try data.personal?.toggle(rest[0].id,on:"2027-01-04")
        XCTAssertEqual(data.studyRows(on:"2027-01-05",projects:[]).map(\.id),[rest[1].id])
    }
}

import Foundation
import XCTest
@testable import PostCore

final class TodayTransferTests:XCTestCase {
    let day = "2026-12-27"

    func testLearningRepeatFromBothTabsDoesNotRecogniseMastery() throws {
        var data = DevData()
        let seed = ManagedValues.seeds[0]
        let plan = ProjectPlan(name:seed.name)
        let value = try XCTUnwrap(seed.next)
        let result = try data.toToday(title:value,unit:"U01",plan:plan,on:day)
        XCTAssertEqual(result.plan.steps.count,1)
        let step = try XCTUnwrap(result.plan.steps.first)
        data.info[plan.identity] = result.fields
        let again = try data.toToday(title:value,plan:result.plan,on:day)
        XCTAssertEqual(again.plan.steps.map(\.id),[step.id])
        XCTAssertEqual(result.fields[step.id]?.theme,"U01")
        XCTAssertTrue(try XCTUnwrap(result.fields[step.id]).includes(step,in:result.plan,on:"2026-12-28"))
        XCTAssertNil(data.learning)
    }

    func testFromProjectPreservesIdentityAndDeadlineSkipsDelegated() throws {
        let step = ProjectPlan.Step(title:"次")
        let plan = ProjectPlan(name:"案件",steps:[step])
        var data = DevData()
        data.info[plan.identity] = [step.id:TaskInfo(scheduledDay:"2027-01-25",deadline:"2027-02-02")]
        let out = try data.toToday(title:step.title,plan:plan,step:step,on:day)
        XCTAssertEqual(out.plan,plan)
        XCTAssertEqual(out.fields[step.id]?.deadline,"2027-02-02")
        XCTAssertEqual(out.fields[step.id]?.scheduledDay,day)
        data.info[plan.identity]?[step.id]?.delegated = true
        XCTAssertThrowsError(try data.toToday(title:step.title,plan:plan,step:step,on:day))
        XCTAssertThrowsError(try data.toToday(title:"  ",plan:plan,on:day))
        XCTAssertThrowsError(try data.toToday(title:"授業",unit:"E99",plan:nil,on:day))
    }

    func testNoResurrectionWithoutLearningProjectAndNoRoutineCarry() throws {
        var data = DevData()
        let out = try data.toToday(title:"復習する",unit:"E04",plan:nil,on:day)
        XCTAssertTrue(out.personal)
        data.personal = out.local
        let again = try data.toToday(title:"復習する",unit:"E04",plan:nil,on:"2026-12-28")
        XCTAssertEqual(again.plan.steps.count,1)
        XCTAssertEqual(again.local.items(on:"2026-12-29").first?.title,"復習する")
        XCTAssertNil(data.planCheckpoint)
        let daily = ProjectPlan.Step(title:"練習",repeatsDaily:true)
        let routine = ProjectPlan(name:"旧案件",steps:[daily])
        let copy = try data.toToday(title:"練習",plan:routine,step:daily,on:day)
        XCTAssertNil(copy.fields[daily.id]?.continuationDay)
        XCTAssertEqual(copy.plan.steps.count,1)
    }

    func testFirstLessonContinuesAfterBlankNextWorkWithoutMergingExplicitWork() throws {
        let unit = try XCTUnwrap(LearningPlan.unit("U01"))
        var data = DevData()
        let course = ProjectPlan(name:ManagedValues.seeds[0].name)
        let first = try data.toToday(title:unit.action,unit:unit.id,plan:course,on:day)
        data.info[course.identity] = first.fields
        var entry = unit.draft()
        entry.state = .learning
        entry.next = ""
        try data.addLearning(entry)
        data = try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(data))
        let record = try XCTUnwrap(LearningSummary(data.learning ?? []).record(for:unit))
        XCTAssertEqual(record.state,.learning)
        XCTAssertEqual(record.next,"")
        let title = unit.id + " " + unit.title
        let again = try data.toToday(title:title,unit:unit.id,plan:first.plan,on:day)
        XCTAssertEqual(again.stepID,first.stepID)
        XCTAssertEqual(again.plan,first.plan)
        XCTAssertEqual(again.fields,first.fields)
        var revision = record.revision()
        revision.next = title + "（第2回）"
        try data.addLearning(revision)
        let second = try data.toToday(title:revision.next,unit:unit.id,plan:first.plan,on:day)
        XCTAssertNotEqual(second.stepID,first.stepID)
        XCTAssertEqual(second.plan.steps.map(\.title),[unit.action,revision.next])
    }

    func testPlainFirstLessonMatchesInitialTitleAfterRenameAndAcrossTabs() throws {
        let unit = try XCTUnwrap(LearningPlan.unit("U01"))
        let title = unit.id + " " + unit.title
        var data = DevData()
        let plain = try data.toToday(title:title,unit:unit.id,plan:nil,on:day)
        data.personal = plain.local
        data.personal?.plan.steps[0].title = "本人が付けた題名"
        let again = try data.toToday(title:unit.action,unit:unit.id,plan:nil,on:"2026-12-28")
        XCTAssertEqual(again.stepID,plain.stepID)
        XCTAssertEqual(again.plan.steps.map(\.title),["本人が付けた題名"])
        let plan = ProjectPlan(name:ManagedValues.seeds[0].name)
        let started = try data.toToday(title:title,unit:unit.id,plan:plan,on:day)
        data.info[plan.identity] = started.fields
        let project = try data.toToday(title:unit.action,plan:started.plan,on:day)
        XCTAssertEqual(project.stepID,started.stepID)
        XCTAssertEqual(project.plan,started.plan)
    }
}

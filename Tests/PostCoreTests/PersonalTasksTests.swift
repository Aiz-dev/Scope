import Foundation
import XCTest
@testable import PostCore

final class PersonalTasksTests: XCTestCase {
    let start = "2026-12-27"
    let next = "2026-12-28"

    // Simulate a read and save of an archive that already has local rows.
    private func roundTrip(_ step: ProjectPlan.Step, minutes: Int) throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let original = ProjectPlan(name: "", steps: [step])
        let fields = [step.id: TaskInfo(minutes: minutes)]
        let local: [String: Any] = [
            "plan": try JSONSerialization.jsonObject(with: encoder.encode(original)),
            "info": try JSONSerialization.jsonObject(with: encoder.encode(fields)),
            "restWeekday": 7, "pauses": []
        ]
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(DevData())) as? [String: Any])
        root["personal"] = local
        let decoded = try decoder.decode(DevData.self, from: JSONSerialization.data(withJSONObject: root))
        let copy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(decoded)) as? [String: Any])
        let tasks = try XCTUnwrap(copy["personal"] as? [String: Any], "端末内タスクが再保存時に消失")
        let plan = try XCTUnwrap(tasks["plan"])
        let info = try XCTUnwrap(tasks["info"])
        XCTAssertEqual(try decoder.decode(ProjectPlan.self, from: JSONSerialization.data(withJSONObject: plan)), original)
        XCTAssertEqual(try decoder.decode([UUID:TaskInfo].self, from: JSONSerialization.data(withJSONObject: info)), fields)
    }

    func testRoutineDailyHistoryRoundTrip() throws {
        try roundTrip(.init(title: "TS体系学習", repeatsDaily: true, dailyDoneDays: [start,next]), minutes: 30)
    }

    func testSingleCompletionRoundTrip() throws {
        try roundTrip(.init(title: "案件なし", done: true, completedDay: next), minutes: 10)
    }
}

extension PersonalTasksTests {
    private func append(_ text: String, to tasks: inout PersonalTasks, info: TaskInfo = TaskInfo()) throws -> UUID {
        var draft = TaskDraft(plan: tasks.plan, step: nil, info: info)
        draft.title = text
        try tasks.apply(draft, on: start)
        return try XCTUnwrap(tasks.plan.steps.last?.id)
    }

    func testExplicitSixDayScheduleAndRestBoundaries() throws {
        var local = PersonalTasks()
        XCTAssertTrue(local.plan.steps.isEmpty)
        XCTAssertTrue(local.items(on: start).isEmpty)
        local.installRoutines()
        let original = local
        local.installRoutines()
        XCTAssertEqual(local, original)
        let rows = local.items(on: start)
        XCTAssertEqual(rows.map(\.title), ["TS体系学習", "01-ToDo実践開発", "復習・学習記録"])
        XCTAssertEqual(rows.map(\.activity), [.theory, .practice, .theory])
        XCTAssertEqual(rows.map(\.info.minutes), [30, 40, 20])
        XCTAssertTrue(rows.allSatisfy { $0.isRoutine && $0.isPersonal && !$0.done && $0.info.deadline == nil })
        for day in ["2026-12-27", next, "2026-12-29", "2026-12-30", "2026-12-31", "2027-01-01", "2027-01-03", "2027-01-11"] {
            XCTAssertEqual(local.items(on: day).count, 3, day)
        }
        for day in ["2026-12-26", "2027-01-02", "2027-01-04", "2027-01-05", "2027-01-10"] {
            XCTAssertTrue(local.items(on: day).isEmpty, day)
            XCTAssertNotNil(local.routineStatus(on: day))
            let id = try XCTUnwrap(rows.first?.id)
            XCTAssertThrowsError(try local.toggle(id, on: day))
        }
    }

    func testChangingWeekdayPausesAndUndoPreservesPriorHistory() throws {
        var local = PersonalTasks()
        local.installRoutines()
        let id = try XCTUnwrap(local.items(on: start).first?.id)
        try local.toggle(id, on: start)
        XCTAssertEqual(local.items(on: next).filter(\.done).count, 0)
        try local.toggle(id, on: next)
        try local.toggle(id, on: next)
        XCTAssertEqual(local.plan.steps.first?.dailyDoneDays, [start])
        let day = PersonalTasks.Pause(from: next, through: next)
        try local.configure(restWeekday: 1, pauses: [day, .init(from: "2026-12-30", through: "2027-01-01"), day])
        XCTAssertEqual(local.pauses.count, 2)
        XCTAssertEqual(local.items(on: start).filter(\.done).map(\.id), [id])
        for date in [next, "2026-12-30", "2026-12-31", "2027-01-01", "2027-01-03"] {
            XCTAssertTrue(local.items(on: date).isEmpty, date)
        }
        for date in ["2026-12-29", "2027-01-02", "2027-01-04"] {
            XCTAssertEqual(local.items(on: date).count, 3, date)
        }
        let copy = try JSONDecoder().decode(PersonalTasks.self, from: JSONEncoder().encode(local))
        XCTAssertEqual(copy, local)
        XCTAssertEqual(copy.items(on: start).first?.done, true)
    }

    func testInvalidInputCannotPartlyUpdateTasksOrCalendar() throws {
        var local = PersonalTasks()
        local.installRoutines()
        let before = local
        for invalid in [0,8] { XCTAssertThrowsError(try local.configure(restWeekday: invalid, pauses: [])) }
        for invalid in ["2026-02-30","not a day","2026-12-3","2026-12-29"] {
            XCTAssertThrowsError(try local.configure(restWeekday: 2, pauses: [.init(from: invalid, through: next)]))
        }
        let id = try XCTUnwrap(local.plan.steps.first?.id)
        XCTAssertThrowsError(try local.toggle(id, on: "2026-12-99"))
        XCTAssertThrowsError(try local.toggle(UUID(), on: next))
        XCTAssertThrowsError(try append(" ", to: &local))
        XCTAssertThrowsError(try append("日付", to: &local, info: .init(deadline: "2026-02-30")))
        XCTAssertThrowsError(try append("時間", to: &local, info: .init(minutes: 0)))
        XCTAssertEqual(local, before)
    }

    func testSingleWithoutActivityEditUndoAndIsolation() throws {
        var local = PersonalTasks()
        let id = try append("  返信  ", to: &local)
        local.installRoutines()
        XCTAssertEqual(local.items(on: start).map(\.isRoutine), [true,true,true,false])
        XCTAssertEqual(local.items(on: start).last?.title, "返信")
        XCTAssertNil(local.items(on: start).last?.info.deadline)
        XCTAssertNil(local.items(on: start).last?.activity)
        XCTAssertEqual(local.items(on: "2027-01-04").map(\.id), [id])
        let step = try XCTUnwrap(local.plan.steps.first { $0.id == id })
        var edit = TaskDraft(plan: local.plan, step: step, info: try XCTUnwrap(local.info[id]))
        edit.title = "返信する"
        edit.info.deadline = "2027-01-14"
        try local.apply(edit, on: start)
        XCTAssertThrowsError(try local.apply(edit, on: start))
        try local.toggle(id, on: start)
        XCTAssertEqual(local.plan.steps.first { $0.id == id }?.completedDay, start)
        XCTAssertEqual(local.items(on: start).filter(\.done).map(\.id), [id])
        XCTAssertFalse(local.items(on: next).contains { $0.id == id })
        try local.toggle(id, on: start)
        XCTAssertNil(local.plan.steps.first { $0.id == id }?.completedDay)
        XCTAssertEqual(local.items(on: next).last?.info.deadline, "2027-01-14")
        XCTAssertEqual(local.items(on: next).last?.title, "返信する")
        _ = try append("委任", to: &local, info: .init(delegated: true))
        XCTAssertEqual(local.items(on: next).count, 4)
        let other = ProjectPlan(name: "personal", steps: [.init(id: id, title: "同じID", repeatsDaily: true)])
        let queue = ProjectOverview.collect(posts: [], days: [:], library: .init(plans: [other]))
        let row = try XCTUnwrap(Today.items(day: next, queue: queue, info: [:], activities: [other.id:.practice]).first)
        XCTAssertTrue(row.isRoutine)
        XCTAssertFalse(row.isPersonal)
        XCTAssertNotEqual(row.scopedID, local.items(on: next).last?.scopedID)
    }

    func testStartedSingleAndReschedulingDoNotCopyHandoffOrAffectRoutines() throws {
        let step = ProjectPlan.Step(title: "続き")
        let plan = ProjectPlan(name: "test", steps: [step])
        let info = TaskInfo(scheduledDay: start, handoff: "source", continuationDay: start)
        XCTAssertFalse(info.includes(step, in: plan, on: "2026-12-26"))
        XCTAssertTrue(info.includes(step, in: plan, on: next))
        var edit = TaskDraft(plan: plan, step: step, info: info)
        edit.info.scheduledDay = "2027-01-12"
        edit.parts = ["別作業"]
        let result = try edit.change(on: next)
        let change = try XCTUnwrap(result.info[step.id])
        XCTAssertNil(change.continuationDay)
        XCTAssertFalse(change.includes(step, in: plan, on: next))
        XCTAssertEqual(change.handoff, "source")
        let split = try XCTUnwrap(result.plan.steps.last)
        XCTAssertNil(result.info[split.id]?.handoff)
        XCTAssertNil(result.info[split.id]?.continuationDay)
        var daily = step
        daily.repeatsDaily = true
        XCTAssertFalse(TaskInfo(scheduledDay: next, continuationDay: start).includes(daily, in: plan, on: start))
    }

    func testOldDataAndReloadPreserveLearningAndLibrary() throws {
        let raw = Data(#"{"version":1,"info":{},"cases":{}}"#.utf8)
        var old = try JSONDecoder().decode(DevData.self, from: raw)
        XCTAssertNil(old.personal)
        old.learning = [LearningEntry()]
        old.planCheckpoint = try JSONEncoder().encode(ProjectLibrary())
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("archive.json")
        try JSONEncoder().encode(old).write(to: url)
        var local = PersonalTasks()
        local.installRoutines()
        let id = try append("予定", to: &local, info: .init(scheduledDay: next))
        XCTAssertFalse(local.items(on: start).contains { $0.id == id })
        try local.toggle(id, on: next)
        let routineID = try XCTUnwrap(local.plan.steps.first?.id)
        try local.toggle(routineID, on: start)
        try DevArchive.commit(at: url, from: old) { $0.personal = local }
        let reloaded = try DevArchive.read(url)
        XCTAssertEqual(reloaded.learning, old.learning)
        XCTAssertEqual(reloaded.planCheckpoint, old.planCheckpoint)
        XCTAssertEqual(reloaded.personal, local)
        XCTAssertEqual(reloaded.personal?.items(on: next).filter(\.done).map(\.id), [id])
        XCTAssertThrowsError(try DevArchive.commit(at: url, from: old) { $0.personal = nil })
    }
}

extension PersonalTasksTests {
    func testHomePrefersStartedThenPendingAndSeparatesProgress() throws {
        var local = PersonalTasks()
        local.installRoutines()
        let id = try append("返信", to: &local)
        let initial = local.items(on: start)
        let started = try XCTUnwrap(initial.last?.scopedID)
        XCTAssertEqual(Today.next(in: initial, started: nil)?.id, initial.first?.id)
        XCTAssertEqual(Today.next(in: initial, started: started)?.id, id)
        try local.toggle(id, on: start)
        var rows = local.items(on: start)
        let delegated = TodayItem(id: UUID(), project: .unassigned, title: "委任", info: .init(delegated: true),
                                  activity: .practice, done: false, isPersonal: true, isRoutine: true)
        rows.insert(delegated, at: 0)
        XCTAssertEqual(Today.next(in: rows, started: started)?.id, initial.first?.id)
        let routine = Today.progress(in: rows, routines: true)
        let singles = Today.progress(in: rows, routines: false)
        XCTAssertEqual(routine.total, 3)
        XCTAssertEqual(routine.done, 0)
        XCTAssertEqual(singles.total, 1)
        XCTAssertEqual(singles.done, 1)
        XCTAssertNil(Today.next(in: [delegated], started: started))
    }
}

extension PersonalTasksTests {
    func testExplicitHandoffIncludesOnlyPersonalSinglesWithoutActivity() throws {
        let old = ProjectPlan.Step(title: "未分類")
        let manual = ProjectPlan.Step(title: "今日に追加")
        let delegated = ProjectPlan.Step(title: "AIに委任")
        let routine = ProjectPlan.Step(title: "毎日", repeatsDaily: true)
        let project = ProjectPlan(name: "開発", steps: [old, manual, delegated, routine])
        let queue = ProjectOverview.collect(posts: [], days: [:], library: .init(plans: [project]))
        let extra: [UUID:TaskInfo] = [
            manual.id: .init(handoff: "manual", continuationDay: start),
            delegated.id: .init(delegated: true, handoff: "ai", continuationDay: start),
            routine.id: .init(handoff: "old", continuationDay: start)
        ]
        let rows = Today.items(day: next, queue: queue, info: extra, activities: [:])
        XCTAssertEqual(rows.map(\.id), [manual.id])
        XCTAssertNil(rows.first?.activity)
        XCTAssertEqual(rows.first?.info.continuationDay, start)
    }
}

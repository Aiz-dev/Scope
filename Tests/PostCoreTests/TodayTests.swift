import Foundation
import XCTest
@testable import PostCore

final class TodayTests: XCTestCase {
    let today = "2026-12-27"
    let tomorrow = "2026-12-28"

    func testDayActivityIncludesDailyExactlyOncePerDate() throws {
        var plan = ProjectPlan(name: "学習", steps: [.init(title: "テーマを説明する", repeatsDaily: true)])
        let id = plan.steps[0].id
        func snapshot(on day: String) -> DayActivity {
            DayActivity(date: day, library: .init(plans: [plan]), posts: [], log: .init())
        }
        XCTAssertTrue(plan.toggle(id, on: today))
        XCTAssertEqual(snapshot(on: today).rows.map(\.id), [id])
        XCTAssertEqual(snapshot(on: tomorrow).taskCount, 0)
        var day = DayLog()
        let activity = snapshot(on: today)
        XCTAssertEqual(activity.append(activity.available, to: &day), 1)
        XCTAssertEqual(day.importCompleted([plan], on: today), 0)
        XCTAssertTrue(plan.toggle(id, on: tomorrow))
        XCTAssertTrue(plan.toggle(id, on: tomorrow))
        XCTAssertEqual(snapshot(on: tomorrow).taskCount, 0)
        XCTAssertEqual(snapshot(on: today).taskCount, 1)
    }
}

extension TodayTests {
    func testSnapshotIsPersonalDeduplicatedAndOrdered() throws {
        let routine = ProjectPlan.Step(title: "説明", repeatsDaily: true)
        let project = ProjectPlan(name: "Theory", steps: [
            routine, .init(title: "Codexが実装"), .init(title: "過去", done: true),
            .init(title: "次回"), .init(title: "日付なしの作業"), .init(title: "期限だけ")
        ], aliases: ["original"])
        let practice = ProjectPlan(name: "実践", steps: [.init(title: "01-ToDo")])
        let other = ProjectPlan(name: "旧記録", steps: [.init(title: "課題")])
        let blocked = ProjectPlan(name: "保留", steps: [.init(title: "保留中")], status: .paused)
        let projects = ProjectOverview.collect(posts: [], days: [:], library: .init(plans: [project, practice, other, blocked]))
        let queue = ProjectOverview.homeQueue(in: projects, order: [practice.id, project.id])
        let info: [UUID: TaskInfo] = [
            project.steps[1].id: .init(delegated: true),
            project.steps[3].id: .init(scheduledDay: tomorrow),
            project.steps[4].id: .init(activity: .agentic),
            project.steps[5].id: .init(deadline: tomorrow)
        ]
        let rows = Today.items(day: today, queue: queue + queue, info: info, activities: ["original": .theory, practice.id: .practice, blocked.id: .agentic])
        XCTAssertEqual(rows.map(\.title), ["01-ToDo", "説明", "日付なしの作業", "期限だけ"])
        XCTAssertEqual(rows.map(\.activity), [.practice, .theory, .agentic, .theory])
        XCTAssertFalse(rows.contains(where: \.done))
    }

    func testFiveTasksProgressUndoRolloverAndReload() throws {
        var library = ProjectLibrary(plans: [
            .init(name: "学習", steps: [.init(title: "読む", done: true, completedDay: today), .init(title: "説明", repeatsDaily: true)]),
            .init(name: "01-ToDo", steps: [.init(title: "実装")]),
            .init(name: "Scope", steps: [.init(title: "判断", done: true, completedDay: today), .init(title: "確認")])
        ])
        let order = library.plans.map(\.id)
        let activity: [String: DevActivity] = [order[0]: .theory, order[1]: .practice, order[2]: .agentic]
        let id = library.plans[0].steps[1].id
        let info = [id: TaskInfo(scheduledDay: today, time: "18:30", deadline: tomorrow, minutes: 30, theme: "U01")]
        func snapshot(on day: String) -> [TodayItem] {
            let projects = ProjectOverview.collect(posts: [], days: [:], library: library)
            return Today.items(day: day, queue: ProjectOverview.homeQueue(in: projects, order: order), info: info, activities: activity)
        }
        XCTAssertTrue(snapshot(on: "2026-12-26").allSatisfy { $0.id != id })
        XCTAssertEqual(snapshot(on: today).count, 5)
        XCTAssertEqual(snapshot(on: today).filter(\.done).count, 2)
        XCTAssertTrue(library.plans[0].toggle(id, on: today))
        library = try JSONDecoder().decode(ProjectLibrary.self, from: JSONEncoder().encode(library))
        let reloaded = snapshot(on: today)
        XCTAssertEqual(reloaded.count, 5)
        XCTAssertEqual(reloaded.filter(\.done).count, 3)
        XCTAssertEqual(reloaded.first { !$0.done }?.project.name, "01-ToDo")
        XCTAssertEqual(snapshot(on: tomorrow).first { !$0.done }?.id, id)
        XCTAssertTrue(library.plans[0].toggle(id, on: today))
        XCTAssertEqual(snapshot(on: today).filter(\.done).count, 2)
        XCTAssertEqual(snapshot(on: today).first { !$0.done }?.id, id)
        XCTAssertEqual(snapshot(on: today).first { $0.id == id }?.info.deadline, tomorrow)
        XCTAssertEqual(try JSONDecoder().decode([UUID: TaskInfo].self, from: JSONEncoder().encode(info)), info)
    }

    func testSplitRetainsOriginalIdentityAndDeadlineWhenRescheduling() throws {
        let step = ProjectPlan.Step(title: "実装", priority: .high, sourceMemo: UUID())
        let plan = ProjectPlan(name: "実践", steps: [step, .init(title: "レビュー")])
        var draft = TaskDraft(plan: plan, step: step, info: .init(activity: .practice, scheduledDay: today, time: "14:00", deadline: tomorrow, minutes: 40, theme: "U01"))
        draft.info.scheduledDay = tomorrow
        draft.title = " 型を定義 "
        draft.parts = ["  関数を書く  ", " ", "テスト"]
        let change = try draft.change()
        XCTAssertEqual(change.plan.steps.map(\.title), ["型を定義", "関数を書く", "テスト", "レビュー"])
        let original = change.plan.steps[0]
        XCTAssertEqual(original.id, step.id)
        XCTAssertEqual(original.priority, .high)
        XCTAssertEqual(original.sourceMemo, step.sourceMemo)
        let detail = try XCTUnwrap(change.info[original.id])
        XCTAssertEqual(detail.deadline, tomorrow)
        XCTAssertEqual(detail.time, "14:00")
        XCTAssertEqual(detail.scheduledDay, tomorrow)
        let child = try XCTUnwrap(change.info[change.plan.steps[1].id])
        XCTAssertEqual(child.theme, "U01")
        XCTAssertNil(child.time)
        XCTAssertNil(child.minutes)
        XCTAssertEqual(change.info.count, 3)
        draft.info.time = "28:00"
        XCTAssertThrowsError(try draft.change())
        draft.info.time = nil
        draft.info.scheduledDay = "2026-02-31"
        XCTAssertThrowsError(try draft.change())
        draft.info.scheduledDay = today
        draft.title = "  "
        XCTAssertThrowsError(try draft.change())
    }
}

extension TodayTests {
    func testConvertingCompletedDailyToOneOffKeepsTodayUndoableAndPreservesPreviousDays() throws {
        let daily = ProjectPlan.Step(title: "振り返り", repeatsDaily: true, dailyDoneDays: [today, tomorrow])
        let plan = ProjectPlan(name: "学習", steps: [daily])
        var draft = TaskDraft(plan: plan, step: daily, info: TaskInfo(activity: .theory))
        draft.daily = false
        var revised = try draft.change(on: tomorrow).plan
        XCTAssertTrue(revised.isComplete(revised.steps[0], on: tomorrow))
        XCTAssertTrue(revised.toggle(daily.id, on: tomorrow))
        XCTAssertFalse(revised.steps[0].wasCompleted(on: tomorrow))
        XCTAssertTrue(revised.steps[0].wasCompleted(on: today))
    }

    func testAddEditOrderAndOneOffCompletionAcrossDates() throws {
        var library = ProjectLibrary()
        var draft = TaskDraft(plan: .init(name: "新規"), step: nil, info: .init(activity: .agentic, scheduledDay: today, minutes: 15))
        draft.title = "  受入条件を確認  "
        draft.parts = ["検収判断"]
        draft.priority = .high
        let initial = try draft.change()
        try library.save(initial.plan, replacing: nil, launch: false, records: [], today: today)
        let plan = try XCTUnwrap(library.plan("新規"))
        XCTAssertEqual(plan.steps.map(\.title), ["受入条件を確認", "検収判断"])
        let first = plan.steps[0]
        let last = plan.steps[1]
        XCTAssertEqual(first.priority, .high)
        var editing = TaskDraft(plan: plan, step: last, info: try XCTUnwrap(initial.info[last.id]))
        editing.title = "検収"
        editing.info.deadline = tomorrow
        editing.info.minutes = 0
        XCTAssertThrowsError(try editing.change())
        editing.info.minutes = nil
        var edited = try editing.change()
        edited.plan.move(last.id, by: -1)
        try library.save(edited.plan, replacing: plan.id, launch: false, records: [], today: today)
        XCTAssertEqual(library.plans[0].steps.map(\.id), [last.id, first.id])
        let info = initial.info.merging(edited.info) { _, new in new }
        func snapshot(_ day: String) -> [TodayItem] {
            Today.items(day: day, queue: ProjectOverview.collect(posts: [], days: [:], library: library), info: info, activities: [:])
        }
        XCTAssertEqual(snapshot(today).map(\.title), ["検収", "受入条件を確認"])
        XCTAssertTrue(snapshot(tomorrow).isEmpty)
        XCTAssertTrue(edited.plan.toggle(last.id, on: today))
        try library.save(edited.plan, replacing: plan.id, launch: false, records: [], today: today)
        XCTAssertEqual(snapshot(today).filter(\.done).map(\.id), [last.id])
        XCTAssertTrue(snapshot(tomorrow).isEmpty)
        XCTAssertTrue(edited.plan.toggle(last.id, on: today))
        try library.save(edited.plan, replacing: plan.id, launch: false, records: [], today: today)
        XCTAssertEqual(snapshot(today).filter(\.done).count, 0)
        editing.plan = library.plans[0]
        XCTAssertThrowsError(try editing.change())
    }
}

extension TodayTests {
    func testEditingLegacyTitleDoesNotCreateOrRewriteMetadata() throws {
        let step = ProjectPlan.Step(title: "未分類")
        let plan = ProjectPlan(name: "以前の案件", steps: [step])
        var draft = TaskDraft(plan: plan, step: step, info: TaskInfo())
        draft.title = "作業名を修正"
        XCTAssertTrue(try draft.change().info.isEmpty)
        draft.info.activity = .practice
        let change = try draft.change()
        XCTAssertEqual(change.info, [step.id: TaskInfo(activity: .practice)])
        let updated = change.plan.steps[0]
        var again = TaskDraft(plan: change.plan, step: updated, info: draft.info)
        again.priority = .high
        XCTAssertTrue(try again.change().info.isEmpty)
        again.info.activity = nil
        XCTAssertEqual(try again.change().info, [step.id: TaskInfo()])
    }
}

extension TodayTests {
    func testLegacyPlanEditorSavedOnlyDailyFlagCanUndoTodaysMarkOnce() throws {
        let step = ProjectPlan.Step(title: "説明", repeatsDaily: true, dailyDoneDays: [today, tomorrow])
        var plan = ProjectPlan(name: "旧編集からの保存", steps: [step])
        var library = ProjectLibrary(plans: [plan])
        // Reproduce the former editor's persisted shape, even after the editor itself is fixed.
        plan.steps[0].repeatsDaily = false
        try library.save(plan, replacing: plan.id, launch: false, records: [], today: tomorrow)
        library = try JSONDecoder().decode(ProjectLibrary.self, from: JSONEncoder().encode(library))
        plan = library.plans[0]
        func home(_ day: String) -> Bool? {
            let projects = ProjectOverview.collect(posts: [], days: [:], library: library)
            return Today.items(day: day, queue: projects, info: [:], activities: [plan.identity: .theory]).first?.done
        }
        XCTAssertEqual(home(tomorrow), true)
        XCTAssertTrue(plan.isComplete(plan.steps[0], on: tomorrow))
        XCTAssertTrue(plan.toggle(step.id, on: tomorrow))
        try library.save(plan, replacing: plan.id, launch: false, records: [], today: tomorrow)
        let undone = library.plans[0]
        XCTAssertFalse(undone.isComplete(undone.steps[0], on: tomorrow))
        XCTAssertFalse(undone.steps[0].wasCompleted(on: tomorrow))
        XCTAssertEqual(home(tomorrow), false)
        XCTAssertEqual(home(today), true)
        XCTAssertEqual(undone.steps[0].dailyDoneDays, [today])
    }

    func testPreviousDailyDateAfterConvertingOnAnUnfinishedDay() throws {
        let step = ProjectPlan.Step(title: "読解", repeatsDaily: true, dailyDoneDays: [today])
        let plan = ProjectPlan(name: "学習", steps: [step])
        var draft = TaskDraft(plan: plan, step: step, info: .init(scheduledDay: tomorrow))
        draft.daily = false
        let edited = try draft.change(on: tomorrow)
        let row = edited.plan.steps[0]
        XCTAssertTrue(draft.info.includes(row, in: edited.plan, on: today))
        XCTAssertTrue(edited.plan.isComplete(row, on: today))
        XCTAssertFalse(edited.plan.isComplete(row, on: tomorrow))
        XCTAssertTrue(row.wasCompleted(on: today))
        XCTAssertFalse(row.wasCompleted(on: tomorrow))
    }

    func testUnknownOneOffCompletionHasNoDatedCredit() throws {
        let step = ProjectPlan.Step(title: "日付のない旧記録", done: true)
        let plan = ProjectPlan(name: "旧案件", steps: [step])
        let draft = TaskDraft(plan: plan, step: step, info: .init(activity: .practice))
        let edited = try draft.change(on: tomorrow)
        XCTAssertEqual(edited.plan.steps[0], step)
        XCTAssertTrue(edited.plan.isComplete(step, on: tomorrow))
        XCTAssertFalse(draft.info.includes(step, in: edited.plan, on: tomorrow))
        XCTAssertFalse(step.wasCompleted(on: tomorrow))
    }
}

extension TodayTests {
    func testSameStepIDInDifferentPlansRetainsBothActionsWithIndependentCompletion() throws {
        let id = UUID()
        let a = ProjectPlan(name: "体系", steps: [.init(id: id, title: "型を説明", done: true, completedDay: today)])
        let b = ProjectPlan(name: "実践", steps: [.init(id: id, title: "型を実装")], aliases: ["todo"])
        let projects = ProjectOverview.collect(posts: [], days: [:], library: .init(plans: [a, b]))
        let queue = ProjectOverview.homeQueue(in: projects, order: [a.id, b.id])
        let items = Today.items(day: today, queue: queue + queue, info: [:], activities: [a.identity: .theory, b.identity: .practice])
        XCTAssertEqual(items.map(\.title), ["型を説明", "型を実装"])
        XCTAssertEqual(items.map(\.done), [true, false])
        XCTAssertEqual(items.map(\.activity), [.theory, .practice])
        XCTAssertEqual(items.map(\.scopedID), [a.identity + "/" + id.uuidString, "todo/" + id.uuidString])
        let scoped: [String: [UUID: TaskInfo]] = [
            a.identity: [id: .init(activity: .theory, delegated: true)],
            b.identity: [id: .init(activity: .practice, scheduledDay: today, time: "14:00")]
        ]
        let personal = Today.items(day: today, queue: queue, info: [id: TaskInfo(delegated: true)],
                                   activities: [:], scoped: scoped)
        XCTAssertEqual(personal.map(\.title), ["型を実装"])
        XCTAssertEqual(personal.first?.info.time, "14:00")
        XCTAssertTrue(Today.items(day: tomorrow, queue: queue, info: [:], activities: [:], scoped: scoped).isEmpty)
    }
}

extension TodayTests {
    func testBothEditorsUseIdenticalOneOffConversionBeforeAndAfterStorage() throws {
        let days = [today, tomorrow]
        let rows: [ProjectPlan.Step] = [
            .init(title: "前日と本日", repeatsDaily: true, dailyDoneDays: days),
            .init(title: "旧単発と本日", done: true, completedDay: today, repeatsDaily: true, dailyDoneDays: [tomorrow]),
            .init(title: "本日未完了", done: true, completedDay: today, repeatsDaily: true),
            .init(title: "日付のない完了", done: true, repeatsDaily: true)
        ]
        for step in rows {
            let plan = ProjectPlan(name: "編集", steps: [step])
            var edited = plan
            edited.steps[0].setRepeatsDaily(false, on: tomorrow)
            var task = TaskDraft(plan: plan, step: step, info: TaskInfo())
            task.daily = false
            XCTAssertEqual(try task.change(on: tomorrow).plan, edited)
            var library = ProjectLibrary(plans: [plan])
            try library.save(edited, replacing: plan.id, launch: false, records: [], today: tomorrow)
            var restored = try JSONDecoder().decode(ProjectLibrary.self, from: JSONEncoder().encode(library)).plans[0]
            let revised = restored.steps[0]
            XCTAssertFalse(restored.repeatsDaily(revised))
            for date in days { XCTAssertEqual(revised.wasCompleted(on: date), step.wasCompleted(on: date)) }
            if step.wasCompleted(on: tomorrow) {
                XCTAssertTrue(revised.done)
                XCTAssertEqual(revised.completedDay, tomorrow)
                XCTAssertEqual(revised.dailyDoneDays, [today])
                XCTAssertTrue(restored.toggle(step.id, on: tomorrow))
                XCTAssertFalse(restored.isComplete(restored.steps[0], on: tomorrow))
                XCTAssertTrue(restored.steps[0].wasCompleted(on: today))
            } else if step.completedDay != nil {
                XCTAssertFalse(revised.done)
                XCTAssertNil(revised.completedDay)
            } else {
                XCTAssertTrue(revised.done)
                XCTAssertNil(revised.completedDay)
            }
        }
    }
}

extension TodayTests {
    private func collidingPlans(_ shared: UUID) -> [ProjectPlan] {
        let first = ProjectPlan.Step(id: shared, title: "確認", done: true, completedDay: today)
        let second = ProjectPlan.Step(id: shared, title: "確認", repeatsDaily: true, dailyDoneDays: [today])
        return [ProjectPlan(name: "新しい名前", steps: [first], aliases: ["before", "old"]),
                ProjectPlan(name: "別案件", steps: [second])]
    }

    func testLogPickerCanSelectOneTaskPerProjectWhenStepIDsCollide() throws {
        let shared = UUID(), plans = collidingPlans(shared)
        var day = DayLog()
        func snapshot(_ plans: [ProjectPlan]) -> DayActivity {
            DayActivity(date: today, library: .init(plans: plans), posts: [], log: day)
        }
        let start = snapshot(plans)
        XCTAssertEqual(start, snapshot(plans))
        XCTAssertEqual(start.taskCount, 2)
        XCTAssertEqual(start.available.count, 2)
        let pick = try XCTUnwrap(start.rows.first(where: { $0.project == plans[1].name }))
        XCTAssertEqual(start.append([pick.id], to: &day), 1)
        XCTAssertEqual(day.items.map(\.tag), [plans[1].name])
        XCTAssertEqual(day.items.first?.importedStepID, shared)
        XCTAssertEqual(start.append([pick.id], to: &day), 0)
        let reversed = snapshot(plans.reversed())
        XCTAssertEqual(reversed.imported, [pick.id])
        XCTAssertEqual(reversed.available.count, 1)
        XCTAssertEqual(day.importCompleted(plans, on: today), 1)
        XCTAssertEqual(day.items.map(\.tag), [plans[1].name, plans[0].name])
        XCTAssertEqual(Set(day.items.map(\.id)).count, 2)
        XCTAssertTrue(snapshot(plans).available.isEmpty)
        XCTAssertEqual(start.append(start.available, to: &day), 0)
    }

    func testBulkImportCollidingTasksSurvivesReloadRenameAndReimport() throws {
        let shared = UUID(), plans = collidingPlans(shared)
        var day = DayLog()
        XCTAssertEqual(day.importCompleted(plans, on: today), 2)
        XCTAssertEqual(Set(day.items.map(\.id)).count, 2)
        XCTAssertEqual(day.items.compactMap(\.importedStepID), [shared, shared])
        day = try JSONDecoder().decode(DayLog.self, from: JSONEncoder().encode(day))
        var library = ProjectLibrary(plans: plans)
        var renamed = plans[1]
        renamed.name = "改名"
        try library.save(renamed, replacing: plans[1].id, launch: false, records: [], today: today)
        XCTAssertEqual(day.importCompleted(library.plans, on: today), 0)
        let snapshot = DayActivity(date: today, library: library, posts: [], log: day)
        XCTAssertEqual(snapshot.imported.count, 2)
        XCTAssertTrue(snapshot.available.isEmpty)
        let projects = ProjectOverview.collect(posts: [], days: [today: day], library: library)
        XCTAssertEqual(projects.count, 2)
        for project in projects {
            XCTAssertEqual(project.entries.count, 1)
            XCTAssertEqual(project.timeline(dayKey: { _ in self.today }).first?.events.count, 1)
        }
    }

    func testLegacyImportedRowsWithAliasesOnlySuppressTheirOwnProject() throws {
        let shared = UUID(), plans = collidingPlans(shared)
        for oldLogID in [shared, UUID()] {
            let legacy = LogItem(id: oldLogID, tag: "  OLD  ", importedStepID: shared, text: "追記を維持", next: "次")
            var day = DayLog(tagged: [legacy])
            let activity = DayActivity(date: today, library: .init(plans: plans), posts: [], log: day)
            XCTAssertEqual(activity.rows.filter { activity.available.contains($0.id) }.map(\.project), [plans[1].name])
            XCTAssertEqual(activity.append(activity.available, to: &day), 1)
            XCTAssertEqual(day.items.first, legacy)
            XCTAssertEqual(day.items.last?.tag, plans[1].name)
            XCTAssertEqual(Set(day.items.map(\.id)).count, 2)
            XCTAssertEqual(day.importCompleted(plans, on: today), 0)
        }
    }

    func testCombiningDraftsKeepsEachProjectsOriginalImportedStepID() {
        let shared = UUID(), plans = collidingPlans(shared)
        let left = DayLog(tagged: [LogItem(tag: plans[0].name, importedStepID: shared, text: "確認")])
        let right = DayLog(tagged: [LogItem(tag: plans[1].name, importedStepID: shared, text: "確認")])
        var combined = DayDraft(left, base: nil).retainingBoth(with: right)
        XCTAssertEqual(combined.items.compactMap(\.importedStepID), [shared, shared])
        XCTAssertEqual(combined.importCompleted(plans, on: today), 0)
    }
}

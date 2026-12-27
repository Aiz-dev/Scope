import Foundation
import XCTest
@testable import PostCore

final class Scope26Tests: XCTestCase {
    private let today = "2026-12-13"
    private let tomorrow = "2026-12-14"
    private let studyID = "体系開発学習01 | todo"
    private let devID = "dev path/毎日2レッスン"

    func testHomeStaysInOrderThroughBothDailyRoutinesThenOneOffThenResetsTomorrow() throws {
        var library = ProjectLibrary(plans: [
            .init(name: "A task", steps: [.init(title: "one-off")], pinned: true),
            .init(name: "体系開発学習01 | ToDo"),
            .init(name: "Dev Path/毎日2レッスン", steps: [.init(title: "２レッスン/前回少し難しかったものの復習")])
        ])
        XCTAssertTrue(try library.installStudyRoutine(records: []))
        XCTAssertFalse(try library.installStudyRoutine(records: []))
        func current(_ day: String) -> ProjectOverview? {
            let projects = ProjectOverview.collect(posts: [], days: [:], library: library)
            return ProjectOverview.nextHomeProject(on: day,
                in: ProjectOverview.homeQueue(in: projects), completedLogActions: [])
        }
        for expected in [devID, studyID, "a task"] {
            let item = try XCTUnwrap(current(today))
            XCTAssertEqual(item.id, expected)
            var plan = try XCTUnwrap(item.plan)
            let task = try XCTUnwrap(plan.next(on: today))
            if item.id == studyID { XCTAssertEqual(task.title, "毎日2レッスン") }
            XCTAssertTrue(plan.toggle(task.id, on: today))
            try library.save(plan, replacing: plan.id, launch: false, records: [], today: today)
        }
        XCTAssertNil(current(today))
        let saved = try JSONEncoder().encode(library)
        library = try JSONDecoder().decode(ProjectLibrary.self, from: saved)
        XCTAssertNil(current(today))
        XCTAssertEqual(current(tomorrow)?.id, devID)
        XCTAssertEqual(library.plan("a task")?.steps.first?.done, true)
    }

    func testCustomOrderWinsOverPinRecencyAndDoesNotOfferPausedProjects() {
        let library = ProjectLibrary(plans: [
            .init(name: "Dev Path/毎日2レッスン", steps: [.init(title: "study", repeatsDaily: true)], pinned: true),
            .init(name: "体系開発学習01 | ToDo", steps: [.init(title: "practice", repeatsDaily: true)]),
            .init(name: "Paused", steps: [.init(title: "do not show")], status: .paused)
        ])
        let items = ProjectOverview.collect(posts: [], days: [:], library: library)
        let queue = ProjectOverview.homeQueue(in: items, order: ["paused", studyID, devID, studyID])
        XCTAssertEqual(queue.map(\.id), [studyID, devID])
        XCTAssertEqual(ProjectOverview.nextHomeProject(on: today, in: queue, completedLogActions: [])?.id, studyID)
    }

    func testAddingStudyRoutinePreservesExistingTasksAndDoesNotRecreateItAfterIntentionalRemoval() throws {
        let plan = ProjectPlan(name: "体系開発学習01 | ToDo", steps: [.init(title: "JSON", done: true)])
        var library = ProjectLibrary(plans: [plan], launchID: plan.id)
        XCTAssertTrue(try library.installStudyRoutine(records: []))
        var migrated = try XCTUnwrap(library.plan(plan.id))
        XCTAssertEqual(migrated.steps.last, plan.steps.first)
        XCTAssertEqual(library.launchID, plan.id)
        migrated.steps.removeFirst()
        try library.save(migrated, replacing: plan.id, launch: true, records: [])
        XCTAssertFalse(try library.installStudyRoutine(records: []))
        XCTAssertEqual(library.plan(plan.id)?.steps, plan.steps)
    }
}

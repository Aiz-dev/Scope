import Foundation
import XCTest
@testable import PostCore

final class Scope25Tests: XCTestCase {
    private let today = "2026-12-13"
    private let tomorrow = "2026-12-14"

    func testExistingDevPathTaskCompletesForTodayOnlyAndKeepsDailyHistory() throws {
        var lib = ProjectLibrary()
        let plan = ProjectPlan(name: "Dev Path/毎日2レッスン",
            steps: [.init(title: "２レッスン/前回少し難しかったものの復習")])
        try lib.save(plan, replacing: nil, launch: false, records: [])
        var current = try XCTUnwrap(lib.plan(plan.id))
        let id = try XCTUnwrap(current.next(on: today)?.id)
        XCTAssertTrue(current.toggle(id, on: today))
        try lib.save(current, replacing: plan.id, launch: false, records: [], today: today)
        lib = try JSONDecoder().decode(ProjectLibrary.self, from: JSONEncoder().encode(lib))
        current = try XCTUnwrap(lib.plan(plan.id))
        XCTAssertNil(current.next(on: today))
        XCTAssertEqual(current.next(on: tomorrow)?.id, id)
        XCTAssertTrue(current.toggle(id, on: tomorrow))
        var yesterday = DayLog(), nextDay = DayLog()
        XCTAssertEqual(yesterday.importCompleted([current], on: today), 1)
        XCTAssertEqual(yesterday.importCompleted([current], on: today), 0)
        XCTAssertEqual(nextDay.importCompleted([current], on: tomorrow), 1)
        XCTAssertTrue(current.toggle(id, on: tomorrow))
        XCTAssertNotNil(current.next(on: tomorrow))
        XCTAssertNil(current.next(on: today))
    }

    func testDailyCompletionMovesToToDoWithoutOpeningOrChangingTheLog() throws {
        var daily = ProjectPlan(name: "Dev Path", steps: [.init(title: "2 lessons", repeatsDaily: true)])
        let id = try XCTUnwrap(daily.next(on: today)?.id)
        daily.toggle(id, on: today)
        let todo = ProjectPlan(name: "体系開発学習01 | ToDo")
        let paused = ProjectPlan(name: "Pause", steps: [.init(title: "Ignore")], status: .paused)
        let records = [today: DayLog(tagged: [.init(tag: todo.name, text: "昨日の記録", next: "保存処理を試す")])]
        let projects = ProjectOverview.collect(posts: [], days: records, library: .init(plans: [daily, paused, todo]))
        let target = try XCTUnwrap(ProjectOverview.nextHomeProject(on: today,
            in: ProjectOverview.homeQueue(in: projects), completedLogActions: []))
        XCTAssertEqual(target.id, todo.id)
        XCTAssertEqual(target.homeAction(on: today, completedLogActions: []), "保存処理を試す")
        var edited = try XCTUnwrap(target.plan)
        XCTAssertTrue(edited.editNext(nil, title: " JSONを読み込む "))
        XCTAssertEqual(edited.next(on: today)?.title, "JSONを読み込む")
        XCTAssertEqual(records[today]?.items.first?.next, "保存処理を試す")
    }

    func testOrdinaryTaskStaysDoneAndEditingKeepsStepIDAndRecurrence() throws {
        var plan = ProjectPlan(name: "ToDo", steps: [.init(title: "A"), .init(title: "B")])
        let id = try XCTUnwrap(plan.next(on: today)?.id)
        XCTAssertTrue(plan.editNext(id, title: "Renamed"))
        XCTAssertEqual(plan.next(on: today)?.id, id)
        XCTAssertTrue(plan.toggle(id, on: today))
        XCTAssertEqual(plan.next(on: tomorrow)?.title, "B")

        var legacy = ProjectPlan(name: "Dev Path/毎日2レッスン",
            steps: [.init(title: "２レッスン/前回少し難しかったものの復習")])
        let legacyID = try XCTUnwrap(legacy.next(on: today)?.id)
        XCTAssertTrue(legacy.editNext(legacyID, title: "今日の学習"))
        XCTAssertTrue(legacy.toggle(legacyID, on: today))
        XCTAssertNil(legacy.next(on: today))
        XCTAssertEqual(legacy.next(on: tomorrow)?.title, "今日の学習")
    }
}

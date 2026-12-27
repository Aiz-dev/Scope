import Foundation
import XCTest
@testable import PostCore

final class Scope23Tests: XCTestCase {
    func testResumeIgnoresManualOrderExceptPinnedAndExcludesPaused() {
        let new = ProjectPlan(name:"Now",steps:[.init(title:"A",done:true,completedDay:"2026-12-11")])
        let old = ProjectPlan(name:"Old")
        let paused = ProjectPlan(name:"Paused",pinned:true,status:.paused)
        func list(_ first:ProjectPlan) -> [ProjectOverview] {
            ProjectOverview.collect(posts:[],days:[:],library:ProjectLibrary(plans:[first,new,paused]))
                .sorted { $0.name > $1.name }
        }
        XCTAssertEqual(ProjectOverview.resume(in:list(old))?.name,"Now")
        XCTAssertEqual(ProjectOverview.resume(in:list(old),recentID:"old",recentDay:"2026-12-11")?.name,"Old")
        XCTAssertEqual(ProjectOverview.resume(in:list(old),recentID:"old",recentDay:"2026-12-10")?.name,"Now")
        var fixed = old; fixed.pinned = true
        XCTAssertEqual(ProjectOverview.resume(in:list(fixed),recentID:"now",recentDay:"2026-12-12")?.name,"Old")
    }

    func testTagAndKeywordMatchSameEntryAndSupportRenames() throws {
        let lib = ProjectLibrary(plans:[.init(name:"New",aliases:["old"])])
        let row = LogItem(tag:"OLD",text:"SwiftUI",next:"修正")
        let day = DayLog(refs:"参照",tagged:[row,LogItem(tag:"B",text:"別件")])
        let data = ["2026-12-11":day]
        XCTAssertEqual(day.entryCount,3)
        XCTAssertEqual(LogHit.search(data,text:"swift",tag:"New",library:lib).first?.itemID,row.id)
        XCTAssertTrue(LogHit.search(data,text:"別件",tag:"New",library:lib).isEmpty)
        XCTAssertEqual(LogHit.search(data,text:"参照",library:lib).count,1)
        let token = try XCTUnwrap(LogHit.search(data,pending:true,library:lib).first?.token)
        let board = try XCTUnwrap(ProjectOverview.collect(posts:[],days:data,library:lib).first { $0.id == "new" })
        XCTAssertNil(board.pendingEntry([token]))
        XCTAssertTrue(LogHit.search(data,pending:true,done:[token],library:lib).isEmpty)
        var changed = day; changed.items[0].next = "別の作業"
        XCTAssertEqual(LogHit.search(["2026-12-11":changed],pending:true,done:[token],library:lib).count,1)
    }

    func testTimelineDeduplicatesImportsAndRetainsEdits() throws {
        let d = "2026-12-12"
        let task = ProjectPlan.Step(title:"実装",done:true,completedDay:d)
        let plan = ProjectPlan(name:"A",steps:[task,.init(title:"未着手")])
        var log = DayLog()
        XCTAssertEqual(log.importCompleted([plan],on:d),1)
        func events() throws -> [ProjectOverview.Event] {
            let boards = ProjectOverview.collect(posts:[],days:[d:log],library:ProjectLibrary(plans:[plan]))
            return try XCTUnwrap(boards.first?.timeline(dayKey:{ _ in d }).first?.events)
        }
        XCTAssertEqual(try events().count,1)
        log.items[0].next = "テスト"
        XCTAssertEqual(try events().count,2)
    }

    func testProofBoundToRevisionAndConflictWins() throws {
        var proof = SyncProof()
        let key = SyncProof.day("2026-12-12")
        let stamp = try DayLog(text:"初版").digest()
        XCTAssertNotEqual(proof.label(key,nil),"同期済み")
        proof.versions[key] = stamp
        XCTAssertEqual(proof.label(key,stamp),"同期済み")
        XCTAssertNotEqual(proof.label(key,try DayLog(text:"編集").digest()),"同期済み")
        proof.conflicts.insert(key)
        XCTAssertEqual(SyncProof.read(try JSONEncoder().encode(proof)).label(key,stamp),"競合あり")
    }
}

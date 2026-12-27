import Foundation
import XCTest
@testable import PostCore

final class WorkspaceTests: XCTestCase {
    private func fixture() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: dir) }
        return dir.appendingPathComponent("dev.json")
    }

    func testRoundTripAndStaleWrite() throws {
        let url = try fixture()
        let empty = try DevArchive.read(url)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        let id = UUID()
        let changed = try DevArchive.commit(at: url, from: empty) { state in
            state.info["test",default:[:]][id] = TaskInfo(activity: .practice, scheduledDay: "2026-12-27", deadline:"2027-01-10")
        }
        XCTAssertEqual(try DevArchive.read(url), changed)
        let bytes = try Data(contentsOf: url)
        XCTAssertThrowsError(try DevArchive.commit(at:url,from:empty) { $0.info = [:] })
        XCTAssertThrowsError(try DevArchive.commit(at:url,from:changed) { state in
            state.info.removeAll()
            throw CocoaError(.fileWriteOutOfSpace)
        })
        XCTAssertEqual(try Data(contentsOf:url), bytes)
    }

    func testCorruptAndFutureVersionAreReadOnly() throws {
        let url = try fixture()
        for source in ["{", #"{"version":9,"info":{},"cases":{}}"#] {
            try Data(source.utf8).write(to:url)
            XCTAssertThrowsError(try DevArchive.read(url))
            XCTAssertThrowsError(try DevArchive.commit(at:url,from:DevData()) { _ in })
            XCTAssertEqual(try String(contentsOf:url,encoding:.utf8),source)
        }
    }
}

extension WorkspaceTests {
    func testOtherWindowChangesOwnerAndCalendarRolls() throws {
        let url = try fixture()
        let old = ProjectPlan(name:"案件",steps:[.init(title:"判断")])
        var done = old
        XCTAssertTrue(done.toggle(old.steps[0].id,on:"2026-12-26"))
        let a = DevData()
        let b = try DevArchive.commit(at:url,from:a) { $0.info[old.identity,default:[:]][old.steps[0].id] = .init(delegated:true) }
        XCTAssertThrowsError(try DevArchive.commit(at:url,from:a) { _ in })
        XCTAssertThrowsError(try b.validate(old:old,new:done,opened:"2026-12-26",today:"2026-12-26"))
        XCTAssertThrowsError(try a.validate(old:old,new:done,opened:"2026-12-26",today:"2026-12-27"))
        XCTAssertNoThrow(try a.validate(old:old,new:done,opened:"2026-12-26",today:"2026-12-26"))
        XCTAssertNoThrow(try b.validate(old:old,new:old,opened:"2026-12-26",today:"2026-12-26"))
    }
}

extension WorkspaceTests {
    func testLocalRecoveryRestoresOnlyMissingPlansAndNeverOverwritesOtherDefaults() throws {
        let file = try fixture()
        let old = try JSONEncoder().encode(ProjectLibrary(plans:[.init(name:"旧")]))
        let current = try JSONEncoder().encode(ProjectLibrary(plans:[.init(name:"新")]))
        try DevArchive.commit(at:file,from:DevData()) {
            $0.planCheckpoint = old
            $0.toolsCheckpoint = Data("{}".utf8)
        }
        let snapshot = try DevArchive.read(file)
        XCTAssertEqual(try snapshot.recoverPlans(Data()),old)
        XCTAssertEqual(try snapshot.recoverPlans(current),current)
        XCTAssertThrowsError(try snapshot.recoverPlans(Data("bad".utf8)))
        var invalid = snapshot
        invalid.planCheckpoint = Data("invalid".utf8)
        XCTAssertThrowsError(try invalid.recoverPlans(Data()))
        XCTAssertEqual(try invalid.recoverPlans(current),current)
        XCTAssertEqual(try DevData().recoverPlans(Data()),Data())
    }
    func testFutureDevDataRejectsSchemaBeforeAnyWrite() throws {
        let file = try fixture()
        var next = DevData()
        next.version = 9
        let original = try JSONEncoder().encode(next)
        try original.write(to:file)
        XCTAssertThrowsError(try DevArchive.read(file)) { error in
            guard case DevArchive.Issue.unknownVersion = error else { return XCTFail("Expected unsupported schema") }
        }
        XCTAssertEqual(try Data(contentsOf:file),original)
    }
}

extension WorkspaceTests {
    func testLongEmptyAndLargeQueuesKeepOneEntryPerAction() throws {
        let day = "2026-12-26"
        XCTAssertTrue(Today.items(day:day,queue:[],info:[:],activities:[:]).isEmpty)
        let long = String(repeating:"型検査の違いを説明する。",count:60)
        var board = ProjectPlan(name:"負荷確認",steps:(0..<1200).map { .init(title:$0 == 0 ? long : String($0)) })
        let info:[String:DevActivity] = [board.identity:.practice]
        var library = ProjectLibrary(plans:[board])
        for i in 0..<15 { XCTAssertTrue(board.toggle(board.steps[i].id,on:day)) }
        // The editor has no date authority for single tasks. Persist using the same
        // library entry point as ScopeWorkspace, then verify the stored value.
        try library.save(board,replacing:board.id,launch:false,records:[],today:day)
        let saved = try JSONDecoder().decode(ProjectLibrary.self,from:JSONEncoder().encode(library))
        let queue = ProjectOverview.collect(posts:[],days:[:],library:saved)
        let items = Today.items(day:day,queue:queue+queue,info:[:],activities:info)
        XCTAssertEqual(items.count,1200)
        XCTAssertEqual(items.first?.title,long)
        XCTAssertEqual(items.filter(\.done).count,15)
        XCTAssertEqual(items.first { !$0.done }?.title,"15")
    }
}

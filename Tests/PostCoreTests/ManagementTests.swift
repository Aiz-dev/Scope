import Foundation
import XCTest
@testable import PostCore

final class ManagementTests: XCTestCase {
    let day = "2026-12-27"
    let old = ProjectPlan(name:"新名", steps:[.init(title:"終了した作業")], aliases:["旧名"])
    let days = ["2026-12-26":DayLog(tagged:[LogItem(tag:"旧名",text:"本文を保持",next:"古い次の作業"), LogItem(tag:"新名",text:"日報")])]
    func testDeleteKeepsHistoryButHidesFormerNamesFromManagement() throws {
        var lib=ProjectLibrary(plans:[old],launchID:old.id)
        lib.remove(old.id)
        XCTAssertNil(lib.launchID)
        XCTAssertTrue(ProjectOverview.collect(posts:[],days:days,library:lib).isEmpty)
        XCTAssertEqual(ProjectOverview.collect(posts:[],days:days).flatMap(\.entries).count,2)
    }
}

extension ManagementTests {
    func testResetBackupFailureAndRestore() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:root) }
        let domain="local.scope.synthetic."+UUID().uuidString
        let prefs=try XCTUnwrap(UserDefaults(suiteName:domain))
        defer { prefs.removePersistentDomain(forName:domain) }
        let file=root.appendingPathComponent("scope-dev-v1.json")
        let store=ManagementStore(file:file,defaults:prefs)
        let lib=ProjectLibrary(plans:[old],launchID:old.id)
        let original=try JSONEncoder().encode(lib)
        prefs.set(original,forKey:ManagementStore.planKey)
        let history=try JSONEncoder().encode(days)
        let untouched=["scope-days-v1.json":history,"posts.json":Data("[]".utf8),"fixture.bin":Data([1,2,3,4])]
        for (k,v) in untouched { try v.write(to:root.appendingPathComponent(k)) }
        prefs.set("same",forKey:"sync-config")
        let backup=root.appendingPathComponent("scope-management-backups-v1")
        try Data([0]).write(to:backup)
        let previous=try store.snapshot()
        XCTAssertThrowsError(try store.apply(.reset, expected:previous))
        XCTAssertEqual(try store.snapshot(),previous)
        try FileManager.default.removeItem(at:backup)
        let after=try store.apply(.reset,expected:previous)
        let restored = try after.read()
        XCTAssertEqual(restored.library.plans.map(\.name),["TS 体系学習 with Codex","体系開発実践学習01 | ToDo","Agentic Coding"])
        XCTAssertEqual(restored.library.plans.flatMap(\.steps).count,0)
        XCTAssertEqual(restored.dev.personal?.plan.steps.count,3)
        XCTAssertTrue(restored.dev.learning?.isEmpty ?? true)
        XCTAssertFalse(restored.library.allows(old))
        XCTAssertFalse(restored.library.allows(ProjectPlan(name:"旧端末だけの案件")))
        XCTAssertTrue(ProjectOverview.collect(posts:[],days:days,library:restored.library).allSatisfy { $0.plan != nil })
        XCTAssertThrowsError(try store.apply(.reset, expected:previous))
        let first=try XCTUnwrap(store.backups().first)
        let result=try store.apply(.restore(first),expected:after).read()
        XCTAssertEqual(result.library.plans.map(\.name),[old.name])
        XCTAssertEqual(result.library.plans.first?.steps,old.steps)
        XCTAssertEqual(result.library.launchID,old.id)
        XCTAssertEqual(try store.backups().count,2)
        XCTAssertNil(result.dev.personal)
        for (k,v) in untouched { XCTAssertEqual(try Data(contentsOf:root.appendingPathComponent(k)),v) }
        XCTAssertEqual(prefs.string(forKey:"sync-config"),"same")
    }
}

extension ManagementTests {
    func testRenamingOntoDeletedNameDoesNotOfferOldNext() throws {
        var lib = ProjectLibrary(plans:[old,ProjectPlan(name:"C")])
        lib.remove(old.id)
        var other = try XCTUnwrap(lib.plan("c"))
        other.name="旧名"
        try lib.save(other,replacing:"c",launch:false,records:ProjectOverview.collect(posts:[],days:days))
        let shown = try XCTUnwrap(ProjectOverview.collect(posts:[],days:days,library:lib).first)
        XCTAssertEqual(shown.entries.count,1)
        XCTAssertNil(shown.pendingEntry([]))
        XCTAssertNil(shown.nextEntry)
        XCTAssertFalse(lib.allows(old))
    }
    func testFullRestoreCannotJoinIndependentSecondReset() throws {
        var a=ManagedValues(library:ProjectLibrary(plans:[old]),dev:DevData(),tools:LocalTools(),proof:SyncProof())
        let before=a
        try a.reset()
        var b=a
        try a.restore(before,project:nil)
        try b.reset()
        XCTAssertNotEqual(a.library.managementGeneration,b.library.managementGeneration)
        XCTAssertFalse(b.library.allows(try XCTUnwrap(a.library.plans.first)))
        try a.reset()
        XCTAssertEqual(a.library.managementGeneration,b.library.managementGeneration)
    }
}

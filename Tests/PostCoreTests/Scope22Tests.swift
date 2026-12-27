import Foundation
import XCTest
@testable import PostCore

final class Scope22Tests: XCTestCase {
    @MainActor func testStaleDraftAfterRestartAndSecondIncomingUpdate() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let date = "2026-12-12"
        let original = DayLog(text:"base")
        try DayArchive.accept(original, date:date, at:url)
        let local = DayDraft(DayLog(text:"local"), base:try original.digest())
        let data = try JSONEncoder().encode(local)
        let restored = try JSONDecoder().decode(DayDraft.self, from:data)
        XCTAssertEqual(try JSONDecoder().decode(DayLog.self,from:data), local.value)
        XCTAssertFalse(restored.needsReview(original))
        var remote = DayLog(text:"remote")
        remote.ancestors = [try original.digest()]
        try DayArchive.accept(remote,date:date,at:url)
        let untouched = try Data(contentsOf:url)
        guard case .review(let current) = try DayArchive.commit(restored,date:date,at:url) else {return XCTFail("wrote stale draft")}
        XCTAssertEqual(current,remote)
        XCTAssertEqual(try Data(contentsOf:url),untouched)
        let merged = DayDraft(restored.retainingBoth(with:current), base:try current.digest())
        var newer = DayLog(text:"remote 2")
        newer.ancestors = [try current.digest()]
        try DayArchive.accept(newer,date:date,at:url)
        guard case .review(let latest) = try DayArchive.commit(merged,date:date,at:url) else {return XCTFail()}
        let combined = DayDraft(merged.retainingBoth(with:latest),base:try latest.digest())
        guard case .saved(let saved) = try DayArchive.commit(combined,date:date,at:url) else {return XCTFail()}
        XCTAssertEqual(saved[date]?.text,"remote 2\n\nremote\n\nlocal")
        XCTAssertEqual(saved[date]?.ancestors?.last,try latest.digest())
    }

    func testLegacyDraftAndEmptyRows() throws {
        let legacy = DayLog(text:"keep", tagged:[LogItem(tag:"unused",text:" \n "), LogItem(tag:"task",next:"next")])
        let d = try JSONDecoder().decode(DayDraft.self, from:JSONEncoder().encode(legacy))
        XCTAssertEqual(d.value.items.map(\.tag),["task"])
        XCTAssertTrue(d.needsReview(DayLog(text:"other")))
        XCTAssertFalse(d.needsReview(nil))
        XCTAssertEqual(DayLog(tagged:[LogItem(tag:"unused")]).recordable,DayLog())
    }

    func testBothEditsToOneRowPreservedWithoutDuplicatingUntouchedRows() {
        let a = LogItem(tag:"one",text:"same")
        let b = LogItem(tag:"two",text:"stored")
        var c = b; c.text = "mine"
        let stored = DayLog(text:"same",refs:"1",tagged:[a,b])
        let local = DayLog(text:"same",refs:"2",tagged:[a,c])
        let result = DayDraft(local,base:nil).retainingBoth(with:stored)
        XCTAssertEqual(result.items.map(\.text),["same","stored","mine"])
        XCTAssertEqual(Set(result.items.map(\.id)).count,3)
        XCTAssertEqual(result.text,"same")
        XCTAssertEqual(result.refs,"1\n\n2")
    }

    func testResumeAndComposerIdentity() {
        let library = ProjectLibrary(plans:[ProjectPlan(name:"done",pinned:true,status:.complete),
            ProjectPlan(name:"paused", status:.paused),ProjectPlan(name:"new",status:.planned),
            ProjectPlan(name:"renamed",status:.active,aliases:["former"])])
        let list = ProjectOverview.collect(posts:[],days:[:],library:library)
        let active = ProjectOverview.resume(in:list)
        XCTAssertEqual(active?.name,"renamed")
        XCTAssertEqual(ProjectOverview.resume(in:list.filter{$0.name != "renamed"})?.name,"new")
        XCTAssertNil(ProjectOverview.resume(in:list.filter{["paused","done"].contains($0.name)}))
        let old = ProjectOverview.collect(posts:[], days:["2026-12-12":DayLog(tagged:[LogItem(tag:"Former",text:"before")])])
        XCTAssertEqual(MemoDraftScope.prefix(for:active),MemoDraftScope.prefix(for:old.first))
        XCTAssertEqual(Set(list.map{MemoDraftScope.prefix(for:$0)}+[MemoDraftScope.prefix(for:nil)]).count,5)
    }
}

extension Scope22Tests {
    func testDailySummaryAndSelectiveImport() throws {
        let date = "2026-12-12"
        let time = ISO8601DateFormatter().date(from:"2026-12-11T15:00:00Z")!
        let tz = TimeZone(secondsFromGMT: 9*3600)!
        var fields = MemoFields()
        fields.project = "Before"; fields.title = "記録"; fields.code = "not included"; fields.created = time
        let note = Post(id:UUID(), kind:.note,text:"body",memo:fields,sync:.localOnly,answer:.idle)
        fields.created = time.addingTimeInterval(-1)
        let old = Post(id:UUID(),kind:.note,text:"old",memo:fields,sync:.localOnly,answer:.idle)
        fields.created = time; fields.project = nil; fields.title = nil
        let loose = Post(id:UUID(),kind:.note,text:"先頭行\n非表示",memo:fields,sync:.localOnly,answer:.idle)
        let draft = Post(id:UUID(),kind:.draft,text:"draft",memo:fields,sync:.localOnly,answer:.idle)
        var trash = Post(id:UUID(),kind:.note,text:"trash",memo:fields,sync:.localOnly,answer:.idle)
        trash.deletedLocally = true
        let completed = ProjectPlan.Step(title:"done",done:true,completedDay:date)
        let plan = ProjectPlan(name:"After",steps:[completed,.init(title:"open"),.init(title:"yesterday",done:true,completedDay:"2026-12-11")],aliases:["before"])
        let library = ProjectLibrary(plans:[plan])
        var day = DayLog(text:"preserved")
        let posts = [note,old,loose,draft,trash]
        let activity = DayActivity(date:date,library:library,posts:posts,log:day,timeZone:tz)
        XCTAssertEqual(activity.taskCount,1)
        XCTAssertEqual(activity.rows.count,3)
        XCTAssertEqual(activity.projects,["After",nil])
        XCTAssertEqual(activity.append([note.id],to:&day),1)
        XCTAssertEqual(day.items.map(\.tag),["After"])
        XCTAssertEqual(day.items.first?.text,"メモ　記録")
        XCTAssertEqual(activity.append(activity.available,to:&day),2)
        XCTAssertEqual(day.text,"preserved")
        XCTAssertEqual(day.refs,"メモ　先頭行")
        XCTAssertEqual(day.importCompleted([plan],on:date),0)
        XCTAssertEqual(activity.append(activity.available,to:&day),0)
        let stored = try JSONDecoder().decode(DayLog.self, from:JSONEncoder().encode(day))
        XCTAssertTrue(DayActivity(date:date,library:library,posts:posts,log:stored,timeZone:tz).available.isEmpty)
        var previous = DayLog()
        XCTAssertEqual(previous.importCompleted([plan],on:date),1)
        XCTAssertEqual(activity.append(activity.available,to:&previous),2)
    }
}

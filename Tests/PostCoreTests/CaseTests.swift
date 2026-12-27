import XCTest
@testable import PostCore

final class CaseTests:XCTestCase {
    func testRevisionFollowsRenameKeepsPreviousDecisionAndProtectsTaskOwnership() throws {
        let old = ProjectPlan(name:"01-ToDo",steps:[.init(title:"本人が書く"),.init(title:"委任")])
        var archive = DevData()
        archive.info[old.identity] = [old.steps[1].id:.init(delegated:true)]
        let first = CaseDetails(activity:.practice,stage:"設計",acceptance:"自分で動作を説明",decision:"表示項目",observatory:"")
        try archive.updateCase(old.identity,from:nil,to:first)
        var library = ProjectLibrary(plans:[old])
        var proposal = old
        proposal.name = "ToDo 2"
        try library.save(proposal,replacing:old.id,launch:false,records:[])
        let renamed = try XCTUnwrap(library.plan(proposal.id))
        XCTAssertEqual(renamed.identity,old.identity)
        var next = first
        next.decision = "入力を必須にするか"
        next.stage = "実装"
        try archive.updateCase(renamed.identity,from:first,to:next)
        let snapshot = try JSONDecoder().decode(DevData.self,from:JSONEncoder().encode(archive))
        XCTAssertEqual(snapshot.cases[renamed.identity],next)
        XCTAssertEqual(snapshot.caseHistory?[renamed.identity],[first])
        let rows = Today.items(day:"2026-12-26",queue:ProjectOverview.collect(posts:[],days:[:],library:library),info:[:],activities:snapshot.activities,scoped:snapshot.info)
        XCTAssertEqual(rows.map(\.title),["本人が書く"])
        XCTAssertThrowsError(try archive.updateCase(renamed.identity,from:first,to:first))
        XCTAssertEqual(archive,snapshot)
    }
    func testCaseReferenceIsOptionalAndCannotUseLocalOrScriptURL() throws {
        var initial = DevData()
        for link in ["javascript:alert(1)","file:///Users/someone/data","https://", "https://secret@example.com"] {
            XCTAssertThrowsError(try initial.updateCase("x",from:nil,to:.init(activity:.agentic,observatory:link)))
        }
        try initial.updateCase("x",from:nil,to:.init(activity:.agentic,observatory:"https://example.invalid/case/123"))
        XCTAssertNil(initial.caseHistory?["x"])
    }
}

extension CaseTests {
    func testUnclassifiedStepCanBeEditedWithoutJoiningHomeOrDuplicating() throws {
        var project = ProjectPlan(name:"旧案件")
        let day = "2026-12-26"
        var archive = DevData()
        XCTAssertTrue(project.editNext(nil,title:"型定義"))
        let id = try XCTUnwrap(archive.unclassifiedNext(in:project,on:day)?.id)
        XCTAssertTrue(project.editNext(id,title:"構造を定義"))
        XCTAssertEqual(project.steps.count,1)
        XCTAssertTrue(Today.items(day:day,queue:ProjectOverview.collect(posts:[],days:[:],library:.init(plans:[project])),info:[:],activities:archive.activities,scoped:archive.info).isEmpty)
        archive.info[project.identity] = [id:.init(delegated:true)]
        XCTAssertNil(archive.unclassifiedNext(in:project,on:day))
        archive.info[project.identity] = [id:.init(scheduledDay:"2026-12-27")]
        XCTAssertNil(archive.unclassifiedNext(in:project,on:day))
    }
}

extension CaseTests {
    func testListEditsDisplayedLogWhileDetailsKeepTheUnclassifiedStepAndPausedSteps() throws {
        var plan = ProjectPlan(name:"例",steps:[.init(title:"型定義")])
        let day = "2026-12-26"
        let logs = [day:DayLog(tagged:[LogItem(tag:"例",next:"仕様を聞く")])]
        var data = DevData()
        func item() throws -> ProjectOverview {
            try XCTUnwrap(ProjectOverview.collect(posts:[],days:logs,library:.init(plans:[plan])).first)
        }
        let list = data.nextWork(try item(),day:day,done:[],details:false)
        XCTAssertEqual(list.title,"仕様を聞く")
        XCTAssertNil(list.step)
        let details = data.nextWork(try item(),day:day,done:[],details:true)
        XCTAssertEqual(details.step?.title,"型定義")
        plan.status = .paused
        data.cases[plan.identity] = .init(activity:.practice)
        XCTAssertEqual(data.nextWork(try item(),day:day,done:[],details:true).step?.title,"型定義")
        XCTAssertNil(data.nextWork(try item(),day:day,done:[],details:false).step)
    }
}

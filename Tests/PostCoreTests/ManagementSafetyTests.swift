import Foundation
import XCTest
@testable import PostCore

/// Everything is local to a single test. No app preference domain or user files are opened.
final class ManagementSafetyTests: XCTestCase {
    private let domain = UUID().uuidString
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var prefs: UserDefaults!
    private var file: URL { root.appendingPathComponent("scope-dev-v1.json") }
    private var folder: URL { root.appendingPathComponent("scope-management-backups-v1") }
    private var pending: URL { folder.appendingPathComponent("pending") }
    private var store: ManagementStore { ManagementStore(file:file, defaults:prefs) }
    private let prior = ProjectPlan(name:"改名後",steps:[.init(title:"作業")],aliases:["初名","中間名"])
    private let keep = ProjectPlan(name:"残す案件",steps:[.init(title:"他案件のタスク")])
    private let attachment = UUID()
    private let template = LocalTools.Template(name:"定型",body:"本文")
    private let pair = [UUID(),UUID()]
    private let day = "2026-12-26"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var protectedFiles: [String: Data] = [:]
    private func location(_ record: ManagementStore.Record) -> URL {
        folder.appendingPathComponent(record.id.uuidString + ".backup")
    }

    override func setUpWithError() throws {
        prefs = try XCTUnwrap(UserDefaults(suiteName:domain))
        try FileManager.default.createDirectory(at:root.appendingPathComponent("Attachments"),withIntermediateDirectories:true)
        let memos = ["初名","改名後","メモだけの案件","Agentic Coding"].map { name in
            Post(id:UUID(),kind:.note,text:"履歴 " + name,memo:MemoFields(project:name,attachmentName:"旧添付"),
                 attachmentID:attachment,sync:.localOnly,answer:.idle)
        }
        let log = DayLog(text:"前の日報",refs:"過去の参照",tagged:[
            LogItem(tag:"中間名",text:"開発ログ",next:"旧作業"),
            LogItem(tag:"Agentic Coding",text:"旧ログ",next:"次の作業として戻さない")])
        protectedFiles = [
            "posts.json":try encoder.encode(memos),
            "scope-days-v1.json":try encoder.encode([day:log]),
            "Attachments/" + attachment.uuidString:Data([11,12,13,14]),
            "scope-drafts-v1/fixture":Data([9,8,7])
        ]
        try FileManager.default.createDirectory(at:root.appendingPathComponent("scope-drafts-v1"),withIntermediateDirectories:false)
        for (name, bytes) in protectedFiles { try bytes.write(to:root.appendingPathComponent(name)) }
        prefs.set("fixture",forKey:"pairing-setting")
        prefs.set(17,forKey:"editor-setting")
        let plans = ProjectLibrary(plans:[prior,keep],launchID:prior.id)
        let fields = TaskInfo(activity:.theory,deadline:day,minutes:30)
        let report = ConfirmedReport(original:"古い報告原文",selected:[],project:prior.identity,learningID:nil)
        let dev = DevData(info:[prior.identity:[prior.steps[0].id:fields]],cases:[
            prior.identity:CaseDetails(activity:.theory,stage:"旧段階"),
            keep.identity:CaseDetails(activity:.practice,stage:"変更前")
        ],caseHistory:[prior.identity:[CaseDetails(stage:"準備")]],learning:[LearningEntry(theme:"過去の授業")],reports:[report])
        let tools = LocalTools(templates:[template],order:[prior.identity,keep.id],taskOrder:[keep.id,prior.id],
                               pairs:[pair],recentProject:prior.id,recentDay:day,completedActions:["完了済み"])
        let proof = SyncProof(versions:["m.history":"m","d.history":"d",SyncProof.plan(prior.identity):"p"],
                              conflicts:["m.conflict",SyncProof.plan(prior.id)])
        prefs.set(try encoder.encode(plans),forKey:ManagementStore.planKey)
        prefs.set(try encoder.encode(tools),forKey:ManagementStore.toolsKey)
        prefs.set(try encoder.encode(proof),forKey:ManagementStore.proofKey)
        try encoder.encode(dev).write(to:file)
    }

    override func tearDownWithError() throws {
        defer {
            prefs?.removePersistentDomain(forName:domain)
            try? FileManager.default.removeItem(at:root)
        }
        XCTAssertEqual(prefs.string(forKey:"pairing-setting"),"fixture")
        XCTAssertEqual(prefs.integer(forKey:"editor-setting"),17)
        for (name,bytes) in protectedFiles {
            XCTAssertEqual(try Data(contentsOf:root.appendingPathComponent(name)),bytes,name)
        }
    }

    private func managed(_ library: ProjectLibrary) throws -> [ProjectOverview] {
        let posts = try decoder.decode([Post].self,from:Data(contentsOf:root.appendingPathComponent("posts.json")))
        let days = try decoder.decode([String:DayLog].self,from:Data(contentsOf:root.appendingPathComponent("scope-days-v1.json")))
        return ProjectOverview.collect(posts:posts,days:days,library:library)
    }

    private func unchangedHistory(_ result: ManagedValues) {
        XCTAssertEqual(result.tools.templates.first?.id,template.id)
        XCTAssertEqual(result.tools.templates.first?.body,template.body)
        XCTAssertEqual(result.tools.pairs,[pair])
        XCTAssertEqual(result.tools.completedActions,["完了済み"])
        XCTAssertEqual(result.proof.versions["m.history"],"m")
        XCTAssertEqual(result.proof.versions["d.history"],"d")
        XCTAssertTrue(result.proof.conflicts.contains("m.conflict"))
        XCTAssertEqual(result.dev.reports?.first?.original,"古い報告原文")
    }

    func testDeleteAllAliasesAndRestoreOnlyTargetPreservingConcurrentEdits() throws {
        let original = try store.snapshot()
        let deleted = try store.apply(.delete(prior.id),expected:original)
        let record = try XCTUnwrap(store.backups().first)
        let state = try deleted.read()
        unchangedHistory(state)
        XCTAssertEqual(Set(state.library.removed ?? []),prior.keys)
        XCTAssertTrue(try managed(state.library).allSatisfy { !prior.keys.contains($0.id) })
        XCTAssertNil(state.dev.info[prior.identity])
        XCTAssertNil(state.dev.cases[prior.identity])
        XCTAssertNil(state.dev.caseHistory?[prior.identity])
        XCTAssertNil(state.dev.reports?.first?.project)
        XCTAssertEqual(state.dev.reports?.first?.previousProject,prior.name)
        XCTAssertNil(state.library.launchID)
        XCTAssertNil(state.tools.recentProject)
        XCTAssertEqual(state.tools.order,[keep.id])
        XCTAssertEqual(state.tools.taskOrder,[keep.id])
        XCTAssertNil(state.proof.versions[SyncProof.plan(prior.identity)])
        XCTAssertFalse(state.proof.conflicts.contains(SyncProof.plan(prior.id)))
        XCTAssertThrowsError(try store.apply(.delete(prior.id),expected:deleted))
        XCTAssertThrowsError(try store.apply(.delete(keep.id),expected:original))
        XCTAssertEqual(try store.snapshot(),deleted)

        var library = state.library
        library.plans[0].steps.append(.init(title:"削除後の追記"))
        library.launchID = keep.id
        prefs.set(try encoder.encode(library),forKey:ManagementStore.planKey)
        try DevArchive.commit(at:file,from:state.dev) { dev in
            dev.cases[keep.identity]?.stage = "変更後"
            dev.reports?.append(.init(original:"新規の報告",selected:[],project:keep.identity,learningID:nil))
        }
        let changed = try store.snapshot()
        XCTAssertThrowsError(try store.apply(.restore(record),expected:deleted))
        XCTAssertEqual(try store.snapshot(),changed)
        let restored = try store.apply(.restore(record),expected:changed).read()
        unchangedHistory(restored)
        XCTAssertEqual(restored.library.plan(keep.id),library.plan(keep.id))
        XCTAssertEqual(restored.library.launchID,keep.id)
        XCTAssertEqual(restored.dev.cases[keep.identity]?.stage,"変更後")
        XCTAssertEqual(restored.dev.reports?.last?.original,"新規の報告")
        XCTAssertEqual(restored.dev.reports?.first?.project,prior.identity)
        XCTAssertEqual(restored.dev.caseHistory?[prior.identity]?.first?.stage,"準備")
        XCTAssertEqual(restored.dev.info[prior.identity]?[prior.steps[0].id]?.minutes,30)
        XCTAssertEqual(restored.library.plan(prior.id)?.steps,prior.steps)
        XCTAssertFalse(restored.library.allows(prior))
        XCTAssertEqual(try store.backups().count,2)
    }

    func testLegacyMemoOnlyProjectDeletionAndReversal() throws {
        let id = "メモだけの案件"
        let before = try store.snapshot()
        XCTAssertNotNil(try managed(before.read().library).first { $0.id == id })
        let deleted = try store.apply(.delete(id),expected:before)
        XCTAssertNil(try managed(deleted.read().library).first { $0.id == id })
        let record = try XCTUnwrap(store.backups().first)
        let restored = try store.apply(.restore(record),expected:deleted).read()
        XCTAssertNotNil(try managed(restored.library).first { $0.id == id })
        XCTAssertEqual(restored.library.plans,beforePlans)
    }
    private var beforePlans: [ProjectPlan] { [prior,keep] }

    func testRecreatedNameCannotBeOverwrittenByPriorRestore() throws {
        let deleted = try store.apply(.delete(prior.id),expected:store.snapshot())
        let record = try XCTUnwrap(store.backups().first)
        var library = try deleted.read().library
        try library.save(.init(name:prior.name),replacing:nil,launch:false,records:managed(ProjectLibrary()))
        prefs.set(try encoder.encode(library),forKey:ManagementStore.planKey)
        let recreated = try store.snapshot()
        XCTAssertThrowsError(try store.apply(.restore(record),expected:recreated))
        XCTAssertEqual(try store.snapshot(),recreated)
        XCTAssertFalse(library.allows(prior))
        XCTAssertTrue(try XCTUnwrap(library.plan(prior.id)).steps.isEmpty)
        XCTAssertEqual(try store.backups().count,1)
    }

    func testRepeatedResetAndRestoreDoNotResurrectLogActionsOrOldCheckpoints() throws {
        let original = try store.snapshot()
        let reset1 = try store.apply(.reset,expected:original)
        let one = try reset1.read()
        let initialBackup = try XCTUnwrap(store.backups().first)
        let reset2 = try store.apply(.reset,expected:reset1)
        let two = try reset2.read()
        for (generation,values) in [(1,one),(2,two)] {
            XCTAssertEqual(values.library.managementGeneration,generation)
            XCTAssertEqual(values.library.plans.count,3)
            XCTAssertEqual(values.dev.cases.count,3)
            XCTAssertTrue(values.dev.info.isEmpty)
            XCTAssertTrue(values.dev.learning?.isEmpty ?? true)
            XCTAssertEqual(values.dev.personal?.plan.steps.count,3)
            XCTAssertNil(values.dev.reports?.first?.project)
            XCTAssertEqual(values.dev.reports?.first?.previousProject,prior.name)
            XCTAssertNil(values.library.launchID)
            XCTAssertFalse(values.library.allows(prior))
            XCTAssertTrue(values.tools.order.isEmpty)
            XCTAssertTrue(values.proof.versions.keys.allSatisfy { !$0.hasPrefix("p.") })
            unchangedHistory(values)
            let active = try managed(values.library)
            XCTAssertEqual(active.count,3)
            let oldName = try XCTUnwrap(active.first { $0.name == "Agentic Coding" })
            XCTAssertFalse(oldName.entries.isEmpty)
            XCTAssertNil(values.dev.nextWork(oldName,day:day,done:[],details:true).title)
            let recovered = try values.dev.recoverPlans(Data())
            XCTAssertEqual(try decoder.decode(ProjectLibrary.self,from:recovered),values.library)
        }
        XCTAssertFalse(two.library.allows(one.library.plans[0]))
        XCTAssertThrowsError(try two.dev.recoverPlans(XCTUnwrap(reset1.plans)))
        var stale = two.dev
        stale.planCheckpoint = reset1.plans
        XCTAssertThrowsError(try stale.recoverPlans(Data()))
        XCTAssertEqual(try stale.recoverPlans(XCTUnwrap(reset2.plans)),reset2.plans)
        stale.planCheckpoint = nil
        XCTAssertThrowsError(try stale.recoverPlans(Data()))
        let reverted = try store.apply(.restore(initialBackup),expected:reset2).read()
        unchangedHistory(reverted)
        XCTAssertLessThan(try XCTUnwrap(reverted.library.managementGeneration),0)
        XCTAssertEqual(reverted.library.lastResetGeneration,2)
        XCTAssertEqual(reverted.library.plans.map(\.name),beforePlans.map(\.name))
        XCTAssertEqual(reverted.dev.learning?.first?.theme,"過去の授業")
        XCTAssertEqual(reverted.dev.reports?.first?.project,prior.identity)
        XCTAssertFalse(reverted.library.allows(two.library.plans[0]))
        XCTAssertEqual(try store.backups().count,3)
    }
}

extension ManagementSafetyTests {
    func testInterruptedResetRestoresExactOriginalBytesBeforeAcceptingAnotherAction() throws {
        let before = try store.snapshot()
        let after = try store.apply(.reset,expected:before)
        let record = try XCTUnwrap(store.backups().first)
        try encoder.encode(record.id).write(to:pending)
        XCTAssertThrowsError(try store.apply(.reset,expected:after))
        // Simulate an interruption between the archive and preferences writes.
        prefs.set(before.plans,forKey:ManagementStore.planKey)
        let reopened = ManagementStore(file:file,defaults:prefs)
        try reopened.recoverIfInterrupted()
        XCTAssertEqual(try reopened.snapshot(),before)
        XCTAssertFalse(FileManager.default.fileExists(atPath:pending.path))
        try reopened.recoverIfInterrupted()
        XCTAssertEqual(try reopened.snapshot(),before)
        XCTAssertEqual(try reopened.backups().count,1)
    }

    func testCorruptBackupOrMissingPendingRecordCannotOverwriteLiveImage() throws {
        let after = try store.apply(.reset,expected:store.snapshot())
        let record = try XCTUnwrap(store.backups().first)
        let url = location(record)
        let original = try Data(contentsOf:url)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with:original) as? [String:Any])
        json["digest"] = Data(repeating:0,count:32).base64EncodedString()
        try JSONSerialization.data(withJSONObject:json).write(to:url)
        XCTAssertThrowsError(try store.apply(.restore(record),expected:after))
        XCTAssertEqual(try store.snapshot(),after)
        try encoder.encode(record.id).write(to:pending)
        XCTAssertThrowsError(try store.recoverIfInterrupted())
        XCTAssertEqual(try store.snapshot(),after)
        try original.write(to:url)
        try encoder.encode(UUID()).write(to:pending)
        XCTAssertThrowsError(try store.recoverIfInterrupted())
        XCTAssertEqual(try store.snapshot(),after)
        XCTAssertTrue(FileManager.default.fileExists(atPath:pending.path))
    }

    func testRejectsEmptyIDWrongRecordAndRestoringDeletedItemAfterReset() throws {
        let before = try store.snapshot()
        XCTAssertThrowsError(try store.apply(.delete(""),expected:before))
        XCTAssertEqual(try store.snapshot(),before)
        let deleted = try store.apply(.delete(prior.id),expected:before)
        let real = try XCTUnwrap(store.backups().first)
        let fake = ManagementStore.Record(id:real.id,date:real.date,operation:real.operation,project:nil,
                                          title:real.title,planCount:real.planCount,taskCount:real.taskCount)
        XCTAssertThrowsError(try store.apply(.restore(fake),expected:deleted))
        XCTAssertEqual(try store.snapshot(),deleted)
        let fresh = try store.apply(.reset,expected:deleted)
        XCTAssertThrowsError(try store.apply(.restore(real),expected:fresh))
        XCTAssertEqual(try store.snapshot(),fresh)
    }

    func testDeleteCannotTargetAliasAndStripLivePlanMetadata() throws {
        let before = try store.snapshot()
        XCTAssertThrowsError(try store.apply(.delete(prior.identity),expected:before))
        let current = try store.snapshot()
        XCTAssertEqual(try current.read().dev.cases[prior.identity]?.stage,"旧段階")
        XCTAssertEqual(try current.read().library.plan(prior.id),prior)
        XCTAssertTrue(try store.backups().isEmpty)
    }

    func testDeletingActiveTodoClearsOnlyMatchingStart() throws {
        let stepID = try XCTUnwrap(prior.steps.first?.id)
        let otherID = try XCTUnwrap(keep.steps.first?.id)
        let before = try store.snapshot()
        var current = try before.read()
        current.dev.activeTodo = prior.identity + "/" + stepID.uuidString
        var other = current
        other.dev.activeTodo = keep.identity + "/" + otherID.uuidString
        try current.remove(prior.id)
        try other.remove(prior.id)
        XCTAssertNil(current.dev.activeTodo)
        XCTAssertEqual(other.dev.activeTodo,keep.identity + "/" + otherID.uuidString)
    }

    func testRestoredWorkspaceCannotJoinSimultaneouslyResetPeer() throws {
        let before = try store.snapshot()
        let first = try store.apply(.reset,expected:before)
        let record = try XCTUnwrap(store.backups().first)
        var peer = try first.read()
        try peer.reset()
        let restored = try store.apply(.restore(record),expected:first).read()
        XCTAssertNotEqual(peer.library.managementGeneration,restored.library.managementGeneration)
        XCTAssertTrue(restored.library.plans.allSatisfy { !peer.library.allows($0) })
        XCTAssertTrue(peer.library.plans.allSatisfy { !restored.library.allows($0) })
        var later = restored
        try later.reset()
        XCTAssertNotEqual(later.library.managementGeneration,try first.read().library.managementGeneration)
    }
}

extension ManagementSafetyTests {
    func testRenamingToDeletedAliasKeepsLogButDoesNotReviveItsAction() throws {
        let deleted = try store.apply(.delete(prior.id),expected:store.snapshot())
        var library = try deleted.read().library
        var renamed = keep
        renamed.name = "中間名"
        renamed.steps = []
        try library.save(renamed,replacing:keep.id,launch:false,records:managed(.init()))
        let projected = try XCTUnwrap(managed(library).first { $0.id == renamed.id })
        XCTAssertEqual(projected.entries.first?.item.next,"旧作業")
        XCTAssertNil(projected.pendingEntry([]))
        XCTAssertFalse(library.allows(prior))
    }
}

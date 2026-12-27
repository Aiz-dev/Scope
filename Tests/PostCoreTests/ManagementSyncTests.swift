import Foundation
import XCTest
@testable import PostCore

// Only the socket is replaced. Both the production request and response paths run unchanged.
private final class ManagementWire: SyncChannel {
    let input: AsyncStream<Data>
    let output: AsyncStream<Data>.Continuation
    init(_ input: AsyncStream<Data>, _ output: AsyncStream<Data>.Continuation) {
        self.input = input
        self.output = output
    }
    func read() async throws -> Data {
        var reader = input.makeAsyncIterator()
        guard let bytes = await reader.next() else { throw LANError.disconnected }
        return bytes
    }
    func write(_ bytes: Data) async throws { output.yield(bytes) }
}

final class ManagementSyncTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let left = "ManagementSyncTests." + UUID().uuidString
    private var right: String { left + ".peer" }

    override func tearDownWithError() throws {
        for key in [left, right] {
            UserDefaults.standard.removeObject(forKey: key)
            UserDefaults.standard.removeObject(forKey: key + ".proof")
        }
        if FileManager.default.fileExists(atPath:root.path) { try FileManager.default.removeItem(at:root) }
    }

    private func seed(_ key: String, _ library: ProjectLibrary) throws -> PostStore {
        let dir = root.appendingPathComponent(key)
        try FileManager.default.createDirectory(at:dir, withIntermediateDirectories:true)
        UserDefaults.standard.set(try JSONEncoder().encode(library),forKey:key)
        return try PostStore(file:dir.appendingPathComponent("test.json"),projectKey:key)
    }

    private func exchange(_ request: RequestExchange.MemoCommand, _ store: PostStore) async throws -> RequestExchange.MemoReply {
        let a = AsyncStream<Data>.makeStream()
        let b = AsyncStream<Data>.makeStream()
        let client = ManagementWire(a.stream,b.continuation)
        let server = ManagementWire(b.stream,a.continuation)
        let messages = RequestExchange(key:PairingKey())
        async let received: Void = {
            defer { server.output.finish() }
            try await messages.receive(into:store, over:server)
        }()
        defer { client.output.finish() }
        let answer = try await messages.memo(request,over:client)
        try await received
        return answer
    }

    @MainActor
    func testOldClientCannotFetchOrPushPlansAfterReset() async throws {
        let current = ProjectPlan(name:"Current",managementGeneration:1)
        let lib = ProjectLibrary(plans:[current],managementGeneration:1)
        let store = try seed(left,lib)
        if case .conflict = try await exchange(.plans,store) {} else { XCTFail("legacy inventory exposed") }
        if case .conflict = try await exchange(.getPlan(current.id),store) {} else { XCTFail("legacy read exposed") }
        if case .conflict = try await exchange(.putPlan(.init(name:"legacy")),store) {} else { XCTFail("legacy write not flagged") }
        XCTAssertEqual(try PlanArchive.read(left),lib)
    }
}

extension ManagementSyncTests {
    private func sync(_ a: PostStore, _ b: PostStore) async throws -> LANSync.MemoSyncResult {
        try await LANSync.syncMemos(a) { try await self.exchange($0,b) }
    }

    @MainActor
    func testMismatchedGenerationsBlockOnlyPlansInBothDirections() async throws {
        let pairs: [(Int?, Int?)] = [(nil,1),(1,nil),(1,2),(2,1)]
        for (index,(a,b)) in pairs.enumerated() {
            let local = ProjectLibrary(plans:[.init(name:"left",managementGeneration:a)],managementGeneration:a)
            let peer = ProjectLibrary(plans:[.init(name:"right",managementGeneration:b)],managementGeneration:b)
            let localStore = try seed(left,local)
            let peerStore = try seed(right,peer)
            let memo = SharedMemo(id:UUID(),text:"既存記録",fields:nil)
            try await localStore.receiveSharedMemo(memo)
            let peerURL = await peerStore.dayURL
            let date = "2026-12-2\(index)"
            let log = DayLog(text:"日報")
            XCTAssertTrue(try DayArchive.accept(log,date:date,at:peerURL))
            let result = try await sync(localStore,peerStore)
            XCTAssertEqual(result.plansReceived + result.plansSent,0)
            XCTAssertEqual(result.planConflicts.count,1)
            XCTAssertEqual(result.sent,1)
            XCTAssertEqual(result.daysReceived,1)
            let sent = await peerStore.sharedMemos()
            XCTAssertTrue(sent.contains { $0.id == memo.id })
            let url = await localStore.dayURL
            XCTAssertEqual(try DayArchive.read(url)[date],log)
            XCTAssertEqual(try PlanArchive.read(left),local)
            XCTAssertEqual(try PlanArchive.read(right),peer)
        }
    }

    @MainActor
    func testSameGenerationAndLegacyBidirectionalThenNoChanges() async throws {
        for gen in [nil,1,2] as [Int?] {
            let item = ProjectPlan(name:"左",steps:[.init(title:"自分の予定")],managementGeneration:gen)
            let other = ProjectPlan(name:"右",managementGeneration:gen)
            let a = try seed(left,.init(plans:[item],launchID:item.id,managementGeneration:gen))
            let b = try seed(right,.init(plans:[other],managementGeneration:gen))
            let result = try await sync(a,b)
            XCTAssertEqual(result.plansSent,1)
            XCTAssertEqual(result.plansReceived,1)
            XCTAssertTrue(result.planConflicts.isEmpty)
            XCTAssertEqual(try PlanArchive.read(left).plan(other.id),other)
            XCTAssertEqual(try PlanArchive.read(right).plan(item.id),item)
            XCTAssertNil(try PlanArchive.read(right).launchID)
            let second = try await sync(b,a)
            XCTAssertEqual(second,LANSync.MemoSyncResult())
        }
    }

    @MainActor
    func testRemovedNamesAliasesAndRecreatedPlanCannotRecoverPeerTasks() async throws {
        let old = ProjectPlan(name:"新名",steps:[.init(title:"古いタスク")],aliases:["旧名"],managementGeneration:1)
        let peer = try seed(right,.init(plans:[old],managementGeneration:1))
        var lib = ProjectLibrary(plans:[old],managementGeneration:1)
        lib.remove(old.id)
        let local = try seed(left,lib)
        _ = try await sync(local,peer)
        _ = try await sync(peer,local)
        XCTAssertEqual(try PlanArchive.read(left),lib)
        let differentIdentity = ProjectPlan(name:"旧名",managementGeneration:1)
        guard case .conflict = try await exchange(.putPlan(differentIdentity),local) else { return XCTFail() }
        try lib.save(.init(name:"旧名"),replacing:nil,launch:false,records:[])
        XCTAssertNotNil(lib.plans.first?.incarnation)
        let recreated = try seed(left,lib)
        let oldPeer = try await sync(peer,recreated)
        XCTAssertFalse(oldPeer.planConflicts.isEmpty)
        guard case .conflict = try await exchange(.putPlan(old),recreated) else { return XCTFail() }
        XCTAssertEqual(try PlanArchive.read(left),lib)
    }

    @MainActor
    func testResetBetweenInventoryAndReadRejectsOldRequest() async throws {
        let old = ProjectPlan(name:"A",managementGeneration:1)
        let peer = try seed(right,.init(plans:[old],managementGeneration:1))
        guard case .plans = try await exchange(.managedPlans(1),peer) else { return XCTFail() }
        let newLib = ProjectLibrary(plans:[.init(name:"A",managementGeneration:2)],managementGeneration:2)
        _ = try seed(right,newLib)
        guard case .conflict = try await exchange(.managedPlan(old.id,1),peer) else { return XCTFail() }
        guard case .conflict = try await exchange(.putPlan(old),peer) else { return XCTFail() }
        XCTAssertEqual(try PlanArchive.read(right),newLib)
    }
}

extension ManagementSyncTests {
    @MainActor
    func testFullRestoreDoesNotJoinPeerThatResetAgain() async throws {
        let original = ManagedValues(library:.init(plans:[.init(name:"旧端末",steps:[.init(title:"旧ToDo")])]),
                                     dev:.init(),tools:.init(),proof:.init())
        var restored = original
        try restored.reset()
        var peer = restored
        try peer.reset()
        try restored.restore(original,project:nil)
        let a = try seed(left,restored.library)
        let b = try seed(right,peer.library)
        for (source,destination) in [(a,b),(b,a)] {
            let result = try await sync(source,destination)
            XCTAssertEqual(result.plansReceived + result.plansSent,0)
            XCTAssertEqual(result.planConflicts.count,1)
        }
        XCTAssertEqual(try PlanArchive.read(left),restored.library)
        XCTAssertEqual(try PlanArchive.read(right),peer.library)
    }
}

extension ManagementSyncTests {
    // The listener is already open when a different window tries to reset.
    // Every individual request must use the current on-disk state.
    @MainActor
    private func verifyInterruptedSync(pending: Bool) async throws {
        let plan = ProjectPlan(name:"旧プロジェクト",steps:[.init(title:"旧タスク")])
        let library = ProjectLibrary(plans:[plan])
        let listener = try seed(left, library)
        let peer = try seed(right,.init(plans:[.init(name:"相手")]))
        let folder = root.appendingPathComponent(left)
        let file = folder.appendingPathComponent("scope-dev-v1.json")
        let backups = folder.appendingPathComponent("scope-management-backups-v1")
        let marker = backups.appendingPathComponent("pending")
        let original = try XCTUnwrap(UserDefaults.standard.data(forKey:left))
        let remote = try XCTUnwrap(UserDefaults.standard.data(forKey:right))
        guard case .plans = try await exchange(.plans,listener) else { return XCTFail("開始できない") }
        if pending {
            try FileManager.default.createDirectory(at:backups,withIntermediateDirectories:true)
            try Data("incomplete".utf8).write(to:marker)
            XCTAssertThrowsError(try ManagementStore(file:file).recoverIfInterrupted())
        } else {
            var values = ManagedValues(library:library,dev:.init(),tools:.init(),proof:.init())
            try values.reset()
            try XCTUnwrap(values.encoded().archive).write(to:file)
            XCTAssertThrowsError(try DevArchive.read(file).recoverPlans(original))
        }
        let commands:[RequestExchange.MemoCommand] = [.plans,.getPlan(plan.id),.putPlan(.init(name:"不正な復活"))]
        for command in commands {
            do {
                guard case .conflict = try await exchange(command,listener) else {
                    XCTFail("復旧待ちの計画を送受信できた")
                    continue
                }
            } catch LANError.disconnected { /* fail closed */ }
        }
        do {
            let result = try await sync(listener,peer)
            XCTAssertEqual(result.plansSent + result.plansReceived,0)
            XCTAssertFalse(result.planConflicts.isEmpty)
        } catch ManagementStore.Issue.pending { /* blocked before inventory */ }
        XCTAssertEqual(UserDefaults.standard.data(forKey:left),original)
        XCTAssertEqual(UserDefaults.standard.data(forKey:right),remote)
        if pending { try FileManager.default.removeItem(at:marker) }
        else { try FileManager.default.removeItem(at:file) }
        guard case .plan(let valid) = try await exchange(.getPlan(plan.id),listener) else { return XCTFail("復旧後の読出し") }
        XCTAssertEqual(valid,plan)
        guard case .stored(true) = try await exchange(.putPlan(.init(name:"復旧後")),listener) else { return XCTFail("復旧後の書込み") }
    }

    @MainActor func testInterruptedSyncWithDamagedMarker() async throws {
        try await verifyInterruptedSync(pending:true)
    }
    @MainActor func testInterruptedSyncWithNewArchiveAndOldPreferences() async throws {
        try await verifyInterruptedSync(pending:false)
    }
}

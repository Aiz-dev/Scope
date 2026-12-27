import Foundation
import XCTest
@testable import PostCore

// Only the transport is simulated. The second server packet is the receipt,
// after RequestExchange has already attempted to persist the client's change.
private final class ReceiptChannel: SyncChannel {
    let input: AsyncStream<Data>
    let output: AsyncStream<Data>.Continuation
    private var writes = 0
    private let loseReceipt: Bool

    init(_ input: AsyncStream<Data>, _ output: AsyncStream<Data>.Continuation, loseReceipt: Bool = false) {
        self.input = input
        self.output = output
        self.loseReceipt = loseReceipt
    }

    func read() async throws -> Data {
        var reader = input.makeAsyncIterator()
        guard let bytes = await reader.next() else { throw LANError.disconnected }
        return bytes
    }

    func write(_ bytes: Data) async throws {
        writes += 1
        if loseReceipt && writes == 2 { output.finish() }
        else { output.yield(bytes) }
    }
}

final class CompatibilityTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let projectKey = "CompatibilityTests." + UUID().uuidString
    private let pairing = PairingKey()
    private let day = "2026-12-26"
    private var file: URL { directory.appendingPathComponent("legacy.json") }
    private var peerFile: URL { directory.appendingPathComponent("peer/legacy.json") }
    private var peerKey: String { projectKey + ".peer" }
    private var proof: SyncProof {
        SyncProof.read(UserDefaults.standard.data(forKey: projectKey + ".proof") ?? Data())
    }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: peerFile.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        for key in [projectKey, peerKey] {
            UserDefaults.standard.removeObject(forKey: key)
            UserDefaults.standard.removeObject(forKey: key + ".proof")
        }
        try FileManager.default.removeItem(at: directory)
    }

    private func openStore() throws -> PostStore { try PostStore(file: file, projectKey: projectKey) }
    private func openPeer() throws -> PostStore { try PostStore(file: peerFile, projectKey: peerKey) }

    func testLegacyMemoDraftAndSchoolRecordSurviveSaveTrashRestore() async throws {
        let memo = UUID(), draft = UUID(), school = UUID()
        let original = #"""
        [
          {"id":"\#(memo)","kind":"note","text":"旧メモ","sync":"localOnly","answer":{"idle":{}}},
          {"id":"\#(draft)","kind":"draft","text":"下書き","sync":"localOnly","answer":{"idle":{}}},
          {"id":"\#(school)","kind":"note","text":"授業記録","memo":{"project":"学校","created":12345},"sync":"localOnly","answer":{"idle":{}}}
        ]
        """#
        try Data(original.utf8).write(to: file)
        let store = try openStore()
        let before = await store.posts
        XCTAssertEqual(before.map(\.id), [memo, draft, school])
        XCTAssertNil(before.first?.memo)
        XCTAssertEqual(before.last?.memo?.project, "学校")
        XCTAssertEqual(before.last?.memo?.created, Date(timeIntervalSinceReferenceDate: 12345))
        try await store.deleteMemo(id: memo, expected: nil)
        let reopened = try openStore()
        let trash = await reopened.trash
        XCTAssertEqual(trash, Array(before.prefix(1)))
        let replay = try await reopened.receiveSharedMemo(.init(id: memo, text: "旧メモ", fields: nil))
        XCTAssertFalse(replay)
        let sent = await reopened.sharedMemos()
        XCTAssertFalse(sent.contains { $0.id == draft || $0.id == memo })
        try await reopened.restore(memo)
        let restored = try openStore()
        let after = await restored.posts
        let emptyTrash = await restored.trash
        XCTAssertEqual(after, Array(before.dropFirst()) + trash)
        XCTAssertTrue(emptyTrash.isEmpty)
    }

    @MainActor
    func testLegacyPlanUndatedCompletionDoesNotBecomeTodaysActivity() throws {
        let step = UUID()
        let original = #"{"plans":[{"name":"学校","goal":"記録を保存","steps":[{"id":"\#(step)","title":"履修済み","done":true}],"pinned":false}],"launchID":"学校"}"#
        UserDefaults.standard.set(Data(original.utf8), forKey: projectKey)
        var library = try PlanArchive.read(projectKey)
        var plan = try XCTUnwrap(library.plans.first)
        plan.steps.append(.init(title: "本日完了", done: true))
        try library.save(plan, replacing: plan.id, launch: true, records: [], today: day)
        UserDefaults.standard.set(try JSONEncoder().encode(library), forKey: projectKey)
        let loaded = try PlanArchive.read(projectKey)
        XCTAssertEqual(loaded.launchID, "学校")
        let saved = try XCTUnwrap(loaded.plans.first)
        XCTAssertEqual(saved.steps.first, ProjectPlan.Step(id: step, title: "履修済み", done: true))
        XCTAssertEqual(saved.steps.last?.completedDay, day)
        var log = DayLog()
        XCTAssertEqual(log.importCompleted(loaded.plans, on: day), 1)
        XCTAssertEqual(log.items.map(\.text), ["本日完了"])
        XCTAssertEqual(log.importCompleted(loaded.plans, on: day), 0)
    }

    @MainActor
    func testLegacyDayAndBaselessDraftRequireReviewBeforeSavingBoth() async throws {
        let url = await (try openStore()).dayURL
        let raw = #"{"2026-12-26":{"text":"学校の記録","refs":"参考資料"}}"#
        try Data(raw.utf8).write(to: url)
        let draft = try JSONDecoder().decode(DayDraft.self, from: Data(#"{"text":"下書き","refs":""}"#.utf8))
        XCTAssertNil(draft.base)
        guard case .review(let previous) = try DayArchive.commit(draft, date: day, at: url) else {
            return XCTFail("旧下書きが既存日報を上書き")
        }
        XCTAssertEqual(try Data(contentsOf: url), Data(raw.utf8))
        let both = DayDraft(draft.retainingBoth(with: previous), base: try previous.digest())
        guard case .saved = try DayArchive.commit(both, date: day, at: url) else { return XCTFail() }
        let saved = try XCTUnwrap(DayArchive.read(url)[day])
        XCTAssertEqual(saved.text, "学校の記録\n\n下書き")
        XCTAssertEqual(saved.refs, "参考資料")
        XCTAssertNil(saved.tagged)
        XCTAssertEqual(saved.ancestors, [try previous.digest()])
    }

    @MainActor
    func testMissingArchivesStartEmptyButCorruptionIsNotReplaced() async throws {
        let store = try openStore()
        let posts = await store.posts
        let url = await store.dayURL
        XCTAssertTrue(posts.isEmpty)
        XCTAssertTrue(try DayArchive.read(url).isEmpty)
        XCTAssertTrue(try PlanArchive.read(projectKey).plans.isEmpty)
        let invalid = Data("{".utf8)
        try invalid.write(to: file)
        try invalid.write(to: url)
        UserDefaults.standard.set(invalid, forKey: projectKey)
        XCTAssertThrowsError(try openStore())
        XCTAssertThrowsError(try DayArchive.accept(DayLog(text: "受信"), date: day, at: url))
        XCTAssertThrowsError(try PlanArchive.accept(ProjectPlan(name: "受信"), key: projectKey))
        XCTAssertEqual(try Data(contentsOf: file), invalid)
        XCTAssertEqual(try Data(contentsOf: url), invalid)
        XCTAssertEqual(UserDefaults.standard.data(forKey: projectKey), invalid)
    }

    private func exchange(_ command: RequestExchange.MemoCommand, _ store: PostStore,
                          loseReceipt: Bool = false) async throws -> RequestExchange.MemoReply {
        let inbound = AsyncStream<Data>.makeStream()
        let outbound = AsyncStream<Data>.makeStream()
        let client = ReceiptChannel(outbound.stream, inbound.continuation)
        let server = ReceiptChannel(inbound.stream, outbound.continuation, loseReceipt: loseReceipt)
        let exchange = RequestExchange(key: pairing)
        let receiving = Task {
            defer { server.output.finish() }
            try await exchange.receive(into: store, over: server)
        }
        do {
            let reply = try await exchange.memo(command, over: client)
            client.output.finish()
            try await receiving.value
            return reply
        } catch {
            client.output.finish()
            try await receiving.value
            throw error
        }
    }

    private func reconnectAfterLostReceipt(_ command: RequestExchange.MemoCommand) async throws -> PostStore {
        do {
            _ = try await exchange(command, openStore(), loseReceipt: true)
            XCTFail("確認応答が失われたのに成功")
        } catch LANError.disconnected {}
        let reopened = try openStore()
        guard case .stored(false) = try await exchange(command, reopened) else {
            XCTFail("再接続後に同じデータを再保存")
            return reopened
        }
        return reopened
    }

    func testMemoRetryAndConflictingRevisions() async throws {
        let id = UUID(), revision = UUID()
        let initial = SharedMemo(id: id, text: "共通", fields: nil, history: [revision])
        let store = try await reconnectAfterLostReceipt(.put(initial))
        XCTAssertEqual(proof.label(SyncProof.memo(id), SyncProof.revision(revision)), "同期済み")
        try await store.editMemo(id: id, body: "Mac側", title: nil, expected: revision)
        let peer = SharedMemo(id: id, text: "iPhone側", fields: nil, history: [revision, UUID()])
        guard case .stored(true) = try await exchange(.put(peer), openPeer()),
              case .conflict = try await exchange(.put(peer), store),
              case .memo(let stored?) = try await exchange(.get(id), openStore()),
              case .conflict = try await exchange(.put(stored), openPeer()),
              case .memo(let retained) = try await exchange(.get(id), openPeer()) else { return XCTFail() }
        XCTAssertEqual(stored.text, "Mac側")
        XCTAssertEqual(retained, peer)
        XCTAssertEqual(proof.label(SyncProof.memo(id), SyncProof.revision(stored.revision)), "競合あり")
        let posts = await store.posts
        XCTAssertEqual(posts.map(\.id), [id])
    }

    @MainActor
    func testDayRetryAndConflictingDrafts() async throws {
        let initial = DayLog(text: "共通")
        let store = try await reconnectAfterLostReceipt(.putDay(day, initial))
        let url = await store.dayURL
        let base = try initial.digest()
        XCTAssertEqual(proof.label(SyncProof.day(day), base), "同期済み")
        let local = DayDraft(DayLog(text: "Mac側"), base: base)
        guard case .saved = try DayArchive.commit(local, date: day, at: url) else { return XCTFail() }
        let peer = DayLog(text: "iPhone側", ancestors: [base])
        guard case .stored(true) = try await exchange(.putDay(day, peer), openPeer()),
              case .conflict = try await exchange(.putDay(day, peer), store),
              case .day(let stored) = try await exchange(.getDay(day), openStore()),
              case .conflict = try await exchange(.putDay(day, stored), openPeer()),
              case .day(let retained) = try await exchange(.getDay(day), openPeer()) else { return XCTFail() }
        XCTAssertEqual(stored, DayLog(text: "Mac側", ancestors: [base]))
        XCTAssertEqual(retained, peer)
        XCTAssertEqual(proof.label(SyncProof.day(day), try stored.digest()), "競合あり")
        XCTAssertEqual(try DayArchive.read(url).count, 1)
    }

    @MainActor
    func testPlanRetryAndConflictingRenamePreserveLaunchAndRemoval() async throws {
        let initial = ProjectPlan(name: "プロジェクト", steps: [.init(title: "作業")])
        let store = try await reconnectAfterLostReceipt(.putPlan(initial))
        let proofKey = SyncProof.plan(initial.identity)
        XCTAssertEqual(proof.label(proofKey, try initial.digest()), "同期済み")
        var library = try PlanArchive.read(projectKey)
        var renamed = initial
        renamed.name = "名称変更"
        try library.save(renamed, replacing: initial.id, launch: true, records: [])
        UserDefaults.standard.set(try JSONEncoder().encode(library), forKey: projectKey)
        var peer = initial
        peer.goal = "iPhone側"
        peer.ancestry = [try initial.digest()]
        guard case .stored(true) = try await exchange(.putPlan(peer), openPeer()),
              case .conflict = try await exchange(.putPlan(peer), store),
              case .plan(let stored) = try await exchange(.getPlan(initial.identity), openStore()),
              case .conflict = try await exchange(.putPlan(stored), openPeer()),
              case .plan(let retained) = try await exchange(.getPlan(initial.identity), openPeer()) else {
            return XCTFail()
        }
        XCTAssertEqual(stored, library.plans.first)
        XCTAssertEqual(retained, peer)
        XCTAssertNil(try PlanArchive.read(peerKey).launchID)
        XCTAssertEqual(try PlanArchive.read(projectKey), library)
        XCTAssertEqual(proof.label(proofKey, try stored.digest()), "競合あり")
        library.remove(stored.id)
        UserDefaults.standard.set(try JSONEncoder().encode(library), forKey: projectKey)
        guard case .stored(false) = try await exchange(.putPlan(initial), openStore()) else {
            return XCTFail("削除した計画が復活")
        }
        XCTAssertEqual(try PlanArchive.read(projectKey), library)
    }

    func testMemoTransferKeepsPrivateAttachmentLocalAndPreservesSharedCode() async throws {
        let store = try openStore()
        let id = UUID(), attachment = UUID()
        let fields = MemoFields(reference: "Sample.swift", line: 2, code: "let x = 1",
                                attachmentName: "端末にある資料.pdf")
        try await store.saveMemo(id: id, body: "メモ", fields: fields, attachmentID: attachment)
        guard case .memo(let outgoing?) = try await exchange(.get(id), store),
              case .stored(true) = try await exchange(.put(outgoing), openPeer()) else { return XCTFail() }
        let received = try await openPeer().posts
        var shared = fields
        shared.attachmentName = nil
        XCTAssertEqual(received.first?.memo, shared)
        XCTAssertNil(received.first?.attachmentID)
        try await openPeer().editMemo(id: id, body: "追記", title: nil, expected: nil)
        guard case .memo(let returning?) = try await exchange(.get(id), openPeer()),
              case .stored(true) = try await exchange(.put(returning), store) else { return XCTFail() }
        let saved = try await openStore().posts
        XCTAssertEqual(saved.first?.text, "追記")
        XCTAssertEqual(saved.first?.memo, fields)
        XCTAssertEqual(saved.first?.attachmentID, attachment)
    }
}

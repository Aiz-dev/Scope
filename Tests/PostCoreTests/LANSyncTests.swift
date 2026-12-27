import Foundation
import Network
import XCTest
@testable import PostCore

// Two independent peers run the production exchange against bounded test fixtures.
// Closing either output wakes a peer waiting for a packet.
private final class MemoryChannel: SyncChannel {
    let input: AsyncStream<Data>
    let output: AsyncStream<Data>.Continuation
    var sent = 0
    var alter: ((Int, Data) throws -> Data)?

    init(_ input: AsyncStream<Data>, _ output: AsyncStream<Data>.Continuation) {
        self.input = input
        self.output = output
    }

    func read() async throws -> Data {
        var reader = input.makeAsyncIterator()
        guard let data = await reader.next() else { throw LANError.disconnected }
        return data
    }

    func write(_ bytes: Data) async throws {
        sent += 1
        output.yield(try alter?(sent, bytes) ?? bytes)
    }

    static func pair() -> (MemoryChannel, MemoryChannel) {
        var toServer: AsyncStream<Data>.Continuation!
        var toPhone: AsyncStream<Data>.Continuation!
        let inbound = AsyncStream<Data> { toServer = $0 }
        let outbound = AsyncStream<Data> { toPhone = $0 }
        return (MemoryChannel(outbound, toServer), MemoryChannel(inbound, toPhone))
    }
}

final class LANSyncTests: XCTestCase {
    func testPairedPeersAndRetryAfterLostReceipt() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let phoneFile = dir.appendingPathComponent("phone")
        let macFile = dir.appendingPathComponent("mac")
        let phone = try PostStore(file: phoneFile)
        let mac = try PostStore(file: macFile)
        _ = try await phone.create(.draft, text: "下書き")
        _ = try await phone.create(.question, text: "未依頼")
        let id = try await phone.create(.question, text: "架空の依頼")
        try await phone.requestAnswer(for: id)
        let pending = await phone.pendingRequests()
        XCTAssertEqual(pending.map(\.id), [id])
        let key = PairingKey()

        func exchange(clientKey: PairingKey, corrupt: Bool = false, dropReceipt: Bool = false) async throws {
            let (client, server) = MemoryChannel.pair()
            client.alter = { number, data in
                if corrupt && number == 2 {
                    var changed = data
                    changed[changed.count - 1] ^= 1
                    return changed
                }
                return data
            }
            server.alter = { number, data in
                if dropReceipt && number == 2 { throw LANError.disconnected }
                return data
            }
            let receiving = Task {
                defer { server.output.finish() }
                try await RequestExchange(key: key).receive(into: mac, over: server)
            }
            do {
                let count = try await LANSync.sendPending(from: phone) { post in
                    try await RequestExchange(key: clientKey).send(post, over: client)
                }
                XCTAssertEqual(count, 1)
            } catch {
                client.output.finish()
                _ = await receiving.result
                throw error
            }
            client.output.finish()
            try await receiving.value
        }

        do { try await exchange(clientKey: PairingKey()); XCTFail("誤鍵を受理") } catch {}
        do { try await exchange(clientKey: key, corrupt: true); XCTFail("改ざんを受理") } catch {}
        let rejected = await mac.posts
        XCTAssertTrue(rejected.isEmpty)
        do { try await exchange(clientKey: key, dropReceipt: true); XCTFail("受領前に成功") } catch {}
        let stillPending = try await PostStore(file: phoneFile).pendingRequests()
        XCTAssertEqual(stillPending.map(\.id), [id])
        let storedBeforeRetry = try await PostStore(file: macFile).posts
        XCTAssertEqual(storedBeforeRetry.map(\.id), [id])
        try await exchange(clientKey: PairingKey(code: key.code))
        let records = try await PostStore(file: macFile).posts
        XCTAssertEqual(records, storedBeforeRetry)
        XCTAssertEqual(records.map(\.text), ["架空の依頼"])
        let local = try await PostStore(file: phoneFile).posts
        XCTAssertEqual(local.map(\.sync), [.localOnly, .localOnly, .delivered])
    }

    @MainActor
    func testTCPOnLoopback() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let phone = try PostStore(file: dir.appendingPathComponent("phone"))
        let mac = try PostStore(file: dir.appendingPathComponent("mac"))
        let id = try await phone.create(.question, text: "TCP確認")
        try await phone.requestAnswer(for: id)
        let key = PairingKey()
        let (statuses, events) = AsyncStream<Result<UInt16, Error>>.makeStream()
        let receiver = try LANReceiver(store: mac, key: key, loopback: true) { status, port in
            switch status {
            case .ready: if let port { events.yield(.success(port)) }
            case .failed(let error), .waiting(let error): events.yield(.failure(error))
            default: break
            }
        } changed: {}
        defer { receiver.stop(); events.finish() }
        let timeout = Task {
            try await Task.sleep(nanoseconds: 5_000_000_000)
            events.finish()
        }
        defer { timeout.cancel() }
        var reader = statuses.makeAsyncIterator()
        let event = await reader.next()
        let port: UInt16
        do { port = try XCTUnwrap(event).get() }
        catch NWError.posix(let code) where code == .EPERM || code == .EACCES {
            throw XCTSkip("ループバック待受の権限がありません（" + String(code.rawValue) + "）")
        }
        let count = try await LANSync.send(from: phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(count, 1)
        let stored = await mac.posts
        XCTAssertEqual(stored.map(\.id), [id])
        let waiting = try await LANSync.fetchAnswers(into: phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(waiting, 0)
        let sample = "表示確認用の模擬回答"
        try await mac.saveAnswer(sample, for: id, on: .imported)
        let returned = try await LANSync.fetchAnswers(into: phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(returned, 1)
        let again = try await LANSync.fetchAnswers(into: phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(again, 0)
        let reopened = try await PostStore(file: dir.appendingPathComponent("phone")).posts
        XCTAssertEqual(reopened.map(\.answer), [.answered(sample)])
        let followUp = try await phone.create(.question, text: "要素が1つなら？", parentID: id)
        let excluded = await phone.pendingRequests()
        XCTAssertTrue(excluded.isEmpty)
        try await phone.requestAnswer(for: followUp)
        let submitted = try await LANSync.send(from: phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(submitted, 1)
        let bytes = Data("let n = [1]".utf8)
        let notes = AnswerNotes(conclusion: "先頭は1", reason: "要素が1つ", example: "[1].first",
                                fileName: "sample.swift", digest: AnswerNotes.hash(bytes),
                                firstLine: 1, lastLine: 1, linesRead: 1)
        XCTAssertTrue(notes.matches(bytes))
        XCTAssertFalse(notes.matches(Data("let n = []".utf8)))
        try await mac.saveAnswer("模擬全文", for: followUp, on: .imported, notes: notes, localSourcePath: "/fixture/sample.swift")
        let countBack = try await LANSync.fetchAnswers(into: phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(countBack, 1)
        let saved = try await PostStore(file: dir.appendingPathComponent("phone")).posts
        XCTAssertEqual(saved.count, 2)
        XCTAssertEqual(saved.last?.parentID, id)
        XCTAssertEqual(saved.last?.notes, notes)
        XCTAssertEqual(saved.last?.answer, .answered("模擬全文"))
        XCTAssertNil(saved.last?.localSourcePath)
        try await mac.importSample(id: followUp, kind: .question, text: "要素が1つなら？", requested: true, parentID: id)
        let repeated = await mac.posts
        XCTAssertEqual(repeated.count, 2)
        XCTAssertEqual(repeated.last?.answer, .answered("模擬全文"))
    }
}

extension LANSyncTests {
    @MainActor
    func testDaySyncRetryUpdateAndConflict() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let prefix = UUID().uuidString
        defer {
            for name in ["phone","mac"] { UserDefaults.standard.removeObject(forKey:prefix+name+".proof") }
        }
        func proof(_ name:String) -> SyncProof {
            SyncProof.read(UserDefaults.standard.data(forKey:prefix+name+".proof") ?? Data())
        }
        func device(_ name: String) throws -> PostStore {
            let folder = dir.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return try PostStore(file: folder.appendingPathComponent("posts.json"), projectKey:prefix+name)
        }
        let phone = try device("phone"), mac = try device("mac")
        let a = await phone.dayURL, b = await mac.dayURL
        let date = "2026-12-10"
        let original = DayLog(tagged: [LogItem(tag: "Dev Path", text: "初版")])
        _ = try DayArchive.accept(original, date: date, at: a)
        _ = try DayArchive.accept(DayLog(text: "旧形式"), date: "2026-12-11", at: b)
        let key = PairingKey()
        let (signals, signal) = AsyncStream<Result<UInt16, Error>>.makeStream()
        let receiver = try LANReceiver(store: mac, key: key, loopback: true) { state, port in
            switch state {
            case .ready: if let port { signal.yield(.success(port)) }
            case .failed(let err), .waiting(let err): signal.yield(.failure(err))
            default: break
            }
        } changed: {}
        defer { receiver.stop(); signal.finish() }
        let timeout = Task { try? await Task.sleep(for: .seconds(5)); signal.finish() }
        defer { timeout.cancel() }
        var reader = signals.makeAsyncIterator()
        let event = await reader.next()
        let port = try XCTUnwrap(event).get()
        func sync() async throws -> LANSync.MemoSyncResult {
            try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        }
        let first = try await sync()
        XCTAssertEqual(first, .init(daysSent: 1, daysReceived: 1))
        XCTAssertEqual(try DayArchive.read(a), try DayArchive.read(b))
        let record = SyncProof.day(date)
        XCTAssertEqual(proof("phone").versions[record],try original.digest())
        XCTAssertEqual(proof("mac").versions[record],try original.digest())
        XCTAssertNil(proof("mac").versions[SyncProof.day("2026-12-11")])
        XCTAssertNotNil(proof("phone").versions[SyncProof.day("2026-12-11")])
        let retry = try await sync()
        XCTAssertEqual(retry, .init())
        var edit = original
        edit.ancestors = [try original.digest()]
        edit.items[0].text = "Mac編集"
        _ = try DayArchive.accept(edit, date: date, at: b)
        let pull = try await sync()
        XCTAssertEqual(pull.daysReceived, 1)
        var left = edit
        left.ancestors?.append(try edit.digest())
        left.text = "端末A"
        var right = left
        right.text = "端末B"
        _ = try DayArchive.accept(left, date: date, at: a)
        _ = try DayArchive.accept(right, date: date, at: b)
        XCTAssertNotEqual(proof("phone").label(record,try left.digest()),"同期済み")
        let conflict = try await sync()
        XCTAssertEqual(proof("phone").label(record,try left.digest()),"競合あり")
        let retryConflict = try await sync()
        XCTAssertEqual(retryConflict,conflict)
        XCTAssertEqual(conflict.dayConflicts, [date])
        XCTAssertEqual(try DayArchive.read(a)[date], left)
        XCTAssertEqual(try DayArchive.read(b)[date], right)
    }

    @MainActor
    func testManualMemoSyncCopiesBothDirectionsOnceAndKeepsOtherDataLocal() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let macFile = dir.appendingPathComponent("mac.json"), phoneFile = dir.appendingPathComponent("iphone.json")
        let mac = try PostStore(file: macFile), phone = try PostStore(file: phoneFile)
        let macID = UUID(), phoneID = UUID()
        var macFields = MemoFields()
        macFields.title = "Macのタイトル"
        macFields.customCategory = "試験"
        macFields.code = "print(1)"
        macFields.attachmentName = "private.txt"
        let attachment = UUID()
        try await mac.saveMemo(id: macID, body: "Macの本文\n2行目", fields: macFields, attachmentID: attachment)
        _ = try await mac.create(.draft, text: "Macの下書き")
        var phoneFields = MemoFields()
        phoneFields.title = "iPhoneのタイトル"
        try await phone.saveMemo(id: phoneID, body: "iPhoneの本文", fields: phoneFields, attachmentID: nil)
        _ = try await phone.create(.question, text: "通常メモではない", requestingAnswer: true)

        let key = PairingKey()
        let (signals, signal) = AsyncStream<Result<UInt16, Error>>.makeStream()
        let receiver = try LANReceiver(store: mac, key: key, loopback: true) { state, port in
            switch state {
            case .ready: if let port { signal.yield(.success(port)) }
            case .failed(let err), .waiting(let err): signal.yield(.failure(err))
            default: break
            }
        } changed: {}
        defer { receiver.stop(); signal.finish() }
        let timeout = Task { try? await Task.sleep(for: .seconds(5)); signal.finish() }
        defer { timeout.cancel() }
        var reader = signals.makeAsyncIterator()
        let event = await reader.next()
        let port = try XCTUnwrap(event).get()
        do {
            _ = try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: PairingKey(), loopback: true)
            XCTFail("Unpaired device completed a memo exchange")
        } catch {}
        let before = await mac.posts
        XCTAssertEqual(before.count, 2)
        let first = try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(first, .init(sent: 1, received: 1, tooLarge: 0))
        let retry = try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(retry, .init())
        let a = try await PostStore(file: macFile).posts
        let b = try await PostStore(file: phoneFile).posts
        XCTAssertEqual(a.count, 3)
        XCTAssertEqual(b.count, 3)
        XCTAssertEqual(a.first(where: { $0.id == phoneID })?.memo?.title, "iPhoneのタイトル")
        XCTAssertEqual(a.first(where: { $0.id == macID })?.attachmentID, attachment)
        let imported = try XCTUnwrap(b.first(where: { $0.id == macID }))
        XCTAssertEqual(imported.text, "Macの本文\n2行目")
        XCTAssertEqual(imported.memo?.title, "Macのタイトル")
        XCTAssertEqual(imported.memo?.customCategory, "試験")
        XCTAssertEqual(imported.memo?.code, "print(1)")
        XCTAssertNil(imported.attachmentID)
        XCTAssertNil(imported.memo?.attachmentName)
        XCTAssertEqual(b.filter { $0.kind == .draft }.count, 0)
        XCTAssertEqual(a.filter { $0.kind == .question }.count, 0)
        // Editable metadata travels with the revision; creation and attachments do not come from the edit.
        var edited = macFields
        edited.project = "Scope"
        edited.reference = "ScopeView.swift"
        edited.line = 42
        edited.sourceURL = URL(string: "https://example.com/docs")
        edited.code = "  print(2)\n"
        edited.category = .idea
        edited.customCategory = nil
        edited.attachmentName = "must-not-replace.txt"
        edited.created = .distantPast
        var invalid = edited
        invalid.line = 0
        do {
            try await mac.editMemo(id: macID, body: "不正な行", title: nil, fields: invalid, expected: nil)
            XCTFail("Invalid line was saved")
        } catch StoreError.invalidTransition {}
        invalid.line = 1
        invalid.sourceURL = URL(string: "file:///fake")
        do {
            try await mac.editMemo(id: macID, body: "不正なURL", title: nil, fields: invalid, expected: nil)
            XCTFail("Invalid URL was saved")
        } catch StoreError.invalidTransition {}
        try await mac.editMemo(id: macID, body: "Macで編集\n保存", title: " 改題 ", fields: edited, expected: nil)
        let pull = try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(pull, .init(received: 1))
        let phoneAfterPull = await phone.posts
        let receivedEdit = try XCTUnwrap(phoneAfterPull.first(where: { $0.id == macID }))
        XCTAssertEqual(receivedEdit.text, "Macで編集\n保存")
        XCTAssertEqual(receivedEdit.memo?.title, "改題")
        XCTAssertEqual(receivedEdit.memo?.project, "Scope")
        XCTAssertEqual(receivedEdit.memo?.reference, "ScopeView.swift")
        XCTAssertEqual(receivedEdit.memo?.line, 42)
        XCTAssertEqual(receivedEdit.memo?.sourceURL, edited.sourceURL)
        XCTAssertEqual(receivedEdit.memo?.code, edited.code)
        XCTAssertEqual(receivedEdit.memo?.category, .idea)
        XCTAssertNil(receivedEdit.memo?.customCategory)
        XCTAssertEqual(receivedEdit.memo?.created, macFields.created)
        let base = try XCTUnwrap(receivedEdit.memoHistory?.last)
        var phoneEdit = try XCTUnwrap(receivedEdit.memo)
        phoneEdit.project = nil
        phoneEdit.reference = nil
        phoneEdit.line = nil
        phoneEdit.sourceURL = nil
        phoneEdit.code = nil
        phoneEdit.category = nil
        phoneEdit.customCategory = "調査中"
        try await phone.editMemo(id: macID, body: "iPhoneで編集", title: "", fields: phoneEdit, expected: base)
        let push = try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(push, .init(sent: 1))
        let savedMac = try await PostStore(file: macFile).posts
        let synced = try XCTUnwrap(savedMac.first(where: { $0.id == macID }))
        XCTAssertEqual(synced.text, "iPhoneで編集")
        XCTAssertNil(synced.memo?.title)
        XCTAssertNil(synced.memo?.code)
        XCTAssertNil(synced.memo?.project)
        XCTAssertNil(synced.memo?.reference)
        XCTAssertNil(synced.memo?.line)
        XCTAssertNil(synced.memo?.sourceURL)
        XCTAssertNil(synced.memo?.category)
        XCTAssertEqual(synced.memo?.customCategory, "調査中")
        XCTAssertEqual(synced.memo?.created, macFields.created)
        XCTAssertEqual(synced.attachmentID, attachment)
        XCTAssertEqual(synced.memo?.attachmentName, "private.txt")
        do {
            try await mac.editMemo(id: macID, body: "古い画面", title: nil, expected: base)
            XCTFail("A stale edit overwrote the current revision")
        } catch StoreError.conflictingID {}
        let common = try XCTUnwrap(synced.memoHistory?.last)
        try await mac.editMemo(id: macID, body: "Macの別案", title: nil, expected: common)
        try await phone.editMemo(id: macID, body: "iPhoneの別案", title: nil, expected: common)
        let divergent = try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(divergent, .init(conflicts: 1))
        let macAfterConflict = await mac.posts
        let phoneAfterConflict = await phone.posts
        XCTAssertEqual(macAfterConflict.first(where: { $0.id == macID })?.text, "Macの別案")
        XCTAssertEqual(phoneAfterConflict.first(where: { $0.id == macID })?.text, "iPhoneの別案")
        try await phone.requestAnswer(for: macID)
        try await phone.requestAnswer(for: macID)
        let pending = await phone.pendingRequests()
        let request = try XCTUnwrap(pending.first(where: { $0.sourceMemoID == macID }))
        XCTAssertNotEqual(request.id, macID)
        XCTAssertEqual(pending.filter { $0.sourceMemoID == macID }.count, 1)
        let sent = try await LANSync.send(from: phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        XCTAssertEqual(sent, 2)
        let macFinal = await mac.posts
        XCTAssertEqual(macFinal.first(where: { $0.id == macID })?.kind, .note)
        XCTAssertEqual(macFinal.first(where: { $0.id == request.id })?.answer, .requested)
    }

    func testOptionalMemoTitleReadsOlderMetadata() throws {
        let old = Data(#"{"created":0,"project":"Dev Path"}"#.utf8)
        let record = try JSONDecoder().decode(MemoFields.self, from: old)
        XCTAssertNil(record.title)
        XCTAssertEqual(record.project, "Dev Path")
    }
}

extension LANSyncTests {
    @MainActor
    func testPlansPinsRenameConflictAndLaunch() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let prefix = UUID().uuidString
        let pk = prefix+"phone", mk = prefix+"mac"
        defer { for k in [pk,mk,pk+".proof",mk+".proof"] { UserDefaults.standard.removeObject(forKey:k) } }
        func proof(_ key:String) -> SyncProof {
            SyncProof.read(UserDefaults.standard.data(forKey:key+".proof") ?? Data())
        }
        func device(_ name: String) throws -> PostStore {
            let folder = dir.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return try PostStore(file: folder.appendingPathComponent("posts.json"), projectKey:prefix+name)
        }
        let phone = try device("phone"), mac = try device("mac")
        let key = PairingKey()
        let (signals, signal) = AsyncStream<Result<UInt16, Error>>.makeStream()
        let receiver = try LANReceiver(store: mac, key: key, loopback: true) { state, port in
            switch state {
            case .ready: if let port { signal.yield(.success(port)) }
            case .failed(let err), .waiting(let err): signal.yield(.failure(err))
            default: break
            }
        } changed: {}
        defer { receiver.stop(); signal.finish() }
        let timeout = Task { try? await Task.sleep(for: .seconds(5)); signal.finish() }
        defer { timeout.cancel() }
        var reader = signals.makeAsyncIterator()
        let event = await reader.next()
        let port = try XCTUnwrap(event).get()
        func sync() async throws -> LANSync.MemoSyncResult {
            try await LANSync.syncMemos(phone, address: "127.0.0.1", port: port, key: key, loopback: true)
        }
        func write(_ plan: ProjectPlan, replacing old: String?, key: String, launch: Bool) throws {
            var lib = try PlanArchive.read(key)
            try lib.save(plan,replacing:old,launch:launch,records:[],today:"2026-12-12")
            UserDefaults.standard.set(try JSONEncoder().encode(lib),forKey:key)
        }
        var p = ProjectPlan(name:"Project", goal:"Goal", steps:[.init(title:"task",priority:.high)])
        p.links = ["https://example.org"]
        try write(p,replacing:nil,key:pk,launch:true)
        try write(.init(name:"Other"),replacing:nil,key:mk,launch:true)
        var fields = MemoFields()
        fields.pinned = true
        let id = UUID()
        try await phone.saveMemo(id:id,body:"x",fields:fields,attachmentID:nil)
        do {
            _ = try await LANSync.syncMemos(phone,address:"127.0.0.1",port:port,key:PairingKey(),loopback:true)
            XCTFail("wrong key")
        } catch {}
        XCTAssertNil(try PlanArchive.read(mk).plan("project"))
        XCTAssertTrue(proof(pk).versions.isEmpty)
        XCTAssertTrue(proof(mk).versions.isEmpty)
        let first = try await sync()
        XCTAssertEqual(first.plansSent,1); XCTAssertEqual(first.plansReceived,1)
        for key in [pk,mk] {
            XCTAssertEqual(proof(key).versions[SyncProof.memo(id)],"original")
            XCTAssertEqual(proof(key).versions[SyncProof.plan("project")],try PlanArchive.read(pk).plan("project")?.digest())
        }
        let pins = await mac.posts
        XCTAssertEqual(pins.first?.memo?.pinned,true)
        XCTAssertEqual(try PlanArchive.read(mk).launchID,"other")
        XCTAssertEqual(try PlanArchive.read(pk).launchID,"project")
        p.name = "New"; p.status = .paused; p.steps[0].done = true
        try write(p,replacing:"project",key:mk,launch:false)
        fields.pinned = nil
        try await mac.editMemo(id:id,body:"x",title:nil,fields:fields,expected:nil)
        let second = try await sync()
        XCTAssertEqual(second.plansReceived,1)
        let unpinned = await phone.posts
        XCTAssertNil(unpinned.first?.memo?.pinned)
        let local = try PlanArchive.read(pk)
        XCTAssertEqual(local.launchID,"new")
        XCTAssertEqual(local.plan("new")?.steps.first?.completedDay,"2026-12-12")
        XCTAssertEqual(local.plan("new")?.status,.paused)
        let retry = try await sync()
        XCTAssertEqual(retry,.init())
        var a = try XCTUnwrap(local.plan("new")), b = a
        a.goal = "left"; b.goal = "right"
        try write(a,replacing:"new",key:pk,launch:true)
        try write(b,replacing:"new",key:mk,launch:false)
        let conflict = try await sync()
        XCTAssertEqual(conflict.planConflicts,["New"])
        XCTAssertTrue(proof(pk).conflicts.contains(SyncProof.plan("project")))
        XCTAssertEqual(try PlanArchive.read(pk).plan("new")?.goal,"left")
        XCTAssertEqual(try PlanArchive.read(mk).plan("new")?.goal,"right")
    }
}

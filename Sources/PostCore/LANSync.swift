import Foundation
import CryptoKit
import Network
import Darwin

enum LANError: LocalizedError {
    case address, key, tooLarge, invalid, disconnected, memoTooLarge
    var errorDescription: String? {
        switch self {
        case .address: return "MacのLAN IPv4アドレスとポートを確認してください。"
        case .key: return "Macに表示された鍵を入力してください。"
        case .tooLarge: return "質問の本文は64 KiBまで送信できます。"
        case .memoTooLarge: return "同期できるデータ量を超えたメモがあります。保存済みの内容は消えていません。"
        case .invalid: return "ペアリング情報または受信内容を確認してください。"
        case .disconnected: return "接続が終了しました。Macの受信状態、鍵、Wi-Fiを確認してください。"
        }
    }
}

struct PairingKey {
    let value: SymmetricKey
    init() { value = SymmetricKey(size: .bits256) }
    init(code: String) throws {
        guard code.utf8.count == 44, let data = Data(base64Encoded: code), data.count == 32
        else { throw LANError.key }
        value = SymmetricKey(data: data)
    }
    var code: String { value.withUnsafeBytes { Data($0).base64EncodedString() } }
}

// Each direction and protocol step has its own authenticated context.
// Fresh challenges on both ends bind all three messages to this exchange.
struct RequestExchange {
    static let textLimit = 65536
    let key: PairingKey
    struct Request: Codable {
        let id: UUID
        let text: String
        var parentID: UUID?
        var memo: MemoFields?
    }

    struct Reply: Codable {
        let id: UUID
        let answer: String?
        var notes: AnswerNotes?
    }

    enum MemoCommand: Codable {
        case inventory
        case versions
        case get(UUID)
        case put(SharedMemo)
        case days
        case getDay(String)
        case putDay(String, DayLog)
        case plans
        case getPlan(String)
        case managedPlans(Int)
        case managedPlan(String, Int)
        case putPlan(ProjectPlan)
        case development(DevSyncSnapshot)
        case confirmTasks(DevTaskReceipt)

        var supportsParts: Bool {
            switch self {
            case .development, .confirmTasks: return true
            default: return false
            }
        }
    }

    enum MemoReply: Codable {
        case inventory([UUID])
        // Optional keyed value keeps the original "_0" array readable by Build 36.
        case versions([MemoStamp], developmentVersion: Int? = nil)
        case development(DevSyncSnapshot, changes: Int, conflicts: Int, needsReceipt: Bool)
        case conflict
        case memo(SharedMemo?)
        case days([String:String])
        case day(DayLog)
        case plans([String:String])
        case plan(ProjectPlan)
        case stored(Bool)
        case tooLarge
    }

    func memo(_ command: MemoCommand, over wire: SyncChannel) async throws -> MemoReply {
        let client = challenge()
        try await wire.write(client)
        let server = try open(try await wire.read(), step: "hello", context: client)
        guard server.count == 32 else { throw LANError.invalid }
        let session = client + server
        let body = try JSONEncoder().encode(command)
        if command.supportsParts {
            try await sendDevelopment(body, step: "memo-request-v1", session: session, wire: wire)
        } else {
            let request = try seal(body, step: "memo-request-v1", context: session)
            guard request.count <= LANChannel.frameLimit else { throw LANError.memoTooLarge }
            try await wire.write(request)
        }
        var reply = try open(try await wire.read(), step: "memo-reply-v1", context: session)
        if command.supportsParts {
            reply = try await developmentBody(reply, step: "memo-reply-v1", session: session, wire: wire)
        }
        return try JSONDecoder().decode(MemoReply.self, from: reply)
    }

    // Histories may exceed the existing single-frame limit. Keep the transport
    // bound intact and authenticate the length, direction and position of each
    // part. Nothing is decoded or applied until every part has been received.
    private static let partSize = LANChannel.frameLimit - 64
    private static let developmentLimit = 16 * 1024 * 1024
    private struct Parts: Codable { let developmentBytes: Int }

    private func sendDevelopment(_ body: Data, step: String, session: Data, wire: SyncChannel) async throws {
        guard body.count <= Self.developmentLimit else { throw LANError.memoTooLarge }
        if body.count <= Self.partSize {
            try await wire.write(seal(body, step: step, context: session))
            return
        }
        let header = try JSONEncoder().encode(Parts(developmentBytes: body.count))
        try await wire.write(seal(header, step: step, context: session))
        for start in stride(from: 0, to: body.count, by: Self.partSize) {
            let part = body.subdata(in: start..<min(start + Self.partSize, body.count))
            try await wire.write(seal(part, step: "\(step)/development/\(body.count)/\(start)", context: session))
        }
    }

    private func developmentBody(_ first: Data, step: String, session: Data, wire: SyncChannel) async throws -> Data {
        guard let header = try? JSONDecoder().decode(Parts.self, from: first) else { return first }
        let total = header.developmentBytes
        guard total > Self.partSize, total <= Self.developmentLimit else { throw LANError.invalid }
        var data = Data()
        while data.count < total {
            let position = "\(step)/development/\(total)/\(data.count)"
            let part = try open(try await wire.read(), step: position, context: session)
            guard part.count == min(total - data.count, Self.partSize) else { throw LANError.invalid }
            data.append(part)
        }
        return data
    }

    func fetch(_ id: UUID, over wire: SyncChannel) async throws -> Reply {
        let client = challenge()
        try await wire.write(client)
        let server = try open(try await wire.read(), step: "hello", context: client)
        guard server.count == 32 else { throw LANError.invalid }
        let session = client + server
        try await wire.write(seal(try JSONEncoder().encode(id), step: "fetch-answer", context: session))
        let payload = try open(try await wire.read(), step: "answer", context: session)
        let reply = try JSONDecoder().decode(Reply.self, from: payload)
        guard reply.id == id else { throw LANError.invalid }
        return reply
    }

    func seal(_ bytes: Data, step: String, context: Data) throws -> Data {
        let aad = Data(("DevPost/1/" + step).utf8) + context
        return try ChaChaPoly.seal(bytes, using: key.value, authenticating: aad).combined
    }
    func open(_ bytes: Data, step: String, context: Data) throws -> Data {
        let aad = Data(("DevPost/1/" + step).utf8) + context
        return try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: bytes), using: key.value, authenticating: aad)
    }
    func challenge() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }

    func send(_ post: Post, over wire: SyncChannel) async throws {
        guard post.kind == .question, post.answer == .requested, post.sync == .localOnly else {
            throw StoreError.invalidTransition
        }
        guard post.text.utf8.count <= Self.textLimit else { throw LANError.tooLarge }
        let client = challenge()
        try await wire.write(client)
        let server = try open(try await wire.read(), step: "hello", context: client)
        guard server.count == 32 else { throw LANError.invalid }
        let session = client + server
        let payload = try JSONEncoder().encode(Request(id: post.id, text: post.text, parentID: post.parentID, memo: post.memo))
        try await wire.write(seal(payload, step: post.parentID == nil ? "requested-question" : "follow-up", context: session))
        let receipt = try open(try await wire.read(), step: "stored", context: session)
        guard receipt == Data(post.id.uuidString.utf8) else { throw LANError.invalid }
    }

    // A legacy request never discloses a reset library. Re-check the generation for
    // each individual read as either device can reset after the inventory request.
    @MainActor private func planReply(_ store: PostStore, generation: Int?, id: String? = nil) throws -> MemoReply {
        let library = try PlanArchive.read(store.projectKey,file:store.managementFile)
        guard library.managementGeneration == generation else { return .conflict }
        if let id {
            guard let plan = library.plans.first(where: { $0.identity == id }),
                  plan.managementGeneration == generation else { return .conflict }
            return .plan(plan)
        }
        var stamps: [String:String] = [:]
        for plan in library.plans {
            guard plan.managementGeneration == generation else { return .conflict }
            stamps[plan.identity] = try plan.digest()
        }
        return .plans(stamps)
    }

    @MainActor private func storePlan(_ value: ProjectPlan, into store: PostStore) throws -> MemoReply {
        let current = try PlanArchive.read(store.projectKey,file:store.managementFile)
        guard current.managementGeneration == value.managementGeneration else { return .conflict }
        if !current.allows(value) {
            // Preserve the old no-op receipt for an already removed legacy plan.
            if current.managementGeneration == nil, current.removed?.contains(value.identity) == true,
               !current.plans.contains(where: { $0.identity == value.identity }) { return .stored(false) }
            return .conflict
        }
        return .stored(try PlanArchive.accept(value, key:store.projectKey,file:store.managementFile))
    }

    func receive(into store: PostStore, over wire: SyncChannel) async throws {
        let client = try await wire.read()
        guard client.count == 32 else { throw LANError.invalid }
        let server = challenge()
        try await wire.write(seal(server, step: "hello", context: client))
        let session = client + server
        let packet = try await wire.read()
        if let payload = try? open(packet, step: "memo-request-v1", context: session) {
            let body = try await developmentBody(payload, step: "memo-request-v1", session: session, wire: wire)
            let command = try JSONDecoder().decode(MemoCommand.self, from: body)
            if body.count != payload.count {
                guard command.supportsParts else { throw LANError.invalid }
            }
            let reply: MemoReply
            switch command {
            case .inventory:
                reply = .inventory(await store.sharedMemos().map(\.id))
            case .versions:
                let stamps = await store.sharedMemos().map { MemoStamp(id: $0.id, revision: $0.revision) }
                reply = .versions(stamps, developmentVersion: store.projectKey == nil ? nil : 1)
            case .confirmTasks(let receipt):
                do {
                    try await PlanArchive.confirmTasks(store, receipt: receipt)
                    reply = .stored(true)
                } catch ManagementStore.Issue.overlap { reply = .conflict }
            case .development(let incoming):
                do {
                    let received = try await PlanArchive.development(store, receiving: incoming)
                    reply = .development(received.snapshot, changes: received.changes,
                                         conflicts: received.conflicts, needsReceipt: received.needsReceipt)
                } catch ManagementStore.Issue.overlap { reply = .conflict }
                  catch StoreError.invalidTransition { reply = .conflict }
            case .get(let id):
                reply = .memo(await store.sharedMemos().first(where: { $0.id == id }))
            case .plans:
                reply = try await planReply(store, generation:nil)
            case .managedPlans(let generation):
                reply = try await planReply(store, generation:generation)
            case .getPlan(let id):
                reply = try await planReply(store, generation:nil, id:id)
            case .managedPlan(let id, let generation):
                reply = try await planReply(store, generation:generation, id:id)
            case .putPlan(let value):
                do { reply = try await storePlan(value, into:store) }
                catch StoreError.conflictingID { reply = .conflict }
                if case .stored(true) = reply {
                    await SyncProof.received(store.projectKey, SyncProof.plan(value.identity), try? value.digest(), conflict:false)
                } else if case .conflict = reply {
                    await SyncProof.received(store.projectKey, SyncProof.plan(value.identity), nil, conflict:true)
                }
            case .days:
                let logs = try await DayArchive.read(store.dayURL)
                reply = .days(try logs.mapValues { try $0.digest() })
            case .getDay(let date):
                guard let day = try await DayArchive.read(store.dayURL)[date] else { throw LANError.invalid }
                reply = .day(day)
            case .putDay(let date, let day):
                do { reply = .stored(try await DayArchive.accept(day, date: date, at: store.dayURL)) }
                catch StoreError.conflictingID { reply = .conflict }
                if case .stored(true) = reply {
                    await SyncProof.received(store.projectKey, SyncProof.day(date), try? day.digest(), conflict:false)
                } else if case .conflict = reply {
                    await SyncProof.received(store.projectKey, SyncProof.day(date), nil, conflict:true)
                }
            case .put(let memo):
                do { reply = .stored(try await store.receiveSharedMemo(memo)) }
                catch StoreError.conflictingID { reply = .conflict }
                if case .stored(true) = reply {
                    await SyncProof.received(store.projectKey, SyncProof.memo(memo.id), SyncProof.revision(memo.revision), conflict:false)
                } else if case .conflict = reply {
                    await SyncProof.received(store.projectKey, SyncProof.memo(memo.id), nil, conflict:true)
                }
            }
            let response = try JSONEncoder().encode(reply)
            if case .development = reply, response.count <= Self.developmentLimit {
                try await sendDevelopment(response, step: "memo-reply-v1", session: session, wire: wire)
                return
            }
            let data = try seal(response, step: "memo-reply-v1", context: session)
            if data.count > LANChannel.frameLimit {
                try await wire.write(seal(JSONEncoder().encode(MemoReply.tooLarge), step: "memo-reply-v1", context: session))
            } else {
                try await wire.write(data)
            }
            return
        }
        if let query = try? open(packet, step: "fetch-answer", context: session) {
            let id = try JSONDecoder().decode(UUID.self, from: query)
            guard let post = await store.posts.first(where: { $0.id == id && $0.sync == .imported && $0.kind == .question }) else { throw LANError.invalid }
            let result: String?
            switch post.answer {
            case .answered(let text): result = text
            case .requested: result = nil
            default: throw LANError.invalid
            }
            let reply = try JSONEncoder().encode(Reply(id: id, answer: result, notes: post.notes))
            try await wire.write(seal(reply, step: "answer", context: session))
            return
        }
        let basic = try? open(packet, step: "requested-question", context: session)
        let payload = try basic ?? open(packet, step: "follow-up", context: session)
        let request = try JSONDecoder().decode(Request.self, from: payload)
        guard (basic == nil) == (request.parentID != nil), request.text.utf8.count <= Self.textLimit else { throw LANError.tooLarge }
        try await store.importSample(id: request.id, kind: .question, text: request.text, requested: true, parentID: request.parentID, memo: request.memo)
        try await wire.write(seal(Data(request.id.uuidString.utf8), step: "stored", context: session))
    }
}

protocol SyncChannel {
    func read() async throws -> Data
    func write(_ bytes: Data) async throws
}

final class LANChannel: SyncChannel {
    // JSON may escape each input byte as six ASCII bytes.
    static let frameLimit = 400_000
    let connection: NWConnection
    private let deadline: DispatchWorkItem
    init(_ connection: NWConnection) {
        self.connection = connection
        deadline = DispatchWorkItem { connection.cancel() }
        let queue = DispatchQueue(label: "DevPost.connection")
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 12, execute: deadline)
    }
    func close() { deadline.cancel(); connection.cancel() }

    private func exact(_ count: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                if let data, data.count == count { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error as Error? ?? LANError.disconnected) }
            }
        }
    }
    func read() async throws -> Data {
        let count = try await exact(4).reduce(0) { ($0 << 8) | Int($1) }
        guard (1...Self.frameLimit).contains(count) else { throw LANError.invalid }
        return try await exact(count)
    }
    func write(_ bytes: Data) async throws {
        guard (1...Self.frameLimit).contains(bytes.count) else { throw LANError.tooLarge }
        var length = UInt32(bytes.count).bigEndian
        let frame = withUnsafeBytes(of: &length) { Data($0) } + bytes
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.send(content: frame, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            })
        }
    }
}

enum LANSync {
    static func parameters() -> NWParameters {
        let parameters = NWParameters.tcp
        parameters.acceptLocalOnly = true
        return parameters
    }

    static func send(from store: PostStore, address: String, port: UInt16, key: PairingKey,
                     loopback: Bool = false) async throws -> Int {
        let connect = try connector(address: address, port: port, loopback: loopback)
        return try await sendPending(from: store) { post in
            let wire = connect()
            defer { wire.close() }
            try await RequestExchange(key: key).send(post, over: wire)
        }
    }

    static func fetchAnswers(into store: PostStore, address: String, port: UInt16, key: PairingKey,
                             loopback: Bool = false) async throws -> Int {
        let connect = try connector(address: address, port: port, loopback: loopback)
        var count = 0
        for post in await store.posts where post.sync == .delivered && post.answer == .requested {
            let wire = connect()
            defer { wire.close() }
            let reply = try await RequestExchange(key: key).fetch(post.id, over: wire)
            if let text = reply.answer {
                try await store.saveAnswer(text, for: post.id, on: .delivered, notes: reply.notes)
                count += 1
            }
        }
        return count
    }

    struct MemoSyncResult: Equatable {
        var sent = 0
        var received = 0
        var tooLarge = 0
        var conflicts = 0
        var daysSent = 0
        var daysReceived = 0
        var dayConflicts: [String] = []
        var plansSent = 0
        var plansReceived = 0
        var planConflicts: [String] = []
        var developmentSent = 0
        var developmentReceived = 0
        var developmentConflicts = 0
        var developmentUnavailable = false
        var developmentTooLarge = false
    }

    static func syncMemos(_ store: PostStore, address: String, port: UInt16, key: PairingKey,
                          loopback: Bool = false) async throws -> MemoSyncResult {
        let connect = try connector(address: address, port: port, loopback: loopback)
        let exchange = RequestExchange(key: key)
        func run(_ request: RequestExchange.MemoCommand) async throws -> RequestExchange.MemoReply {
            let wire = connect()
            defer { wire.close() }
            return try await exchange.memo(request, over: wire)
        }
        return try await syncMemos(store, run:run)
    }

    static func syncMemos(_ store: PostStore,
                          run: (RequestExchange.MemoCommand) async throws -> RequestExchange.MemoReply) async throws -> MemoSyncResult {
        // Fail before resetting the sync proof or transmitting anything when
        // another window is awaiting recovery. Re-check again at each plan.
        _ = try await PlanArchive.read(store.projectKey,file:store.managementFile)
        let local = await store.sharedMemos()
        let byID = Dictionary(uniqueKeysWithValues: local.map { ($0.id, $0) })
        let inventory = try await run(.versions)
        if case .tooLarge = inventory { throw LANError.memoTooLarge }
        guard case .versions(let remote, let developmentVersion) = inventory else { throw LANError.invalid }
        let remoteIDs = Set(remote.map(\.id))
        guard remoteIDs.count == remote.count else { throw LANError.invalid }
        var proof = SyncProof()
        // The authenticated inventory belongs to this run. Never reuse another peer's stamps.
        await proof.save(store.projectKey)
        var result = MemoSyncResult()
        func upload(_ value: SharedMemo) async throws -> MemoSyncResult {
            var outcome = MemoSyncResult()
            do {
                switch try await run(.put(value)) {
                case .stored(let added): if added { outcome.sent = 1 }
                case .conflict: outcome.conflicts = 1
                default: throw LANError.invalid
                }
            } catch LANError.memoTooLarge { outcome.tooLarge = 1 }
            return outcome
        }
        for stamp in remote {
            let ours = byID[stamp.id]
            let record = SyncProof.memo(stamp.id)
            if let ours, ours.revision == stamp.revision {
                proof.versions[record] = SyncProof.revision(stamp.revision)
                continue
            }
            if let ours, ours.follows(stamp.revision) {
                let outcome = try await upload(ours)
                if outcome.sent == 1 { proof.versions[SyncProof.memo(ours.id)] = SyncProof.revision(ours.revision) }
                if outcome.conflicts > 0 { proof.conflicts.insert(SyncProof.memo(ours.id)) }
                result.sent += outcome.sent
                result.tooLarge += outcome.tooLarge
                result.conflicts += outcome.conflicts
                continue
            }
            switch try await run(.get(stamp.id)) {
            case .memo(let memo):
                guard let memo else { continue }
                guard memo.id == stamp.id else { throw LANError.invalid }
                do { if try await store.receiveSharedMemo(memo) {
                    result.received += 1
                    proof.versions[record] = SyncProof.revision(memo.revision)
                } }
                catch StoreError.conflictingID { result.conflicts += 1; proof.conflicts.insert(record) }
            case .tooLarge: result.tooLarge += 1
            default: throw LANError.invalid
            }
        }
        for memo in local where !remoteIDs.contains(memo.id) {
            let outcome = try await upload(memo)
            if outcome.sent == 1 { proof.versions[SyncProof.memo(memo.id)] = SyncProof.revision(memo.revision) }
            if outcome.conflicts > 0 { proof.conflicts.insert(SyncProof.memo(memo.id)) }
            result.sent += outcome.sent
            result.tooLarge += outcome.tooLarge
            result.conflicts += outcome.conflicts
        }
        let url = await store.dayURL
        let logs = try await DayArchive.read(url)
        guard case .days(let peer) = try await run(.days) else { throw LANError.invalid }
        for date in Set(logs.keys).union(peer.keys).sorted() {
            let day = logs[date]
            let stamp = peer[date]
            let record = SyncProof.day(date)
            if try day?.digest() == stamp { proof.versions[record] = stamp; continue }
            do {
                if let day, stamp == nil || day.ancestors?.contains(stamp ?? "") == true {
                    switch try await run(.putDay(date, day)) {
                    case .stored(let added): if added { result.daysSent += 1; proof.versions[record] = try day.digest() }
                    case .conflict: result.dayConflicts.append(date); proof.conflicts.insert(record)
                    default: throw LANError.invalid
                    }
                } else {
                    switch try await run(.getDay(date)) {
                    case .day(let incoming):
                        if try await DayArchive.accept(incoming, date: date, at: url) { result.daysReceived += 1; proof.versions[record] = try incoming.digest() }
                    case .tooLarge: result.tooLarge += 1
                    default: throw LANError.invalid
                    }
                }
            } catch LANError.memoTooLarge { result.tooLarge += 1 }
              catch StoreError.conflictingID { result.dayConflicts.append(date); proof.conflicts.insert(record) }
        }
        if store.projectKey != nil {
            let library = try await PlanArchive.read(store.projectKey,file:store.managementFile)
            // Start with the existing command. Only a reset peer will decline the
            // legacy inventory. Do not send any new command to an old peer.
            let generation = library.managementGeneration
            var reply = try await run(.plans)
            if let generation {
                if case .conflict = reply { reply = try await run(.managedPlans(generation)) }
                else if case .plans = reply { reply = .conflict }
            }
            if case .conflict = reply {
                result.developmentUnavailable = true
                result.planConflicts.append("管理データの初期化状況が異なります")
                await proof.save(store.projectKey)
                return result
            }
            guard case .plans(let stamps) = reply else { throw LANError.invalid }
            for id in Set(library.plans.map(\.identity)).union(stamps.keys).sorted() {
                // A local edit, deletion or reset during transfer invalidates the
                // snapshot for this item. Never push the previously read copy.
                let current = try await PlanArchive.read(store.projectKey,file:store.managementFile)
                guard current.managementGeneration == generation, current.managementStamp == library.managementStamp else {
                    result.planConflicts.append("同期中に管理データが変更されました")
                    break
                }
                let local = current.plans.first { $0.identity == id }
                let record = SyncProof.plan(id)
                if let local, local.managementGeneration != generation {
                    result.planConflicts.append(local.name)
                    proof.conflicts.insert(record)
                    continue
                }
                if let local, try local.digest() == stamps[id] { proof.versions[record] = stamps[id]; continue }
                do {
                    if let plan = local, stamps[id] == nil || plan.ancestry?.contains(stamps[id] ?? "") == true {
                        switch try await run(.putPlan(plan)) {
                        case .stored(let added): if added { result.plansSent += 1; proof.versions[record] = try plan.digest() }
                        case .conflict: result.planConflicts.append(plan.name); proof.conflicts.insert(record)
                        default: throw LANError.invalid
                        }
                    } else if local != nil || current.removed?.contains(id) != true {
                        let request = generation.map { RequestExchange.MemoCommand.managedPlan(id, $0) } ?? .getPlan(id)
                        switch try await run(request) {
                        case .plan(let plan):
                            guard plan.identity == id else { throw LANError.invalid }
                            guard current.allows(plan) else { throw StoreError.conflictingID }
                            if try await PlanArchive.accept(plan, key:store.projectKey,file:store.managementFile) { result.plansReceived += 1; proof.versions[record] = try plan.digest() }
                        case .conflict: throw StoreError.conflictingID
                        case .tooLarge: result.tooLarge += 1
                        default: throw LANError.invalid
                        }
                    }
                } catch LANError.memoTooLarge { result.tooLarge += 1 }
                  catch StoreError.conflictingID { result.planConflicts.append(local?.name ?? id); proof.conflicts.insert(record) }
            }
            await proof.save(store.projectKey)
            // Keep legacy peers on the existing protocol. The shared types
            // separately check each project's generation, identity and digest.
            guard developmentVersion == 1 else {
                result.developmentUnavailable = true
                return result
            }
            do {
                let outgoing = try await PlanArchive.development(store, expecting: library)
                switch try await run(.development(outgoing.snapshot)) {
                case .development(let incoming, let changes, let conflicts, let needsReceipt):
                    guard changes >= 0, conflicts >= 0 else { throw LANError.invalid }
                    let local = try await PlanArchive.development(store, receiving: incoming, expecting: library)
                    result.developmentSent = changes
                    result.developmentReceived = local.changes
                    result.developmentConflicts = max(conflicts, local.conflicts)
                    if needsReceipt {
                        let receipt = DevTaskReceipt(saved: local.snapshot, from: incoming)
                        if !receipt.revisions.isEmpty {
                            guard case .stored(true) = try await run(.confirmTasks(receipt)) else { throw LANError.invalid }
                        }
                    }
                case .tooLarge: result.developmentTooLarge = true
                case .conflict: result.developmentUnavailable = true
                default: throw LANError.invalid
                }
            } catch ManagementStore.Issue.overlap { result.developmentUnavailable = true }
              catch LANError.memoTooLarge { result.developmentTooLarge = true }
            return result
        }
        await proof.save(store.projectKey)
        return result
    }

    private static func connector(address: String, port: UInt16, loopback: Bool) throws -> () -> LANChannel {
        guard let ip = IPv4Address(address), let port = NWEndpoint.Port(rawValue: port), port.rawValue > 0
        else { throw LANError.address }
        let params = parameters()
        params.requiredInterfaceType = loopback ? .loopback : .wifi
        // A numeric, directly attached peer only. Never route via a gateway.
        params.preferNoProxies = true
        let localAddresses = LANSync.interfaces()
        let target = ip.rawValue
        guard loopback ? address == "127.0.0.1" : localAddresses.contains(where: { item in
            zip(zip(target, item.ip), item.mask).allSatisfy { ($0.0.0 & $0.1) == ($0.0.1 & $0.1) }
        }) else { throw LANError.address }
        return { LANChannel(NWConnection(host: .ipv4(ip), port: port, using: params)) }
    }

    static func sendPending(from store: PostStore, transfer: (Post) async throws -> Void) async throws -> Int {
        var sent = 0
        var firstError: Error?
        for post in await store.pendingRequests() {
            do {
                try await transfer(post)
                try await store.confirmReceipt(post.id)
                sent += 1
            } catch LANError.tooLarge { firstError = LANError.tooLarge }
        }
        if let firstError { throw firstError }
        return sent
    }

    static func interfaces() -> [(address: String, ip: Data, mask: Data)] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0 else { return [] }
        defer { freeifaddrs(head) }
        var result: [(String, Data, Data)] = []
        var cursor = head
        while let item = cursor?.pointee {
            cursor = item.ifa_next
            guard String(cString: item.ifa_name).hasPrefix("en"),
                  let addr = item.ifa_addr, addr.pointee.sa_family == AF_INET,
                  let mask = item.ifa_netmask else { continue }
            func bytes(_ ptr: UnsafePointer<sockaddr>) -> Data {
                var ip = UnsafeRawPointer(ptr).load(as: sockaddr_in.self).sin_addr
                return withUnsafeBytes(of: &ip) { Data($0) }
            }
            let ip = bytes(addr)
            result.append((ip.map(String.init).joined(separator: "."), ip, bytes(mask)))
        }
        return result
    }
}

@MainActor
final class LANReceiver {
    private let listener: NWListener
    private var active: [UUID: LANChannel] = [:]
    private var stopped = false

    init(store: PostStore, key: PairingKey, loopback: Bool = false,
         state: @escaping (NWListener.State, UInt16?) -> Void,
         changed: @escaping () async -> Void) throws {
        let params = LANSync.parameters()
        if loopback { params.requiredInterfaceType = .loopback }
        else { params.prohibitedInterfaceTypes = [.cellular, .loopback, .other] }
        listener = try NWListener(using: params)
        listener.stateUpdateHandler = { [weak self] status in
            Task { @MainActor in
                guard let self, !self.stopped else { return }
                state(status, self.listener.port?.rawValue)
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in
                guard let self, !self.stopped, self.active.count < 4 else { connection.cancel(); return }
                let id = UUID()
                let wire = LANChannel(connection)
                self.active[id] = wire
                defer { wire.close(); self.active[id] = nil }
                try? await RequestExchange(key: key).receive(into: store, over: wire)
                await changed()
            }
        }
        listener.start(queue: .main)
    }

    func stop() {
        stopped = true
        listener.cancel()
        for wire in active.values { wire.close() }
        active.removeAll()
    }
}

// Proof of a version, never a blanket flag on a record. Stored apart from synced files.
struct SyncProof: Codable {
    var versions: [String:String] = [:]
    var conflicts: Set<String> = []
    static func memo(_ id:UUID) -> String { "m." + id.uuidString }
    static func day(_ date:String) -> String { "d." + date }
    static func plan(_ id:String) -> String { "p." + id }
    static func revision(_ id:UUID?) -> String { id?.uuidString ?? "original" }

    func label(_ key:String, _ version:String?) -> String {
        if conflicts.contains(key) { return "競合あり" }
        if let version, versions[key] == version { return "同期済み" }
        #if os(macOS)
        return "同期未確認"
        #else
        return "同期待ち"
        #endif
    }
    @MainActor func save(_ key:String?) {
        guard let key, let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data,forKey:key + ".proof")
    }
    static func read(_ data:Data) -> Self { (try? JSONDecoder().decode(Self.self,from:data)) ?? Self() }

    @MainActor static func received(_ key:String?, _ record:String, _ version:String?, conflict:Bool) {
        guard let key else { return }
        var proof = read(UserDefaults.standard.data(forKey:key + ".proof") ?? Data())
        if conflict { proof.conflicts.insert(record) }
        else if let version {
            proof.conflicts.remove(record)
            proof.versions[record] = version
        } else { return }
        proof.save(key)
    }
}

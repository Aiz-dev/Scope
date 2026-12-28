import Foundation
import Network
import XCTest
@testable import PostCore

final class DevWireTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private func peer(_ name: String) throws -> PostStore {
        let dir = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return try PostStore(file: dir.appendingPathComponent("posts.json"),
                             projectKey: "DevWireTests.\(root.lastPathComponent).\(name)")
    }

    override func tearDownWithError() throws {
        for name in ["mac", "phone"] {
            let key = "DevWireTests.\(root.lastPathComponent).\(name)"
            for suffix in ["", ".proof"] { UserDefaults.standard.removeObject(forKey: key + suffix) }
        }
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    @MainActor private func sync(_ source: PostStore, _ target: PostStore) async throws -> LANSync.MemoSyncResult {
        let key = PairingKey()
        let (signals, signal) = AsyncStream<Result<UInt16, Error>>.makeStream()
        let receiver = try LANReceiver(store: target, key: key, loopback: true) { state, port in
            switch state {
            case .ready: if let port { signal.yield(.success(port)) }
            case .failed(let err), .waiting(let err): signal.yield(.failure(err))
            default: break
            }
        } changed: {}
        defer { receiver.stop(); signal.finish() }
        let timeout = Task { try? await Task.sleep(for: .seconds(8)); signal.finish() }
        defer { timeout.cancel() }
        var iterator = signals.makeAsyncIterator()
        let event = await iterator.next()
        let port = try XCTUnwrap(event).get()
        return try await LANSync.syncMemos(source, address: "127.0.0.1", port: port, key: key, loopback: true)
    }

    @MainActor
    func testStudyAndTaskCrossBothWaysThroughProductionLAN() async throws {
        let mac = try peer("mac"), phone = try peer("phone")
        let task = ProjectPlan.Step(title: "空入力を弾くテストを書く")
        var entry = LearningEntry()
        entry.selectUnit("U02")
        entry.attendance = .attended
        entry.studiedDay = "2026-12-27"
        try DevArchive.commit(at: mac.managementFile, from: .init()) {
            $0.prepareStudy(library: .init())
            $0.learning = [entry]
        }
        try DevArchive.commit(at: phone.managementFile, from: .init()) {
            $0.prepareStudy(library: .init())
            $0.personal?.plan.steps.append(task)
        }
        _ = try await sync(phone, mac)
        let a = try DevArchive.read(mac.managementFile)
        let b = try DevArchive.read(phone.managementFile)
        XCTAssertEqual(a.personal?.plan.steps.filter { $0.id == task.id }, [task])
        XCTAssertEqual(b.learning?.first { $0.id == entry.id }?.attendance, .attended)
        _ = try await sync(try peer("mac"), try peer("phone"))
        XCTAssertEqual(try DevArchive.read(mac.managementFile), a)
        XCTAssertEqual(try DevArchive.read(phone.managementFile), b)
    }
}

// A deterministic cable cut with the production envelope, key and storage path.
private final class WireEnd: SyncChannel {
    let reader: AsyncStream<Data>
    let writer: AsyncStream<Data>.Continuation
    let dropAt: Int?
    private(set) var sends = 0

    init(_ reader: AsyncStream<Data>, _ writer: AsyncStream<Data>.Continuation, dropAt: Int?) {
        self.reader = reader
        self.writer = writer
        self.dropAt = dropAt
    }

    func read() async throws -> Data {
        var next = reader.makeAsyncIterator()
        guard let bytes = await next.next() else { throw LANError.disconnected }
        return bytes
    }

    func write(_ bytes: Data) async throws {
        sends += 1
        if sends == dropAt { writer.finish(); throw LANError.disconnected }
        guard bytes.count <= LANChannel.frameLimit else { throw LANError.invalid }
        writer.yield(bytes)
    }
}

extension DevWireTests {
    private func exchange(_ request: RequestExchange.MemoCommand, with other: PostStore,
                          cutRequest: Int? = nil, cutReply: Int? = nil) async throws -> RequestExchange.MemoReply {
        let a = AsyncStream<Data>.makeStream(), b = AsyncStream<Data>.makeStream()
        let client = WireEnd(a.stream, b.continuation, dropAt: cutRequest)
        let server = WireEnd(b.stream, a.continuation, dropAt: cutReply)
        let exchange = RequestExchange(key: PairingKey())
        async let receive: Void = {
            defer { server.writer.finish() }
            try await exchange.receive(into: other, over: server)
        }()
        defer { client.writer.finish() }
        do {
            let answer = try await exchange.memo(request, over: client)
            try await receive
            return answer
        } catch {
            client.writer.finish()
            _ = try? await receive
            throw error
        }
    }

    @MainActor
    func testLegacyCodecsAndNoUnknownCommandsOrPreparationForOldPeer() async throws {
        enum OldReply: Codable { case versions([MemoStamp]) }
        let old = OldReply.versions([MemoStamp(id: UUID(), revision: nil)])
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        guard case .versions(let oldValues, nil) = try decoder.decode(RequestExchange.MemoReply.self,
                                                                       from: encoder.encode(old)) else { return XCTFail() }
        let mac = try peer("mac"), phone = try peer("phone")
        let response = try await exchange(.versions, with: mac)
        guard case .versions(_, 1) = response else { return XCTFail("new peer lacks capability") }
        guard case .versions(let decoded) = try decoder.decode(OldReply.self, from: encoder.encode(response)) else {
            return XCTFail("legacy inventory")
        }
        XCTAssertTrue(decoded.isEmpty)
        XCTAssertEqual(oldValues.count, 1)
        let result = try await LANSync.syncMemos(phone) { command in
            switch command {
            case .versions: return .versions([])
            case .days: return .days([:])
            case .plans: return .plans([:])
            default: XCTFail("Build 36 received an unknown request"); throw LANError.invalid
            }
        }
        XCTAssertTrue(result.developmentUnavailable)
        XCTAssertFalse(FileManager.default.fileExists(atPath: phone.managementFile.path))
    }

    @MainActor
    func testInterruptedMultipartThenLostReplyThenRetryWithoutDuplicates() async throws {
        let phone = try peer("phone"), mac = try peer("mac")
        let rows = (0..<510).map { ProjectPlan.Step(title: "\($0) " + String(repeating: "確認", count: 155)) }
        try DevArchive.commit(at: phone.managementFile, from: .init()) {
            $0.prepareStudy(library: .init())
            $0.personal?.plan.steps += rows
        }
        let outgoing = try PlanArchive.development(phone).snapshot
        XCTAssertGreaterThan(try JSONEncoder().encode(outgoing).count, LANChannel.frameLimit)
        do {
            _ = try await exchange(.development(outgoing), with: mac, cutRequest: 4)
            XCTFail("partial transfer")
        } catch LANError.disconnected {}
        XCTAssertEqual(try DevArchive.read(mac.managementFile), DevData())
        do {
            _ = try await exchange(.development(outgoing), with: mac, cutReply: 3)
            XCTFail("lost reply")
        } catch LANError.disconnected {}
        let saved = try DevArchive.read(mac.managementFile)
        XCTAssertEqual(saved.personal?.plan.steps.count, rows.count + 3)
        let result = try await LANSync.syncMemos(phone) { try await self.exchange($0, with: mac) }
        XCTAssertEqual(result, .init())
        XCTAssertEqual(try DevArchive.read(mac.managementFile), saved)
    }

    @MainActor
    func testConcurrentEditsKeepBothValuesWhileIndependentChangesAndNotificationsArrive() async throws {
        let mac = try peer("mac"), phone = try peer("phone")
        let todo = ProjectPlan.Step(title: "並行編集の起点")
        try DevArchive.commit(at: phone.managementFile, from: .init()) {
            $0.prepareStudy(library: .init())
            $0.personal?.plan.steps.append(todo)
        }
        _ = try await sync(phone, mac)
        let independent = ProjectPlan.Step(title: "独立した次の作業")
        for (store, title) in [(mac, "Macの改題"), (phone, "iPhoneの改題")] {
            let original = try DevArchive.read(store.managementFile)
            try DevArchive.commit(at: store.managementFile, from: original) { data in
                let index = try XCTUnwrap(data.personal?.plan.steps.firstIndex { $0.id == todo.id })
                data.personal?.plan.steps[index].title = title
                if store === mac { data.personal?.plan.steps.append(independent) }
                else { data.learning = [LearningPlan.units[1].draft()] }
            }
        }
        let macEvent = expectation(description: "Mac updated")
        let phoneEvent = expectation(description: "iPhone updated")
        let observer = NotificationCenter.default.addObserver(forName: DevArchive.changed, object: nil, queue: nil) { notice in
            guard let url = notice.object as? URL, let data = try? DevArchive.read(url) else { return }
            if url == mac.managementFile, data.learning?.count == 1 { macEvent.fulfill() }
            if url == phone.managementFile, data.personal?.plan.steps.contains(independent) == true { phoneEvent.fulfill() }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let result = try await sync(phone, mac)
        XCTAssertGreaterThan(result.developmentConflicts, 0)
        await fulfillment(of: [macEvent, phoneEvent], timeout: 1)
        for (store, title) in [(mac, "Macの改題"), (phone, "iPhoneの改題")] {
            let data = try DevArchive.read(store.managementFile)
            XCTAssertEqual(data.personal?.plan.steps.first { $0.id == todo.id }?.title, title)
        }
    }

    @MainActor
    func testProjectAndItsMetadataCommitTogetherAndRecoveryGuardsBlockLateReply() async throws {
        let phone = try peer("phone"), mac = try peer("mac")
        let step = ProjectPlan.Step(title: "テストの追加")
        let item = ProjectPlan(name: "架空の案件", steps: [step])
        let plans = ProjectLibrary(plans: [item])
        let bytes = try JSONEncoder().encode(plans)
        UserDefaults.standard.set(bytes, forKey: try XCTUnwrap(phone.projectKey))
        try DevArchive.commit(at: phone.managementFile, from: .init()) {
            $0.info[item.identity] = [step.id: TaskInfo(activity: .practice, scheduledDay: "2026-12-28",
                                                       detail: "PRIVATE-DETAIL", delegated: true)]
            $0.cases[item.identity] = CaseDetails(activity: .practice, decision: "PRIVATE-DECISION")
        }
        let result = try await sync(phone, mac)
        XCTAssertEqual(result.plansSent, 1)
        XCTAssertEqual(result.developmentConflicts, 0)
        let received = try DevArchive.read(mac.managementFile)
        XCTAssertEqual(try JSONDecoder().decode(ProjectLibrary.self, from: received.recoverPlans(Data())), plans)
        XCTAssertEqual(received.info[item.identity]?[step.id]?.delegated, true)
        XCTAssertEqual(received.info[item.identity]?[step.id]?.scheduledDay, "2026-12-28")
        XCTAssertNil(received.info[item.identity]?[step.id]?.detail)
        XCTAssertEqual(received.cases[item.identity]?.activity, .practice)
        XCTAssertNotEqual(received.cases[item.identity]?.decision, "PRIVATE-DECISION")
        let echo = try PlanArchive.development(phone).snapshot
        let directory = mac.managementFile.deletingLastPathComponent().appendingPathComponent("scope-management-backups-v1")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("pending".utf8).write(to: directory.appendingPathComponent("pending"))
        XCTAssertThrowsError(try PlanArchive.development(mac, receiving: echo))
        XCTAssertEqual(try DevArchive.read(mac.managementFile), received)
    }
}

extension DevWireTests {
    func testTwoIndependentFirstEntriesForSameUnitDoNotChooseWinnerByUUID() throws {
        var mac = LearningPlan.units[0].draft(), phone = LearningPlan.units[0].draft()
        mac.attendance = .attended
        phone.attendance = .notStarted
        var left = DevData(learning: [mac]), right = DevData(learning: [phone])
        let library = ProjectLibrary()
        let a = try left.syncSnapshot(library: library), b = try right.syncSnapshot(library: library)
        XCTAssertGreaterThan(try left.mergeSync(b, library: library), 0)
        XCTAssertGreaterThan(try right.mergeSync(a, library: library), 0)
        XCTAssertEqual(left.learning, [mac])
        XCTAssertEqual(right.learning, [phone])
    }

    func testFreshPhoneDoesNotReissueInitialTheoryOverAdvancedStudy() throws {
        var u = LearningPlan.units[1].draft()
        u.attendance = .attended
        var mac = DevData(learning: [u]), phone = DevData()
        let library = ProjectLibrary()
        mac.prepareStudy(library: library)
        phone.prepareStudy(library: library)
        XCTAssertNil(mac.personal?.currentWork(.theory))
        let initial = try phone.syncSnapshot(library: library)
        _ = try mac.mergeSync(initial, library: library)
        XCTAssertNil(mac.personal?.currentWork(.theory))
        let updated = try mac.syncSnapshot(library: library)
        _ = try phone.mergeSync(updated, library: library)
        XCTAssertNil(phone.personal?.currentWork(.theory))
        XCTAssertEqual(phone.learning?.first?.id, u.id)
    }
}

extension DevWireTests {
    func testForeignAddDoesNotRevertLocalMoveOrCopyLegacyRoutines() throws {
        var left = PersonalTasks(), right = PersonalTasks()
        left.installRoutines()
        right.installRoutines()
        let old = left.plan.steps
        let a = ProjectPlan.Step(title: "A"), b = ProjectPlan.Step(title: "B"), c = ProjectPlan.Step(title: "C")
        left.plan.steps += [a,b]
        let library = ProjectLibrary()
        var mac = DevData(personal:left), phone = DevData(personal:right)
        mac.prepareStudy(library:library)
        phone.prepareStudy(library:library)
        let outbound = try mac.syncSnapshot(library:library)
        XCTAssertFalse(String(decoding:try JSONEncoder().encode(outbound),as:UTF8.self).contains(old[0].id.uuidString))
        try phone.mergeSync(outbound,library:library)
        mac.personal?.plan.move(b.id,by:-1)
        phone.personal?.plan.steps.append(c)
        try mac.mergeSync(phone.syncSnapshot(library:library),library:library)
        let items = try XCTUnwrap(mac.personal?.plan.steps)
        XCTAssertEqual(items.filter { $0.repeatsDaily == true },old)
        XCTAssertEqual(items.filter { [a.id,b.id,c.id].contains($0.id) },[b,a,c])
    }

    func testChangingUnitVersusNewChildHoldsBothHistoriesAndAllowsRetry() throws {
        let root = LearningPlan.units[0].draft(), library = ProjectLibrary()
        var a = DevData(learning:[root]), b = DevData()
        try b.mergeSync(a.syncSnapshot(library:library),library:library)
        var moved = root
        moved.selectUnit("U02")
        try a.changeLearning(.edit(root,moved))
        var child = try XCTUnwrap(b.learning?.first).revision()
        child.attendance = .attended
        try b.addLearning(child)
        let priorA = a.learning, priorB = b.learning
        for _ in 0..<2 {
            let sender = try b.syncSnapshot(library:library)
            XCTAssertGreaterThan(try a.mergeSync(sender,library:library),0)
            XCTAssertEqual(a.learning,priorA)
            XCTAssertGreaterThan(try b.mergeSync(a.syncSnapshot(library:library),library:library),0)
            XCTAssertEqual(b.learning,priorB)
        }
    }

    func testPriorProjectAssignmentSuppressesOnlyUntouchedDefaultsInBothDirections() throws {
        let step = ProjectPlan.Step(title: "U02の練習")
        let project = ProjectPlan(name: "演習",steps:[step])
        let lib = ProjectLibrary(plans:[project])
        for reverse in [true,false] {
            var a = DevData(info:[project.identity:[step.id:TaskInfo(activity:.theory,theme:"U02",handoff:"課題")]])
            var b = DevData()
            a.prepareStudy(library:lib)
            b.prepareStudy(library:lib)
            XCTAssertNil(a.personal?.currentWork(.theory))
            if reverse { try b.mergeSync(a.syncSnapshot(library:lib),library:lib) }
            try a.mergeSync(b.syncSnapshot(library:lib),library:lib)
            try b.mergeSync(a.syncSnapshot(library:lib),library:lib)
            for d in [a,b] {
                XCTAssertNil(d.personal?.currentWork(.theory))
                XCTAssertEqual(d.info[project.identity]?[step.id]?.stage,.theory)
            }
        }
    }
}

extension DevWireTests {
    func testPrivateParentStaysLocalAndRemoteEditsKeepItsLinkAndEffectiveFields() throws {
        let library = ProjectLibrary()
        var source = LearningEntry(theme:"PRIVATE-PARENT")
        source.attendance = .attended
        var child = source.revision()
        child.selectUnit("U01")
        var a = DevData(learning:[source]), b = DevData()
        try a.addLearning(child)
        let first = try a.syncSnapshot(library:library)
        let text = String(decoding:try JSONEncoder().encode(first),as:UTF8.self)
        XCTAssertFalse(text.contains(source.id.uuidString))
        XCTAssertFalse(text.contains("PRIVATE"))
        try b.mergeSync(first,library:library)
        let before = try XCTUnwrap(b.learning?.first)
        var reviewed = before
        reviewed.review = .planned
        reviewed.reviewDay = "2026-12-29"
        try b.changeLearning(.edit(before,reviewed))
        try a.mergeSync(b.syncSnapshot(library:library),library:library)
        XCTAssertEqual(a.learning?.last?.revises,source.id)
        XCTAssertEqual(a.learning?.last?.review,.planned)
        XCTAssertTrue(a.learning?.last?.inherited?.contains(.attendance) == true)
        try a.changeLearning(.delete(source))
        try b.mergeSync(a.syncSnapshot(library:library),library:library)
        XCTAssertEqual(LearningEntry.latest(in:b.learning ?? []).first?.attendance,.unknown)
        XCTAssertEqual(b.learning?.first?.review,.planned)
        XCTAssertEqual(b.learning?.count,1)
        XCTAssertNil(b.learning?.first?.revises)
    }
}

extension DevWireTests {
    @MainActor
    func testPlanRemovalCannotDiscardUnsentTaskEditsOrHideAnUnrelatedTodo() async throws {
        for reverse in [false,true] {
            let mac = try peer("mac"), phone = try peer("phone")
            let step = ProjectPlan.Step(title:"予定の見直し")
            var project = ProjectPlan(name:reverse ? "見直し2" : "見直し1",steps:[step])
            let lib = ProjectLibrary(plans:[project])
            for store in [mac,phone] {
                let key = try XCTUnwrap(store.projectKey)
                let bytes = try JSONEncoder().encode(lib)
                UserDefaults.standard.set(bytes,forKey:key)
                try DevArchive.commit(at:store.managementFile,from:DevArchive.read(store.managementFile)) { d in
                    d = DevData()
                    d.prepareStudy(library:lib)
                    d.planCheckpoint = bytes
                }
            }
            try DevArchive.commit(at:mac.managementFile,from:DevArchive.read(mac.managementFile)) {
                $0.info[project.identity] = [step.id:TaskInfo(scheduledDay:"2026-12-27")]
            }
            _ = try await sync(mac,phone)
            var removed = lib
            project.steps.removeAll()
            try removed.save(project,replacing:project.id,launch:false,records:[])
            UserDefaults.standard.set(try JSONEncoder().encode(removed),forKey:try XCTUnwrap(mac.projectKey))
            let unrelated = ProjectPlan.Step(title:"別の単発")
            try DevArchive.commit(at:phone.managementFile,from:DevArchive.read(phone.managementFile)) {
                $0.info[project.identity]?[step.id]?.scheduledDay = "2026-12-29"
                $0.personal?.plan.steps.append(unrelated)
            }
            for _ in 0..<2 {
                let result = try await sync(reverse ? phone : mac, reverse ? mac : phone)
                XCTAssertFalse(result.planConflicts.isEmpty)
                XCTAssertEqual(try PlanArchive.read(phone.projectKey).plans.first?.steps,[step])
                XCTAssertEqual(try PlanArchive.read(mac.projectKey).plans.first?.steps,[])
                XCTAssertEqual(try DevArchive.read(phone.managementFile).info[project.identity]?[step.id]?.scheduledDay,"2026-12-29")
                XCTAssertTrue(try DevArchive.read(mac.managementFile).personal?.plan.steps.contains(unrelated) == true)
            }
        }
    }
}

extension DevWireTests {
    func testDeletingParentWhileOtherSideAddsHistoryDoesNotEraseCredit() throws {
        var root = LearningPlan.units[0].draft()
        root.attendance = .attended
        let lib = ProjectLibrary()
        var a = DevData(learning:[root]), b = DevData()
        try b.mergeSync(a.syncSnapshot(library:lib),library:lib)
        try a.changeLearning(.delete(root))
        var child = try XCTUnwrap(b.learning?.first).revision()
        child.review = .planned
        try b.addLearning(child)
        let beforeA = a.learning, beforeB = b.learning
        let left = try a.syncSnapshot(library:lib), right = try b.syncSnapshot(library:lib)
        XCTAssertGreaterThan(try a.mergeSync(right,library:lib),0)
        XCTAssertGreaterThan(try b.mergeSync(left,library:lib),0)
        XCTAssertEqual(a.learning,beforeA)
        XCTAssertEqual(b.learning,beforeB)
        XCTAssertEqual(LearningEntry.latest(in:b.learning ?? []).first?.attendance,.attended)
    }
}

extension DevWireTests {
    func testObservedRestoreOrUnitCorrectionWithNewChildIsNotConcurrent() throws {
        for restore in [true,false] {
            let parent = LearningPlan.units[0].draft(), lib = ProjectLibrary()
            var left = DevData(learning:[parent]), right = DevData()
            try right.mergeSync(left.syncSnapshot(library:lib),library:lib)
            if restore {
                try left.changeLearning(.delete(parent))
                try right.mergeSync(left.syncSnapshot(library:lib),library:lib)
            }
            let old = try right.syncSnapshot(library:lib)
            if restore {
                try left.changeLearning(.restore(XCTUnwrap(left.deletedLearning?.first)))
            } else {
                var moved = parent
                moved.selectUnit("U02")
                try left.changeLearning(.edit(parent,moved))
            }
            var child = try XCTUnwrap(left.learning?.first).revision()
            child.attendance = .attended
            try left.addLearning(child)
            let updated = try left.syncSnapshot(library:lib)
            XCTAssertEqual(try right.mergeSync(updated,library:lib),0)
            XCTAssertEqual(try right.mergeSync(old,library:lib),0)
            XCTAssertEqual(try left.mergeSync(old,library:lib),0)
            XCTAssertEqual(right.learning?.map(\.id),[parent.id,child.id])
            XCTAssertEqual(right.learning?.map(\.unitID),[child.unitID,child.unitID])
            XCTAssertNil(right.learning?.first?.deletedAt)
        }
    }
}

extension DevWireTests {
    @MainActor
    func testLostMetadataReplyProtectsTaskUntilThePeerActuallyReceivesIt() async throws {
        let mac = try peer("mac"), phone = try peer("phone")
        let step = ProjectPlan.Step(title:"予定の確認")
        var project = ProjectPlan(name:"合成案件",steps:[step])
        var lib = ProjectLibrary(plans:[project])
        let phoneKey = try XCTUnwrap(phone.projectKey)
        UserDefaults.standard.set(try JSONEncoder().encode(lib),forKey:phoneKey)
        _ = try await sync(phone,mac)
        try DevArchive.commit(at:mac.managementFile,from:DevArchive.read(mac.managementFile)) {
            $0.info[project.identity] = [step.id:TaskInfo(scheduledDay:"2026-12-30")]
        }
        let message = try PlanArchive.development(phone).snapshot
        do {
            _ = try await exchange(.development(message),with:mac,cutReply:2)
            XCTFail("expected lost reply")
        } catch LANError.disconnected {}
        project.steps.removeAll()
        try lib.save(project,replacing:project.id,launch:false,records:[])
        let removal = try XCTUnwrap(lib.plans.first)
        XCTAssertThrowsError(try PlanArchive.accept(removal,key:mac.projectKey,file:mac.managementFile))
        // Reconnect and actually save the outstanding change first.
        _ = try await sync(phone,mac)
        XCTAssertEqual(try DevArchive.read(phone.managementFile).info[project.identity]?[step.id]?.scheduledDay,"2026-12-30")
        UserDefaults.standard.set(try JSONEncoder().encode(lib),forKey:phoneKey)
        let result = try await sync(phone,mac)
        XCTAssertTrue(result.planConflicts.isEmpty)
        XCTAssertEqual(try PlanArchive.read(mac.projectKey).plans.first?.steps,[])
    }
}

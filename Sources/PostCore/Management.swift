import Foundation
import CryptoKit

struct LocalTools: Codable {
    struct Template: Identifiable, Codable {
        var id = UUID()
        var name: String
        var body: String
    }
    var templates: [Template] = []
    var order: [String] = []
    var taskOrder: [String]?
    var pairs: [[UUID]] = []
    var recentProject: String?
    var recentDay: String?
    var completedActions: Set<String>?
}

// A backup never contains posts, day files, attachments or authentication.
// Preferences are captured as raw bytes, including the distinction between absent and empty.
struct ManagementSnapshot: Codable, Equatable {
    var plans: Data?
    var tools: Data?
    var proof: Data?
    var archive: Data?

    func read() throws -> ManagedValues {
        let decoder = JSONDecoder()
        let dev = try archive.map { try decoder.decode(DevData.self, from:$0) } ?? DevData()
        guard dev.version == 1 else { throw DevArchive.Issue.unknownVersion }
        let bytes = try dev.recoverPlans(plans ?? Data())
        let library = bytes.isEmpty ? ProjectLibrary() : try decoder.decode(ProjectLibrary.self, from:bytes)
        guard Set(library.plans.map(\.identity)).count == library.plans.count,
              library.plans.allSatisfy({ plan in
                  !plan.id.isEmpty && plan.managementGeneration == library.managementGeneration &&
                  Set(plan.steps.map(\.id)).count == plan.steps.count
              }) else { throw ManagementStore.Issue.corrupt }
        let local = tools.flatMap { $0.isEmpty ? nil : $0 } ?? dev.toolsCheckpoint
        return ManagedValues(library:library, dev:dev,
            tools:try local.map { try decoder.decode(LocalTools.self,from:$0) } ?? LocalTools(),
            proof:try proof.flatMap { $0.isEmpty ? nil : $0 }.map { try decoder.decode(SyncProof.self,from:$0) } ?? SyncProof())
    }
}

struct ManagedValues {
    var library: ProjectLibrary
    var dev: DevData
    var tools: LocalTools
    var proof: SyncProof

    static let seeds: [(name:String, activity:DevActivity, next:String?)] = [
        ("TS 体系学習 with Codex", .theory, "U01 誰が型を調べ、誰が実行するか（第1回）"),
        ("体系開発実践学習01 | ToDo", .practice, "TypeScript版01-ToDoの現在地と次の実装をCodexで確認し、次の一手を決定"),
        ("Agentic Coding", .agentic, nil)
    ]

    private mutating func cleanOrder(_ keys:Set<String>) {
        tools.order.removeAll { keys.contains($0) }
        tools.taskOrder?.removeAll { keys.contains($0) }
        if let recent = tools.recentProject, keys.contains(recent) {
            tools.recentProject = nil
            tools.recentDay = nil
        }
        for key in keys {
            proof.versions.removeValue(forKey:SyncProof.plan(key))
            proof.conflicts.remove(SyncProof.plan(key))
        }
    }

    mutating func remove(_ id:String) throws {
        guard !id.isEmpty, library.resolve(id) == id, library.includesHistory(id) else { throw DevArchive.Issue.stale }
        let prior = library.plan(id) ?? ProjectPlan(name:id)
        if let active = dev.activeTodo, prior.steps.contains(where:{ prior.identity + "/" + $0.id.uuidString == active }) {
            dev.activeTodo = nil
        }
        library.remove(id)
        dev.retire(prior)
        cleanOrder(prior.keys)
    }

    private mutating func updateGeneration(after previous:Int?, restoring:Bool = false) throws {
        let last = max(0,previous ?? 0,library.lastResetGeneration ?? 0,library.managementGeneration ?? 0)
        guard last < Int.max else { throw ManagementStore.Issue.corrupt }
        // A full restore creates an isolated local branch. It must never be
        // mistaken for the next coordinated reset on the paired device.
        let generation = restoring ? Int.random(in: Int.min/2 ... -1) : last + 1
        library.lastResetGeneration = restoring ? last : generation
        library.managementGeneration = generation
        for i in library.plans.indices {
            library.plans[i].managementGeneration = generation
            library.plans[i].ancestry = nil
        }
        proof.versions = proof.versions.filter { !$0.key.hasPrefix("p.") }
        proof.conflicts = Set(proof.conflicts.filter { !$0.hasPrefix("p.") })
    }

    mutating func reset() throws {
        let previous = library.lastResetGeneration ?? library.managementGeneration
        // Keep confirmed report originals as read-only history. Detach them from the new plans.
        var reports = dev.reports
        if var history = reports {
            for i in history.indices {
                if let key = history[i].project {
                    history[i].previousProject = library.plans.first(where:{ $0.identity == key })?.name ?? key
                    history[i].project = nil
                }
            }
            reports = history
        }
        library = ProjectLibrary()
        tools.order = []
        tools.taskOrder = nil
        tools.recentProject = nil
        tools.recentDay = nil
        dev = DevData()
        dev.reports = reports
        dev.prepareStudy(library:library)
        for seed in Self.seeds {
            let plan = ProjectPlan(name:seed.name)
            library.plans.append(plan)
            dev.cases[plan.identity] = CaseDetails(activity:seed.activity, proposedNext:nil)
        }
        try updateGeneration(after:previous)
    }

    mutating func restore(_ before:ManagedValues, project id:String?) throws {
        if let id {
            let saved = before.library.plan(id)
            let keys = saved?.keys ?? [id]
            guard before.library.managementGeneration == library.managementGeneration,
                  library.removed?.contains(id) == true,
                  !library.plans.contains(where:{ !$0.keys.isDisjoint(with:keys) }) else {
                throw ManagementStore.Issue.overlap
            }
            library.removed?.removeAll { keys.contains($0) }
            if var saved {
                saved.incarnation = UUID()
                saved.ancestry = nil
                library.plans.insert(saved,at:min(before.library.plans.firstIndex(where:{ $0.id == id }) ?? 0,library.plans.count))
                if before.library.launchID == id && library.launchID == nil { library.launchID = id }
            }
            let identity = saved?.identity ?? id
            dev.info[identity] = before.dev.info[identity]
            dev.cases[identity] = before.dev.cases[identity]
            if let history = before.dev.caseHistory?[identity] {
                if dev.caseHistory == nil { dev.caseHistory = [:] }
                dev.caseHistory?[identity] = history
            }
            let associated = (before.dev.reports ?? []).filter { $0.project == identity }
            if var current = dev.reports {
                for i in current.indices where current[i].project == nil {
                    if let match = associated.first(where: { $0.id == current[i].id }) { current[i] = match }
                }
                dev.reports = current
            }
            cleanOrder(keys)
            func inserting(_ prior:[String], in order:[String]) -> [String] {
                var next = order
                for (index,k) in prior.enumerated() where keys.contains(k) {
                    next.insert(k,at:min(index,next.count))
                }
                return next
            }
            tools.order = inserting(before.tools.order,in:tools.order)
            if let prior = before.tools.taskOrder { tools.taskOrder = inserting(prior,in:tools.taskOrder ?? []) }
        } else {
            let previous = library.lastResetGeneration ?? library.managementGeneration
            let currentReports = dev.reports ?? []
            library = before.library
            dev = before.dev
            // Never discard a report entered after a reset. Keep it detached from restored projects.
            for var report in currentReports where !(dev.reports ?? []).contains(where: { $0.id == report.id }) {
                report.previousProject = report.previousProject ?? report.project
                report.project = nil
                if dev.reports == nil { dev.reports = [] }
                dev.reports?.append(report)
            }
            tools.order = before.tools.order
            tools.taskOrder = before.tools.taskOrder
            tools.recentProject = before.tools.recentProject
            tools.recentDay = before.tools.recentDay
            try updateGeneration(after:previous,restoring:true)
        }
    }

    mutating func encoded() throws -> ManagementSnapshot {
        let stamp = UUID()
        library.managementStamp = stamp
        dev.managementStamp = stamp
        let encoder = JSONEncoder()
        let plans = try encoder.encode(library)
        let local = try encoder.encode(tools)
        dev.planCheckpoint = plans
        dev.toolsCheckpoint = local
        return ManagementSnapshot(plans:plans,tools:local,proof:try encoder.encode(proof),archive:try encoder.encode(dev))
    }
}

struct ManagementStore {
    static let planKey = "Scope.projectLibrary.v1"
    static let toolsKey = "Scope.tools.v1"
    static let proofKey = planKey + ".proof"
    let file: URL
    var defaults: UserDefaults = .standard

    struct Record: Identifiable, Codable, Equatable {
        let id: UUID
        let date: Date
        let operation: String
        let project: String?
        let title: String?
        let planCount: Int
        let taskCount: Int
    }
    enum Operation {
        case delete(String), reset, restore(Record)
    }
    enum Issue: LocalizedError {
        case corrupt, overlap, pending
        var errorDescription: String? {
            switch self {
            case .corrupt: return "保全先または管理データを確認できません。元の記録を保持します。"
            case .overlap: return "同名の案件があるか、初期化の世代が違います。上書きは行いません。"
            case .pending: return "前の保存処理を確認できません。同期せずにScopeを再起動してください。"
            }
        }
    }

    private struct Backup: Codable {
        let version: Int
        let record: Record
        let before: ManagementSnapshot
    }
    private struct Envelope: Codable {
        let body: Data
        let digest: Data
    }
    private var directory:URL { file.deletingLastPathComponent().appendingPathComponent("scope-management-backups-v1",isDirectory:true) }
    private var pending:URL { directory.appendingPathComponent("pending") }
    private func url(_ id:UUID) -> URL { directory.appendingPathComponent(id.uuidString + ".backup") }
    private var fs:FileManager { .default }

    private func exists(_ url:URL, folder:Bool = false) throws -> Bool {
        do {
            let type = try fs.attributesOfItem(atPath:url.path)[.type] as? FileAttributeType
            guard type == (folder ? .typeDirectory : .typeRegular) else { throw Issue.corrupt }
            return true
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return false
        }
    }
    private func write(_ bytes:Data, to url:URL) throws {
        var options:Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try bytes.write(to:url,options:options)
        try fs.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
        guard try Data(contentsOf:url) == bytes else { throw Issue.corrupt }
    }

    // Called under DevArchive.lock for each sync request, including those
    // accepted by an already running listener. Only startup can replay a backup.
    func syncLibrary(_ bytes:Data) throws -> ProjectLibrary {
        do {
            if try exists(directory,folder:true), try exists(pending) { throw Issue.pending }
            let archive = try exists(file) ? Data(contentsOf:file) : nil
            let state = try ManagementSnapshot(plans:bytes,archive:archive).read()
            // A missing preferences value is not an empty library. Wait for
            // the workspace to restore and validate its checkpoint first.
            guard !bytes.isEmpty || state.dev.planCheckpoint?.isEmpty != false else { throw Issue.pending }
            return state.library
        } catch { throw Issue.pending }
    }

    func snapshot() throws -> ManagementSnapshot {
        func get(_ key:String) throws -> Data? {
            guard let value = defaults.object(forKey:key) else { return nil }
            guard let bytes = value as? Data else { throw Issue.corrupt }
            return bytes
        }
        let archive = try exists(file) ? Data(contentsOf:file) : nil
        let image = try ManagementSnapshot(plans:get(Self.planKey),tools:get(Self.toolsKey),proof:get(Self.proofKey),archive:archive)
        _ = try image.read()
        return image
    }

    private func load(_ id:UUID) throws -> Backup {
        guard try exists(directory,folder:true), try exists(url(id)) else { throw Issue.corrupt }
        let envelope = try JSONDecoder().decode(Envelope.self,from:Data(contentsOf:url(id)))
        guard Data(SHA256.hash(data:envelope.body)) == envelope.digest else { throw Issue.corrupt }
        let copy = try JSONDecoder().decode(Backup.self,from:envelope.body)
        guard copy.version == 1, copy.record.id == id else { throw Issue.corrupt }
        _ = try copy.before.read()
        return copy
    }

    func backups() throws -> [Record] {
        guard try exists(directory,folder:true) else { return [] }
        let paths = try fs.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil)
        return try paths.filter { $0.pathExtension == "backup" }.map { path in
            guard let id = UUID(uuidString:path.deletingPathExtension().lastPathComponent) else { throw Issue.corrupt }
            return try load(id).record
        }.sorted { $0.date > $1.date }
    }

    private func writeState(_ image:ManagementSnapshot) throws {
        if let bytes = image.archive { try write(bytes,to:file) }
        else if try exists(file) { try fs.removeItem(at:file) }
        for (key,bytes) in [(Self.planKey,image.plans),(Self.toolsKey,image.tools),(Self.proofKey,image.proof)] {
            if let bytes { defaults.set(bytes,forKey:key) } else { defaults.removeObject(forKey:key) }
        }
        guard try snapshot() == image else { throw Issue.corrupt }
    }

    // The pending marker is removed only after all destinations have been read back.
    func recoverIfInterrupted() throws {
        DevArchive.lock.lock()
        defer { DevArchive.lock.unlock() }
        guard try exists(directory,folder:true), try exists(pending) else { return }
        let id = try JSONDecoder().decode(UUID.self,from:Data(contentsOf:pending))
        let backup = try load(id)
        try writeState(backup.before)
        try fs.removeItem(at:pending)
    }

    @discardableResult
    func apply(_ action:Operation, expected:ManagementSnapshot) throws -> ManagementSnapshot {
        DevArchive.lock.lock()
        defer { DevArchive.lock.unlock() }
        guard try snapshot() == expected else { throw DevArchive.Issue.stale }
        if try !exists(directory,folder:true) {
            try fs.createDirectory(at:directory,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        }
        guard try !exists(pending) else { throw Issue.pending }
        var values = try expected.read()
        let original = values.library
        let total = original.plans.reduce(0) { $0 + $1.steps.count } + (values.dev.personal?.plan.steps.count ?? 0)
        let label:String
        var id:String?
        switch action {
        case .delete(let key):
            id = key
            label = "案件の削除前"
            try values.remove(key)
        case .reset:
            label = "管理データの初期化前"
            try values.reset()
        case .restore(let record):
            let saved = try load(record.id)
            guard saved.record == record else { throw Issue.corrupt }
            label = "復元の直前"
            try values.restore(saved.before.read(),project:record.project)
        }
        let next = try values.encoded()
        _ = try next.read()
        let record = Record(id:UUID(),date:Date(),operation:label,project:id,
                            title:id.flatMap { original.plan($0)?.name ?? $0 },planCount:original.plans.count,taskCount:total)
        let body = try JSONEncoder().encode(Backup(version:1,record:record,before:expected))
        let envelope = Envelope(body:body,digest:Data(SHA256.hash(data:body)))
        guard try !exists(url(record.id)) else { throw Issue.corrupt }
        try write(JSONEncoder().encode(envelope),to:url(record.id))
        let verified = try load(record.id)
        guard verified.record == record, verified.before == expected, try snapshot() == expected else { throw Issue.corrupt }
        try write(JSONEncoder().encode(record.id),to:pending)
        do {
            try writeState(next)
            try fs.removeItem(at:pending)
            return next
        } catch {
            do { try writeState(verified.before); try fs.removeItem(at:pending) }
            catch { throw Issue.pending }
            throw error
        }
    }
}

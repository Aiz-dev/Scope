import Foundation

struct CaseDetails: Equatable, Codable {
    var activity: DevActivity?
    var stage = ""
    var acceptance = ""
    var decision = ""
    var observatory = ""
    var proposedNext:String?
}

struct DevData: Equatable, Codable {
    var personal: PersonalTasks?
    var activeTodo: String?
    var managementStamp: UUID?
    var version = 1
    var info: [String:[UUID:TaskInfo]] = [:]
    var cases: [String:CaseDetails] = [:]
    var caseHistory: [String:[CaseDetails]]?
    var learning:[LearningEntry]?
    var reports:[ConfirmedReport]?
    // The lab cannot rely on a preferences daemon. Preserve the legacy keys and
    // restore only missing values, never replacing existing or unreadable bytes.
    var planCheckpoint:Data?
    var toolsCheckpoint:Data?
    // Absent in earlier archives. Never send the archive or its checkpoints.
    var syncHistory: DevSyncSnapshot?
    // Local only. Taking a snapshot is not proof that the peer saw our edit.
    var pendingTaskChanges: [String:Set<UUID>]?
    func recoverPlans(_ stored:Data) throws -> Data {
        let value = stored.isEmpty ? (planCheckpoint ?? Data()) : stored
        if !value.isEmpty {
            let library = try JSONDecoder().decode(ProjectLibrary.self,from:value)
            guard managementStamp == library.managementStamp else { throw DevArchive.Issue.stale }
        } else if managementStamp != nil {
            throw DevArchive.Issue.stale
        }
        return value
    }
    var activities: [String:DevActivity] { cases.compactMapValues(\.activity) }
}

// All callers use one local file. Callers on another window must present the same snapshot.
enum DevArchive {
    static let changed = Notification.Name("Scope.devArchive.changed")
    static let lock = NSLock()
    enum Issue: LocalizedError {
        case stale, unknownVersion, unavailable, delegated
        var errorDescription: String? {
            switch self {
            case .delegated: return "委任した作業を本人の完了として登録できません。"
            case .stale: return "別の画面で更新されました。開き直して確認してください。"
            case .unknownVersion: return "この版で読めない記録です。元のファイルは保持しました。"
            case .unavailable: return "端末の保存先を確認してください。"
            }
        }
    }
    static func read(_ url: URL) throws -> DevData {
        let data: Data
        do { data = try Data(contentsOf:url) }
        catch let e as CocoaError where e.code == .fileReadNoSuchFile { return DevData() }
        let value = try JSONDecoder().decode(DevData.self, from:data)
        guard value.version == 1 else { throw Issue.unknownVersion }
        return value
    }
    @discardableResult
    static func commit(at url: URL, from original: DevData, _ update: (inout DevData) throws -> Void) throws -> DevData {
        lock.lock()
        defer { lock.unlock() }
        guard try read(url) == original else { throw Issue.stale }
        var next = original
        try update(&next)
        guard next.version == 1 else { throw Issue.unknownVersion }
        if next != original { try JSONEncoder().encode(next).write(to:url,options:.atomic) }
        return next
    }
}

extension DevData {
    // Called inside the same stale-snapshot check for all plan editors.
    func validate(old:ProjectPlan?, new:ProjectPlan?, opened:String, today:String, library:ProjectLibrary? = nil) throws {
        guard opened == today else { throw DevArchive.Issue.stale }
        if let old, let new {
            try validateStudyChanges(from:old,to:new,in:library ?? .init(plans:[old]),on:today)
        }
        for step in new?.steps ?? [] where info[old?.identity ?? new?.identity ?? ""]?[step.id]?.delegated == true {
            let previous = old?.steps.first { $0.id == step.id }
            guard step.wasCompleted(on:today) == (previous?.wasCompleted(on:today) ?? false),
                  step.done == (previous?.done ?? false) else { throw DevArchive.Issue.delegated }
        }
    }
}

extension CaseDetails {
    enum Issue: LocalizedError {
        case invalidLink
        var errorDescription:String? { "Observatoryには利用者名やパスワードのない https の参照リンクを指定してください。" }
    }
    var reference:URL? {
        guard let parts = URLComponents(string:observatory),parts.scheme?.lowercased() == "https",
              parts.host?.isEmpty == false, parts.user == nil, parts.password == nil else { return nil }
        return parts.url
    }
}

extension DevData {
    mutating func updateCase(_ id:String, from original:CaseDetails?, to value:CaseDetails) throws {
        guard !id.isEmpty, cases[id] == original else { throw DevArchive.Issue.stale }
        guard value.observatory.isEmpty || value.reference != nil else { throw CaseDetails.Issue.invalidLink }
        guard value != original else { return }
        if let original {
            var all = caseHistory ?? [:]
            all[id,default:[]].append(original)
            caseHistory = all
        }
        cases[id] = value
    }
}

extension DevData {
    // Legacy rows remain editable in their own project before an activity is assigned.
    func unclassifiedNext(in plan:ProjectPlan,on day:String) -> ProjectPlan.Step? {
        let fields = info[plan.identity] ?? [:]
        return plan.steps.first { step in
            let extra = fields[step.id] ?? TaskInfo()
            return (extra.activity ?? cases[plan.identity]?.activity) == nil && !extra.delegated &&
                !plan.isComplete(step,on:day) && extra.includes(step,in:plan,on:day)
        }
    }
}

extension DevData {
    mutating func retire(_ plan:ProjectPlan) {
        cases.removeValue(forKey:plan.identity)
        caseHistory?.removeValue(forKey:plan.identity)
        info.removeValue(forKey:plan.identity)
        guard var history = reports else { return }
        for index in history.indices where history[index].project == plan.identity {
            history[index].previousProject = plan.name
            history[index].project = nil
        }
        reports = history
    }
    struct NextWork {
        var step:ProjectPlan.Step?
        var logged:String?
        var proposal:String?
        var title:String? { step?.title ?? logged ?? proposal }
        var fromLog:Bool { logged != nil }
    }
    func nextWork(_ item:ProjectOverview,day:String,done:Set<String>,details:Bool) -> NextWork {
        if let plan = item.plan {
            let match = Today.items(day:day,queue:[item],info:[:],activities:activities,scoped:info).first { !$0.done }
            if let match, let step = plan.steps.first(where:{ $0.id == match.id }) { return NextWork(step:step) }
            if details {
                let fields = info[plan.identity] ?? [:]
                if let step = plan.steps.first(where:{ step in
                    let extra = fields[step.id] ?? TaskInfo()
                    return !extra.delegated && !plan.isComplete(step,on:day) && extra.includes(step,in:plan,on:day)
                }) { return NextWork(step:step) }
            }
        }
        if let pending = item.pendingEntry(done) { return NextWork(logged:pending.item.next) }
        return NextWork(proposal:item.plan.flatMap { cases[$0.identity]?.proposedNext })
    }
}


enum LearningChange {
    case edit(LearningEntry, LearningEntry)
    case delete(LearningEntry)
    case restore(LearningEntry)
}

extension DevData {
    var deletedLearning: [LearningEntry]? {
        learning?.filter { $0.deletedAt != nil }.reversed()
    }

    // A single archive transaction changes one row. Only ancestry metadata
    // on later revisions changes. The source report and its link never move.
    mutating func changeLearning(_ operation: LearningChange) throws {
        var rows = learning ?? []
        let original: LearningEntry
        switch operation {
        case .edit(let row, _), .delete(let row), .restore(let row): original = row
        }
        guard Set(rows.map(\.id)).count == rows.count,
              let index = rows.firstIndex(where: { $0.id == original.id }) else { throw DevArchive.Issue.stale }
        let stored = rows[index]
        let visible = LearningEntry.histories(in:rows).joined().first { $0.id == original.id }
        // Build 33 saved the selections and their record IDs, but no field
        // ownership. Recover it before a correction changes the comparison.
        let linked = Dictionary(grouping:reports ?? [],by:\.learningID)
        switch operation {
        case .restore:
            guard stored == original, stored.deletedAt != nil else { throw DevArchive.Issue.stale }
            rows[index].deletedAt = nil
        case .delete:
            guard visible == original else { throw DevArchive.Issue.stale }
            rows[index].deletedAt = Date()
        case .edit(_, var updated):
            guard original == visible, updated.id == original.id, updated.revises == original.revises,
                  updated.deletedAt == nil else { throw DevArchive.Issue.stale }
            if updated.unitID != original.unitID,
               original.revises != nil || rows.contains(where:{ $0.revises == original.id }) {
                throw LearningEntry.Issue.unit
            }
            try updated.validate()
            if let unit = updated.unit { updated.chapter = unit.chapter }
            if let parent = stored.revises.flatMap({ id in rows.first { $0.id == id } }) {
                updated.inherited = stored.recordingInheritance(from:parent,selected:linked[stored.id]?.first?.selected ?? []).inherited
                updated = updated.resolving(original:parent,current:stored,overriding:original)
            } else { updated.inherited = nil }
            rows[index] = updated
        }
        let stamp = UUID()
        rows[index].editStamp = stamp
        var affected = [original.id:stored]
        for i in rows.indices where i > index {
            guard let parentID = rows[i].revises, let parent = affected[parentID] else { continue }
            let row = rows[i]
            affected[row.id] = row
            rows[i] = row.recordingInheritance(from:parent,selected:linked[row.id]?.first?.selected ?? [])
            if rows[i].deletedAt == nil { rows[i].editStamp = stamp }
        }
        learning = rows
    }
}

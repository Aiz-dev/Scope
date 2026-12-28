import Foundation

// Only these projections travel over the LAN. The archive, report, authoring
// fields, preferences and plan checkpoint are deliberately not part of this type.
struct DevSyncSnapshot: Codable, Equatable {
    fileprivate var schema = 1
    var managementGeneration: Int?
    fileprivate var lessons: [UUID: Revision<Lesson>] = [:]
    fileprivate var personal: [UUID: Revision<Job>] = [:]
    fileprivate var projects: [String: ProjectFields] = [:]

    var count: Int {
        lessons.count + personal.count + projects.values.reduce(0) { $0 + $1.count }
    }

    // Acknowledging the same content or a common ancestor isn't a user change.
    func changes(from previous: Self) -> Int {
        var total = changes(in:lessons, from:previous.lessons) + changes(in:personal, from:previous.personal)
        for (key, fields) in projects {
            guard let old = previous.projects[key], old.incarnation == fields.incarnation else {
                total += fields.count
                continue
            }
            if let current = fields.activity, current.value != old.activity?.value { total += 1 }
            total += changes(in:fields.tasks,from:old.tasks)
        }
        return total
    }

    private func changes<T>(in rows:[UUID:Revision<T>], from old:[UUID:Revision<T>]) -> Int {
        rows.filter { id, row in old[id] == nil || old[id]?.value != row.value }.count
    }
}

// Each observed change gets a distinct ID, including undo and restoration.
// A superset of observed edits is newer. Incomparable edits never use the clock
// to choose a winner. A nil value records an explicit removal, not an omission.
private struct Revision<T: Codable & Equatable>: Codable, Equatable {
    var value: T?
    var edits: Set<UUID>
    var order: Int

    static func capture(_ value:T?, over old:Self?, order:Int = 0, pristine:Bool = false) -> Self? {
        if old?.value == value { return old }
        var edits = old?.edits ?? []
        if old != nil || !pristine { edits.insert(UUID()) }
        return Self(value:value,edits:edits,order:old?.order ?? order)
    }

    // Return true only when the caller should materialize a new value.
    func receive(into local:inout Self?, conflicts:inout Int) -> Bool {
        if var old = local {
            if old.value == value {
                old.edits.formUnion(edits)
                old.order = min(order, old.order)
                local = old
                return false
            }
            if old.edits.isStrictSuperset(of:edits) { return false }
            guard edits.isStrictSuperset(of:old.edits) else {
                conflicts += 1
                return false
            }
        }
        local = self
        return true
    }
}

private struct Assessment: Codable, Equatable {
    let level: LearningEntry.Level
    let result: LearningEntry.Result?
    let personal: Bool

    init(_ evidence:LearningEntry.Evidence) {
        level = evidence.level
        result = evidence.result
        personal = evidence.personal
    }

    func apply(to evidence:inout LearningEntry.Evidence) throws {
        guard personal == (level == .independent) else { throw StoreError.invalidTransition }
        evidence.receive(level:level,result:result,personal:personal)
    }
}

private struct Lesson: Codable, Equatable {
    private static let privateFields: Set<LearningEntry.Field> = [.next, .practice, .material]
    let unitID: String
    let revises: UUID?
    let inherited: Set<LearningEntry.Field>?
    var deletedAt: Date?
    let attendance: LearningEntry.Attendance
    let state: LearningEntry.State?
    let review: LearningEntry.Review
    let studiedDay: String
    let reviewDay: String
    let attainedDay: String?
    let understanding, reading, implementation, judgment, retention: Assessment

    init(_ row:LearningEntry, parent:LearningEntry?, selected:[ReportCandidate]) {
        unitID = row.unitID
        revises = parent?.id
        inherited = parent.flatMap {
            row.recordingInheritance(from:$0,selected:selected).inherited?.subtracting(Self.privateFields)
        }
        deletedAt = row.deletedAt
        attendance = row.attendance
        state = row.state
        review = row.review
        studiedDay = row.studiedDay
        reviewDay = row.reviewDay
        attainedDay = row.attainedDay
        understanding = Assessment(row.understanding)
        reading = Assessment(row.reading)
        implementation = Assessment(row.implementation)
        judgment = Assessment(row.judgment)
        retention = Assessment(row.retention)
    }

    func entry(id:UUID, local:LearningEntry?) throws -> LearningEntry {
        guard let unit = LearningPlan.unit(unitID),
              (inherited == nil) == (revises == nil),
              inherited?.isDisjoint(with:Self.privateFields) != false else { throw StoreError.invalidTransition }
        var row = local ?? unit.draft()
        row.id = id
        row.selectUnit(unitID)
        row.revises = revises
        row.inherited = inherited?.union(local?.inherited?.intersection(Self.privateFields) ?? [])
        row.deletedAt = deletedAt
        row.attendance = attendance
        row.state = state
        row.review = review
        row.studiedDay = studiedDay
        row.reviewDay = reviewDay
        row.attainedDay = attainedDay
        try understanding.apply(to:&row.understanding)
        try reading.apply(to:&row.reading)
        try implementation.apply(to:&row.implementation)
        try judgment.apply(to:&row.judgment)
        try retention.apply(to:&row.retention)
        try row.validate()
        return row
    }
}

private struct TaskFields: Codable, Equatable {
    var activity: DevActivity?
    var scheduledDay, time, deadline: String?
    var minutes: Int?
    var unitID: String?
    var delegated: Bool
    var manual: Bool
    var continuationDay: String?
    var stage: StudyStage?
    var additionalStudy: Bool?

    init(_ fields:TaskInfo) {
        activity = fields.activity
        scheduledDay = fields.scheduledDay
        time = fields.time
        deadline = fields.deadline
        minutes = fields.minutes
        unitID = fields.theme.flatMap(LearningPlan.unit)?.id
        delegated = fields.delegated
        manual = fields.handoff != nil
        continuationDay = fields.continuationDay
        stage = fields.stage
        additionalStudy = fields.additionalStudy
    }

    func canApply(to local:TaskInfo?) -> Bool {
        guard unitID != nil, let theme = local?.theme else { return true }
        // The legacy editor stores free-form topics and curriculum IDs in
        // the same slot. Neither may silently replace or clear the other.
        return LearningPlan.unit(theme) != nil
    }

    func apply(to old:TaskInfo?, title:String) -> TaskInfo {
        var fields = old ?? TaskInfo()
        fields.activity = activity
        fields.scheduledDay = scheduledDay
        fields.time = time
        fields.deadline = deadline
        fields.minutes = minutes
        if fields.theme == nil || fields.theme.flatMap(LearningPlan.unit) != nil { fields.theme = unitID }
        fields.delegated = delegated
        // Today uses presence to recognize a manual transfer. Its original
        // wording stays on the source device, even after a title correction.
        fields.handoff = manual ? fields.handoff ?? ProjectOverview.key(title) : nil
        fields.continuationDay = continuationDay
        fields.stage = stage
        fields.additionalStudy = additionalStudy
        return fields
    }

    func validate() throws {
        guard unitID == nil || unitID.flatMap(LearningPlan.unit) != nil,
              (minutes ?? 1) > 0 else { throw StoreError.invalidTransition }
        for day in [scheduledDay, deadline, continuationDay].compactMap({ $0 }) {
            try checkDate(day)
        }
        if let time { try checkDate(time,format:"HH:mm") }
    }
}

private func checkDate(_ value:String, format:String = "yyyy-MM-dd") throws {
    let formatter = TaskDraft.format(format)
    guard let date = formatter.date(from:value), formatter.string(from:date) == value else {
        throw StoreError.invalidTransition
    }
}

private struct Job: Codable, Equatable {
    let title: String
    let priority: ProjectPlan.Priority?
    let done: Bool
    let completedDay: String?
    let repeatsDaily: Bool?
    let dailyDoneDays: [String]?
    let fields: TaskFields
    let previous: UUID?

    init(_ step:ProjectPlan.Step, _ info:TaskInfo, after previous:UUID?) {
        title = step.title
        priority = step.priority
        done = step.done
        completedDay = step.completedDay
        repeatsDaily = step.repeatsDaily
        dailyDoneDays = step.dailyDoneDays
        fields = TaskFields(info)
        self.previous = previous
    }

    func step(id:UUID, local:ProjectPlan.Step?) -> ProjectPlan.Step {
        ProjectPlan.Step(id:id,title:title,done:done,completedDay:completedDay,priority:priority,
                         sourceMemo:local?.sourceMemo,repeatsDaily:repeatsDaily,dailyDoneDays:dailyDoneDays)
    }

    func isInitial(_ id:UUID) -> Bool {
        guard let stage = fields.stage, id == stage.syncID else { return false }
        let task = ProjectPlan.Step(id:id,title:stage.initial,repeatsDaily:false)
        let info = TaskInfo(activity:stage.activity,scheduledDay:LearningPlan.start,minutes:stage.minutes,
                            handoff:"",continuationDay:LearningPlan.start,stage:stage)
        return self == Job(task,info,after:nil)
    }

    func validate() throws {
        guard !ProjectOverview.key(title).isEmpty, fields.stage == nil || repeatsDaily != true else {
            throw StoreError.invalidTransition
        }
        try fields.validate()
        if let completedDay { try checkDate(completedDay) }
        for day in dailyDoneDays ?? [] { try checkDate(day) }
    }
}

// Each installation generated its own three UUIDs. Match only the supplied
// actions via the original local transfer, never ordinary tasks by title.
private extension StudyStage {
    var syncID: UUID {
        switch self {
        case .theory: return UUID(uuidString:"184C7BC2-AF6E-424F-82EA-95C20CCB7801")!
        case .practice: return UUID(uuidString:"A5F60FB9-40D9-4B30-B441-E2E58E6DA502")!
        case .review: return UUID(uuidString:"90192BDA-D816-454C-918A-DC6837DECD03")!
        }
    }
}

private extension PersonalTasks {
    func sharedID(_ step:ProjectPlan.Step) -> UUID {
        guard let fields = info[step.id], let stage = fields.stage,
              fields.additionalStudy != true,
              fields.handoff == ProjectOverview.key(stage.initial) else { return step.id }
        return stage.syncID
    }
}

private struct ProjectFields: Codable, Equatable {
    let incarnation: UUID?
    let digest: String
    var activity: Revision<DevActivity>?
    var tasks: [UUID:Revision<TaskFields>] = [:]
    var count: Int { tasks.count + (activity == nil ? 0 : 1) }
}


extension DevData {
    mutating func syncSnapshot(library:ProjectLibrary) throws -> DevSyncSnapshot {
        var snapshot = DevSyncSnapshot()
        snapshot.managementGeneration = library.managementGeneration
        let previous = syncHistory?.managementGeneration == library.managementGeneration ? syncHistory : nil
        guard previous == nil || previous?.schema == snapshot.schema else { throw DevArchive.Issue.unknownVersion }
        try snapshot.captureLearning(self, previous:previous?.lessons ?? [:])
        try snapshot.capturePersonal(personal ?? PersonalTasks(), previous:previous?.personal ?? [:])
        for plan in library.plans {
            guard plan.managementGeneration == library.managementGeneration,
                  !plan.identity.isEmpty, snapshot.projects[plan.identity] == nil else { throw StoreError.invalidTransition }
            let prior = previous?.projects[plan.identity]
            var fields = ProjectFields(incarnation:plan.incarnation,digest:try plan.digest())
            let old = prior?.incarnation == plan.incarnation ? prior : nil
            let activity = cases[plan.identity]?.activity
            let pristine = ManagedValues.seeds.contains {
                ProjectOverview.key($0.name) == plan.identity && activity == $0.activity
            }
            fields.activity = .capture(activity,over:old?.activity,pristine:pristine)
            for step in plan.steps {
                let value = TaskFields(info[plan.identity]?[step.id] ?? TaskInfo())
                let shared = value == TaskFields(TaskInfo()) ? nil : value
                try shared?.validate()
                fields.tasks[step.id] = .capture(shared,over:old?.tasks[step.id])
            }
            snapshot.projects[plan.identity] = fields
        }
        syncHistory = snapshot
        return snapshot
    }

    // ProjectPlan still travels via the original protocol, ahead of task
    // metadata. An incoming plan must not erase a locally edited row.
    func wouldDiscardChanges(from old: ProjectPlan, to new: ProjectPlan) -> Bool {
        let kept = Set(new.steps.map(\.id))
        return old.steps.contains { step in
            guard !kept.contains(step.id) else { return false }
            let current = TaskFields(info[old.identity]?[step.id] ?? TaskInfo())
            let shared = syncHistory?.projects[old.identity]?.tasks[step.id]?.value ?? TaskFields(TaskInfo())
            return current != shared || pendingTaskChanges?[old.identity]?.contains(step.id) == true
        }
    }

    mutating func trackTaskChanges(since prior:DevSyncSnapshot?, peer:DevSyncSnapshot?) {
        guard let local = syncHistory else { return }
        var pending = [String:Set<UUID>]()
        for (key, project) in local.projects {
            let remote = peer?.projects[key]
            let agreed = remote?.digest == project.digest && remote?.incarnation == project.incarnation
            for (id, row) in project.tasks {
                if agreed, let known = remote?.tasks[id], known.value == row.value { continue }
                if pendingTaskChanges?[key]?.contains(id) == true || prior?.projects[key]?.tasks[id]?.value != row.value {
                    pending[key,default:[]].insert(id)
                }
            }
        }
        pendingTaskChanges = pending.isEmpty ? nil : pending
    }

    // Only acknowledge exact revisions that the client has committed to
    // disk. A late receipt must never acknowledge a subsequent edit.
    mutating func acknowledgeTasks(_ receipt:DevTaskReceipt) throws {
        guard let snapshot = syncHistory, snapshot.managementGeneration == receipt.generation else {
            throw ManagementStore.Issue.overlap
        }
        guard var pending = pendingTaskChanges else { return }
        for (key, ids) in pending {
            let confirmed = ids.filter { id in
                guard let edits = receipt.revisions[key]?[id] else { return false }
                return snapshot.projects[key]?.tasks[id]?.edits == edits
            }
            pending[key]?.subtract(confirmed)
            if pending[key]?.isEmpty == true { pending[key] = nil }
        }
        pendingTaskChanges = pending.isEmpty ? nil : pending
    }

    // Work on a copy, including the observation of local edits. Malformed
    // input must not partially advance either the data or its sync metadata.
    @discardableResult
    mutating func mergeSync(_ incoming:DevSyncSnapshot, library:ProjectLibrary) throws -> Int {
        guard incoming.schema == 1 else { throw DevArchive.Issue.unknownVersion }
        guard incoming.managementGeneration == library.managementGeneration else { throw ManagementStore.Issue.overlap }
        var proposed = self
        var local = try proposed.syncSnapshot(library:library)
        var conflicts = 0
        try local.mergeLearning(incoming.lessons, into:&proposed, conflicts:&conflicts)
        try local.mergePersonal(incoming.personal, into:&proposed, conflicts:&conflicts)
        try local.mergeProjects(incoming.projects, into:&proposed, library:library, conflicts:&conflicts)
        proposed.syncHistory = local
        self = proposed
        return conflicts
    }
}

private extension DevSyncSnapshot {
    mutating func captureLearning(_ data:DevData, previous:[UUID:Revision<Lesson>]) throws {
        let rows = data.learning ?? []
        guard Set(rows.map(\.id)).count == rows.count else { throw StoreError.invalidTransition }
        let reports = Dictionary(grouping:data.reports ?? [],by:\.learningID)
        // A public unit may follow a private, unstructured entry. Export
        // its effective assessment without exposing that ancestor or its ID.
        let effective = Dictionary(uniqueKeysWithValues: LearningEntry.histories(in: rows).joined().map { ($0.id,$0) })
        var sources = [UUID:LearningEntry]()
        var order = previous.values.map(\.order).max() ?? 0
        guard order < Int.max - rows.count else { throw StoreError.invalidTransition }
        for row in rows where row.unit != nil {
            let parent = row.revises.flatMap { sources[$0] }
            let projected = parent == nil && row.revises != nil ? (effective[row.id] ?? row) : row
            let lesson = Lesson(projected,parent:parent,selected:reports[row.id]?.first?.selected ?? [])
            try projected.validate()
            if previous[row.id] == nil { order += 1 }
            lessons[row.id] = .capture(lesson,over:previous[row.id],order:order)
            sources[row.id] = row
        }
        // A formerly scoped row may now be a private, free-form topic. Retire
        // the last shared version without exposing the replacement.
        for (id, old) in previous where lessons[id] == nil {
            guard var value = old.value else { throw StoreError.invalidTransition }
            if value.deletedAt == nil { value.deletedAt = Date() }
            lessons[id] = .capture(value,over:old)
        }
    }

    mutating func capturePersonal(_ tasks:PersonalTasks, previous:[UUID:Revision<Job>]) throws {
        var last = [StudyStage:UUID]()
        var order = previous.values.map(\.order).max() ?? 0
        guard order < Int.max - tasks.plan.steps.count - StudyStage.allCases.count else { throw StoreError.invalidTransition }
        for step in tasks.plan.steps where !tasks.isPastRoutine(step) {
            let id = tasks.sharedID(step)
            guard personal[id] == nil else { throw StoreError.invalidTransition }
            let fields = tasks.info[step.id] ?? TaskInfo()
            let stage = fields.additionalStudy == true ? nil : fields.stage
            let job = Job(step,fields,after:stage.flatMap { last[$0] })
            try job.validate()
            if previous[id] == nil { order += 1 }
            personal[id] = .capture(job,over:previous[id],order:order,pristine:job.isInitial(id))
            if let stage, step.done { last[stage] = id }
        }
        for (id, old) in previous where personal[id] == nil {
            personal[id] = .capture(nil,over:old)
        }
        // Build 36 intentionally omitted some defaults (e.g. an existing
        // U02 assignment). A fresh install must not issue those tasks again.
        // This removal wins over an untouched starter, not over a user's edit.
        if tasks.firstLessonChecked == true {
            for stage in StudyStage.allCases where personal[stage.syncID] == nil {
                order += 1
                personal[stage.syncID] = Revision(value:nil,edits:[UUID()],order:order)
            }
        }
    }

    mutating func mergeProjects(_ incoming:[String:ProjectFields], into data:inout DevData,
                                library:ProjectLibrary, conflicts:inout Int) throws {
        for (key, remote) in incoming {
            guard let plan = library.plans.first(where:{ $0.identity == key }),
                  plan.incarnation == remote.incarnation, try plan.digest() == remote.digest else {
                conflicts += remote.count
                continue
            }
            var fields = projects[key] ?? ProjectFields(incarnation:remote.incarnation,digest:remote.digest)
            if let received = remote.activity, received.receive(into:&fields.activity,conflicts:&conflicts) {
                data.cases[key,default:CaseDetails()].activity = received.value
            }
            for (id, received) in remote.tasks {
                guard let step = plan.steps.first(where:{ $0.id == id }) else {
                    conflicts += 1
                    continue
                }
                let value = received.value ?? TaskFields(TaskInfo())
                try value.validate()
                guard value.canApply(to:data.info[key]?[id]) else {
                    conflicts += 1
                    continue
                }
                guard received.receive(into:&fields.tasks[id],conflicts:&conflicts) else { continue }
                let updated = value.apply(to:data.info[key]?[id],title:step.title)
                data.info[key,default:[:]][id] = updated == TaskInfo() ? nil : updated
            }
            projects[key] = fields
        }
    }

    mutating func mergeLearning(_ incoming:[UUID:Revision<Lesson>], into data:inout DevData,
                                conflicts:inout Int) throws {
        var rows = Dictionary(uniqueKeysWithValues:(data.learning ?? []).map { ($0.id,$0) })
        let otherParents = Set(lessons.compactMap { id, record in
            incoming[id] == nil && record.value?.deletedAt == nil ? record.value?.revises : nil
        })
        let localOnly = Set(lessons.compactMap { id, record in
            incoming[id] == nil && record.value?.deletedAt == nil ? record.value?.unitID : nil
        })
        // If one side moved the parent into another unit while the other
        // appended a child, neither side may admit half of the new history.
        let parents = Set(lessons.values.compactMap { $0.value?.revises } +
                          incoming.values.compactMap { $0.value?.revises })
        let incomingParents = Set(incoming.compactMap { id, record in
            lessons[id] == nil && record.value?.deletedAt == nil ? record.value?.revises : nil
        })
        var blocked = Set(parents.filter { id in
            guard let old = lessons[id]?.value, let new = incoming[id]?.value else { return false }
            // A new child still depends on the source as it was when the
            // other device read it. Do not silently remove inherited credit.
            guard let a = lessons[id], let b = incoming[id] else { return false }
            let unobservedHere = incomingParents.contains(id) && !b.edits.isStrictSuperset(of:a.edits)
            let unobservedThere = otherParents.contains(id) && !a.edits.isStrictSuperset(of:b.edits)
            return (old.unitID != new.unitID && (unobservedHere || unobservedThere)) ||
                (old.deletedAt != nil && new.deletedAt == nil && unobservedHere) ||
                (new.deletedAt != nil && old.deletedAt == nil && unobservedThere)
        })
        let effective = Dictionary(uniqueKeysWithValues:LearningEntry.histories(in:data.learning ?? []).joined().map { ($0.id,$0) })
        var changed = Set<UUID>()
        for (id, record) in try ordered(incoming) {
            guard let lesson = record.value, !record.edits.isEmpty else { throw StoreError.invalidTransition }
            if blocked.contains(id) || lesson.revises.map(blocked.contains) == true ||
                (lessons[id] == nil && lesson.deletedAt == nil && localOnly.contains(lesson.unitID)) {
                blocked.insert(id)
                conflicts += 1
                continue
            }
            if let parent = lesson.revises {
                guard let prior = incoming[parent], prior.order < record.order,
                      prior.value?.unitID == lesson.unitID else { throw StoreError.invalidTransition }
                if lessons[parent] == nil ||
                    (lessons[id] == nil && lesson.deletedAt == nil && otherParents.contains(parent)) {
                    conflicts += 1
                    continue
                }
            }
            if let existing = rows[id], existing.unit == nil, lesson.deletedAt == nil {
                conflicts += 1
                continue
            }
            guard record.receive(into:&lessons[id],conflicts:&conflicts) else { continue }
            if rows[id]?.unit == nil && rows[id] != nil { continue }
            if let stored = rows[id], let parentID = stored.revises,
               let parent = rows[parentID], parent.unit == nil, lesson.revises == nil {
                let previous = effective[id] ?? stored
                var next = try lesson.entry(id:id,local:previous)
                next.revises = parentID
                next.inherited = stored.recordingInheritance(from:parent,selected:
                    data.reports?.first(where:{ $0.learningID == id })?.selected ?? []).inherited
                rows[id] = next.resolving(original:parent,current:stored,overriding:previous)
            } else {
                rows[id] = try lesson.entry(id:id,local:rows[id])
            }
            changed.insert(id)
        }
        guard !changed.isEmpty else { return }
        var sequence = [LearningEntry]()
        for (id, _) in try ordered(lessons) {
            guard var row = rows[id], row.unit != nil else { continue }
            if changed.contains(id) || row.revises.map(changed.contains) == true {
                row.editStamp = UUID()
                changed.insert(id)
            }
            sequence.append(row)
        }
        // Keep local-only themes in their existing slots.
        var next = sequence.makeIterator()
        var merged = (data.learning ?? []).compactMap { $0.unit == nil ? $0 : next.next() }
        merged.append(contentsOf:IteratorSequence(next))
        data.learning = merged
    }

    mutating func mergePersonal(_ incoming:[UUID:Revision<Job>], into data:inout DevData,
                                conflicts:inout Int) throws {
        var tasks = data.personal ?? PersonalTasks()
        let positions = tasks.plan.steps.map { tasks.sharedID($0) }
        guard Set(positions).count == positions.count else { throw StoreError.invalidTransition }
        var steps = Dictionary(uniqueKeysWithValues:zip(positions,tasks.plan.steps))
        let otherJobs = personal.compactMap { id, old in incoming[id] == nil ? old.value : nil }
        var changed = false
        for (id, record) in try ordered(incoming) {
            if let job = record.value {
                try job.validate()
                guard !tasks.isPastRoutine(job.step(id:id,local:nil)) else { throw StoreError.invalidTransition }
                guard !record.edits.isEmpty || job.isInitial(id) else { throw StoreError.invalidTransition }
                if let parent = job.previous {
                    guard let prior = incoming[parent], prior.order < record.order,
                          prior.value?.fields.stage == job.fields.stage else { throw StoreError.invalidTransition }
                    if personal[parent]?.value?.done != true {
                        conflicts += 1
                        continue
                    }
                }
                if personal[id] == nil, let stage = job.fields.stage, job.fields.additionalStudy != true,
                   otherJobs.contains(where:{ $0.fields.stage == stage && $0.fields.additionalStudy != true &&
                       $0.previous == job.previous }) {
                    conflicts += 1
                    continue
                }
            } else if record.edits.isEmpty { throw StoreError.invalidTransition }
            let existing = steps[id]
            if let existing, tasks.isPastRoutine(existing) { conflicts += 1; continue }
            let localID = existing?.id ?? id
            var merged = personal[id]
            guard record.receive(into:&merged,conflicts:&conflicts) else {
                personal[id] = merged
                continue
            }
            // Undoing a completion and registering its successor are mutually
            // exclusive, even if those two operations used different IDs.
            if (record.value?.done != true && otherJobs.contains(where:{ $0.previous == id })) ||
                record.value?.fields.canApply(to:tasks.info[localID]) == false {
                conflicts += 1
                continue
            }
            personal[id] = merged
            if let job = record.value {
                let step = job.step(id:localID,local:existing)
                steps[id] = step
                var fields = job.fields.apply(to:tasks.info[localID],title:step.title)
                if fields.stage?.initialDetail == fields.detail && fields.stage?.initial != step.title { fields.detail = nil }
                tasks.info[localID] = fields == TaskInfo() ? nil : fields
            } else {
                steps[id] = nil
                tasks.info[localID] = nil
            }
            if data.activeTodo == "personal:" + localID.uuidString,
               steps[id]?.done != false || tasks.info[localID]?.delegated == true {
                data.activeTodo = nil
            }
            changed = true
        }
        if changed {
            // A manual reorder belongs to this device. Update existing rows
            // in place and append only genuinely new work in its source order.
            let installed = positions.compactMap { steps.removeValue(forKey:$0) }
            tasks.plan.steps = installed + (try ordered(personal).compactMap { steps[$0.0] })
            data.personal = tasks
        }
    }

    func ordered<T>(_ table:[UUID:Revision<T>]) throws -> [(UUID,Revision<T>)] {
        guard table.values.allSatisfy({ $0.order > 0 && $0.order < Int.max }) else {
            throw StoreError.invalidTransition
        }
        return table.sorted {
            ($0.value.order,$0.key.uuidString) < ($1.value.order,$1.key.uuidString)
        }
    }
}


// A receipt contains only stable IDs and the versions actually saved.
struct DevTaskReceipt: Codable {
    let generation: Int?
    var revisions: [String:[UUID:Set<UUID>]] = [:]
    init(saved: DevSyncSnapshot, from peer: DevSyncSnapshot) {
        generation = saved.managementGeneration
        for (key, remote) in peer.projects {
            guard let current = saved.projects[key], current.digest == remote.digest,
                  current.incarnation == remote.incarnation else { continue }
            for (id, entry) in remote.tasks {
                if let actual = current.tasks[id], actual.value == entry.value,
                   actual.edits.isSuperset(of:entry.edits) {
                    revisions[key,default:[:]][id] = entry.edits
                }
            }
        }
    }
}

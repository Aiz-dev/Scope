import Foundation

enum DevActivity: String, CaseIterable, Codable, Identifiable {
    case theory = "体系学習"
    case practice = "実践開発"
    case agentic = "Agentic Coding"
    var id: String { rawValue }
}

// Only selected fields travel via DevSyncSnapshot. Step and its digest stay unchanged.
struct TaskInfo: Codable, Equatable {
    var activity: DevActivity? = nil
    var scheduledDay: String? = nil
    var time: String? = nil
    var deadline: String? = nil
    var minutes: Int? = nil
    var theme: String? = nil
    var detail: String? = nil
    var delegated = false
    var handoff: String? = nil
    var continuationDay: String? = nil
    var stage: StudyStage? = nil
    // Only an explicit addition made beside a scheduled stage has this flag.
    var additionalStudy: Bool? = nil

    func includes(_ step: ProjectPlan.Step, in plan: ProjectPlan, on day: String) -> Bool {
        if step.wasCompleted(on: day) { return true }
        if plan.repeatsDaily(step) { return scheduledDay.map { $0 <= day } ?? true }
        if step.done { return false }
        if let continuationDay { return continuationDay <= day }
        return scheduledDay == nil || scheduledDay == day
    }
}

struct TodayItem: Identifiable {
    let id: UUID
    let project: ProjectOverview
    let title: String
    let info: TaskInfo
    let activity: DevActivity?
    let done: Bool
    var isPersonal = false
    var isRoutine = false
    var isAdditionalStudy = false
    var nextStudyID: String?
    var nextStudyDay: String?
    // Only the completed daily stage owns its next scheduled action.
    var canRecordSuccessor: Bool {
        info.stage != nil && done && !isAdditionalStudy && info.additionalStudy != true
    }
    var scopedID: String {
        isPersonal ? "personal:" + id.uuidString : (project.plan?.identity ?? project.id) + "/" + id.uuidString
    }
}

enum Today {
    static func next(in rows: [TodayItem], started: String?) -> TodayItem? {
        let pending = rows.filter { !$0.done && !$0.info.delegated }
        return pending.first { $0.scopedID == started } ?? pending.first
    }

    static func progress(in rows: [TodayItem], routines: Bool) -> (done: Int, total: Int) {
        let group = rows.filter { $0.isRoutine == routines && !$0.info.delegated && !$0.isAdditionalStudy }
        return (group.filter(\.done).count, group.count)
    }

    // Preserve the existing queue and plan order. The schedule can order a copy by time.
    static func items(day: String, queue: [ProjectOverview], info: [UUID: TaskInfo],
                      activities: [String: DevActivity], scoped: [String: [UUID: TaskInfo]] = [:],
                      carryOverdue: Bool = false) -> [TodayItem] {
        var seen: Set<String> = []
        var rows: [TodayItem] = []
        for project in queue {
            guard let plan = project.plan else { continue }
            let status = plan.status ?? .active
            guard status == .active || status == .planned else { continue }
            for step in plan.steps {
                let extra = scoped[plan.identity]?[step.id] ?? info[step.id] ?? TaskInfo()
                let activity = extra.activity ?? activities[plan.identity]
                let manualSingle = extra.handoff != nil && !plan.repeatsDaily(step)
                let overdue = carryOverdue && !step.done && !plan.repeatsDaily(step)
                    && extra.continuationDay == nil && extra.scheduledDay.map { $0 < day } == true
                guard !extra.delegated, activity != nil || manualSingle,
                      overdue || extra.includes(step, in: plan, on: day) else { continue }
                let row = TodayItem(id: step.id, project: project, title: step.title, info: extra,
                                    activity: activity, done: step.wasCompleted(on: day),
                                    isRoutine: plan.repeatsDaily(step))
                if seen.insert(row.scopedID).inserted { rows.append(row) }
            }
        }
        return rows
    }
}

// Editor changes are staged in memory. The caller compares the opening snapshot
// before committing the updated plan and its local metadata.
struct TaskDraft {
    var plan: ProjectPlan
    let step: ProjectPlan.Step?
    var title: String
    var priority: ProjectPlan.Priority
    var daily: Bool
    var info: TaskInfo
    private let originalInfo: TaskInfo?
    var parts: [String] = []

    init(plan: ProjectPlan, step: ProjectPlan.Step?, info: TaskInfo) {
        self.plan = plan
        self.step = step
        title = step?.title ?? ""
        priority = step?.priority ?? .normal
        daily = step.map(plan.repeatsDaily) ?? false
        self.info = info
        originalInfo = step == nil ? nil : info
    }

    enum Issue: String, LocalizedError {
        case title = "タスク名を入力してください。"
        case date = "有効な日付を選んでください。"
        case time = "予定時刻を確認してください。"
        case duration = "目安は1分以上の整数で入力してください。"
        case stale = "タスクが変更されています。開き直してください。"
        var errorDescription: String? { rawValue }
    }

    static func format(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = pattern
        return f
    }

    func change(on day: String? = nil) throws -> (plan: ProjectPlan, info: [UUID: TaskInfo]) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw Issue.title }
        if let m = info.minutes, m < 1 { throw Issue.duration }
        var info = self.info
        if daily || (originalInfo != nil && originalInfo?.scheduledDay != info.scheduledDay) {
            info.continuationDay = nil
        }
        let calendar = Self.format("yyyy-MM-dd")
        for day in [info.scheduledDay, info.deadline, info.continuationDay].compactMap({ $0 }) {
            guard let d = calendar.date(from: day), calendar.string(from: d) == day else { throw Issue.date }
        }
        if let time = info.time {
            let clock = Self.format("HH:mm")
            guard let t = clock.date(from: time), clock.string(from: t) == time else { throw Issue.time }
        }
        var proposal = plan
        var row = step ?? ProjectPlan.Step(title: clean)
        row.title = clean
        if row.priority != nil || priority != .normal { row.priority = priority }
        if daily || step.map(plan.repeatsDaily) == true {
            row.setRepeatsDaily(daily, on: day)
        } else if plan.repeatsDaily(row) {
            // A title matching a legacy rule must not opt a new one-off into recurrence.
            row.repeatsDaily = false
        }
        let insertion: Int
        if let step {
            guard let i = proposal.steps.firstIndex(of: step) else { throw Issue.stale }
            proposal.steps[i] = row
            insertion = i + 1
        } else {
            proposal.steps.append(row)
            insertion = proposal.steps.endIndex
        }
        var changes: [UUID: TaskInfo] = originalInfo == info ? [:] : [row.id: info]
        var offset = insertion
        for text in parts {
            let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let part = ProjectPlan.Step(title: name, priority: row.priority, repeatsDaily: daily)
            proposal.steps.insert(part, at: offset)
            offset += 1
            var inherited = info
            inherited.handoff = nil
            inherited.stage = nil
            inherited.additionalStudy = nil
            inherited.continuationDay = nil
            inherited.time = nil
            inherited.minutes = nil
            inherited.detail = nil
            changes[part.id] = inherited
        }
        return (proposal, changes)
    }
}

// Reuse step history and the task editor without creating or syncing a project.
// The empty name prevents the local container being saved as a project.
struct PersonalTasks: Codable, Equatable {
    struct Pause: Codable, Equatable {
        var from: String
        var through: String
        func contains(_ day: String) -> Bool { from <= day && day <= through }
    }
    var plan = ProjectPlan(name: "")
    var info: [UUID: TaskInfo] = [:]
    private(set) var restWeekday = 7 // Gregorian calendar, Sunday = 1
    private(set) var pauses = [Pause(from: "2027-01-04", through: "2027-01-10")]
    var studyReady: Bool?
    // Missing in Build 35. Never infer a lost lesson again after this check.
    var firstLessonChecked: Bool?
    var installed: Bool { plan.studyRoutineInstalled == true }

    private static func date(_ day: String) -> Date? {
        let format = TaskDraft.format("yyyy-MM-dd")
        guard let date = format.date(from: day), format.string(from: date) == day else { return nil }
        return date
    }

    mutating func configure(restWeekday: Int, pauses: [Pause]) throws {
        guard (1...7).contains(restWeekday) else { throw TaskDraft.Issue.date }
        var periods: [Pause] = []
        for pause in pauses.sorted(by: { $0.from < $1.from }) {
            guard Self.date(pause.from) != nil, Self.date(pause.through) != nil,
                  pause.from <= pause.through else { throw TaskDraft.Issue.date }
            if let previous = periods.last, pause.from <= previous.through {
                periods[periods.count - 1].through = max(pause.through, previous.through)
            } else {
                periods.append(pause)
            }
        }
        self.restWeekday = restWeekday
        self.pauses = periods
    }

    func nextStudyDay(after day: String) throws -> String {
        guard var date = Self.date(day) else { throw TaskDraft.Issue.date }
        let calendar = Calendar(identifier: .gregorian)
        let format = TaskDraft.format("yyyy-MM-dd")
        while let next = calendar.date(byAdding: .day, value: 1, to: date) {
            date = next
            let key = format.string(from: date)
            guard key.count == 10 else { throw TaskDraft.Issue.date }
            if let pause = pauses.first(where: { $0.contains(key) }) {
                guard let end = Self.date(pause.through), end >= date else { throw TaskDraft.Issue.date }
                date = end
                continue
            }
            if calendar.component(.weekday, from: date) != restWeekday { return key }
        }
        throw TaskDraft.Issue.date
    }

    func routineStatus(on day: String) -> String? {
        guard installed else { return nil }
        guard let date = Self.date(day) else { return "日付を確認してください" }
        if day < LearningPlan.start { return "学習は\(LearningPlan.start)から開始" }
        if let period = pauses.first(where: { $0.contains(day) }) {
            return period.from == period.through ? "学習は休養日" : "学習は\(period.through)まで休養"
        }
        if Calendar(identifier: .gregorian).component(.weekday, from: date) == restWeekday {
            return "学習は週の休養日"
        }
        return nil
    }

    func includes(_ step: ProjectPlan.Step, on day: String) -> Bool {
        if step.wasCompleted(on: day) { return true }
        if isPastRoutine(step) { return false }
        if info[step.id]?.stage != nil, routineStatus(on: day) != nil { return false }
        if plan.repeatsDaily(step), routineStatus(on: day) != nil { return false }
        if !step.done, !plan.repeatsDaily(step), info[step.id]?.continuationDay == nil,
           let scheduled = info[step.id]?.scheduledDay, scheduled <= day { return true }
        return (info[step.id] ?? TaskInfo()).includes(step, in: plan, on: day)
    }

    func items(on day: String) -> [TodayItem] {
        StudyStage.ordered(visibleItems(on:day))
    }

    // Home combines these with project rows before selecting daily stages.
    func visibleItems(on day: String) -> [TodayItem] {
        guard Self.date(day) != nil else { return [] }
        return plan.steps.compactMap { step in
            let extra = info[step.id] ?? TaskInfo()
            guard !isPastRoutine(step), !extra.delegated, includes(step, on: day) else { return nil }
            return TodayItem(id: step.id, project: .unassigned, title: step.title, info: extra,
                             activity: extra.activity, done: step.wasCompleted(on: day),
                             isPersonal: true, isRoutine: plan.repeatsDaily(step))
        }
    }

    mutating func apply(_ draft: TaskDraft, on day: String) throws {
        guard draft.plan == plan, !draft.daily, draft.info.stage == nil,
              draft.step.flatMap({ info[$0.id]?.stage }) == nil,
              draft.step.map({ !plan.repeatsDaily($0) }) ?? true else { throw TaskDraft.Issue.stale }
        let result = try draft.change(on: day)
        plan = result.plan
        info.merge(result.info) { _, new in new }
    }

    mutating func toggle(_ id: UUID, on day: String) throws {
        guard Self.date(day) != nil else { throw TaskDraft.Issue.date }
        guard let index = plan.steps.firstIndex(where: { $0.id == id }) else { throw TaskDraft.Issue.stale }
        let step = plan.steps[index]
        guard !isPastRoutine(step) else { throw TaskDraft.Issue.stale }
        if let stage = info[id]?.stage {
            guard includes(step,on:day),
                  !step.done || info[id]?.additionalStudy == true || currentWork(stage) == nil else {
                throw TaskDraft.Issue.stale
            }
        }
        guard info[id]?.delegated != true else { throw DevArchive.Issue.delegated }
        guard !plan.repeatsDaily(step) || includes(step, on: day) else { throw TaskDraft.Issue.date }
        plan.toggle(id, on: day)
        if !plan.repeatsDaily(step) {
            plan.steps[index].completedDay = plan.steps[index].done ? day : nil
        }
    }
}

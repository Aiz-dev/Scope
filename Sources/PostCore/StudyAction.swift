import Foundation

// The stage is local metadata on an ordinary, non-repeating task. Neither a
// date change nor a completion manufactures the next lesson.
enum StudyStage: String, CaseIterable, Codable, Identifiable {
    case theory, practice, review
    var id: String { rawValue }
    var number: String {
        switch self { case .theory: return "01"; case .practice: return "02"; case .review: return "03" }
    }
    var label: String {
        switch self { case .theory: return "体系学習"; case .practice: return "実践開発"; case .review: return "復習・記録" }
    }
    var minutes: Int {
        switch self { case .theory: return 30; case .practice: return 40; case .review: return 20 }
    }
    var activity: DevActivity { self == .practice ? .practice : .theory }
    var initial: String {
        switch self {
        case .theory: return "U01 前半｜型検査と実行の違いを学ぶ"
        case .practice: return "01-ToDo｜Node・npm・TSの環境構築を続ける"
        case .review: return "理解度を確認し、progress.mdを更新する"
        }
    }
    var initialDetail: String? {
        self == .theory ? "「誰が型を調べ、誰が実行するか」の教材・講義・演習" : nil
    }
    var oldTitle: String {
        switch self { case .theory: return "TS体系学習"; case .practice: return "01-ToDo実践開発"; case .review: return "復習・学習記録" }
    }
    func matchesFirst(_ title:String) -> Bool {
        var names = [initial]
        if self == .theory { names += [LearningPlan.units[0].action,LearningPlan.units[0].taskTitle] }
        if self == .practice, let old = ManagedValues.seeds[1].next { names.append(old) }
        return names.map(ProjectOverview.key).contains(ProjectOverview.key(title))
    }

    // Local task list. Home uses the combined daily projection in studyRows.
    static func ordered(_ rows:[TodayItem]) -> [TodayItem] {
        let stages = allCases.flatMap { stage -> [TodayItem] in
            let matches = rows.filter { $0.info.stage == stage }
            let pending = matches.filter { !$0.done }
            // Never hide a second, intentional handoff or a restored project.
            return pending.isEmpty ? Array(matches.suffix(1)) : pending
        }
        return stages + rows.filter { $0.info.stage == nil }
    }

    enum Issue: String, LocalizedError {
        case unclear = "この段階で本人が次にすることを一つ入力してください。"
        case duplicate = "すでに登録している作業です。次にする具体的な作業を入力してください。"
        case completed = "この作業は完了済みです。次にする作業を記録してください。"
        case successor = "次の作業が登録済みのため、前の完了は取り消せません。"
        case recurrence = "学習の作業は完了まで同じタスクを引き継ぎます。毎日の繰り返しには変更できません。"
        case paused = "休養中です。次の学習日に再開できます。"
        var errorDescription: String? { rawValue }
    }

    // A single pasted instruction is sufficient. For a multi-line handoff,
    // choose only an explicit, unambiguous label for this stage.
    func action(from input:String) throws -> String {
        func clean(_ s:String) -> String { s.trimmingCharacters(in:.whitespacesAndNewlines) }
        let lines = input.components(separatedBy:.newlines).map(clean).filter { !$0.isEmpty }
        let labels: [StudyStage:[String]] = [
            .theory:["体系学習","学習の次の作業","学習","TS体系学習"],
            .practice:["実践開発","実践","01-ToDo","01-ToDo実践開発","開発の次の作業"],
            .review:["復習","復習・記録","復習予定","復習・学習記録"]
        ]
        let shared = ["次の作業","次の行動","次の一手","引き継ぎ"]
        var values = [String]()
        for line in lines {
            let trimmed = line.trimmingCharacters(in:CharacterSet(charactersIn:"- *・\t#"))
            if let i = trimmed.firstIndex(where:{ $0 == ":" || $0 == "：" }) {
                let prefix = clean(String(trimmed[..<i]))
                if labels[self]?.contains(prefix) == true || (lines.count == 1 && shared.contains(prefix)) {
                    values.append(clean(String(trimmed[trimmed.index(after:i)...])))
                    continue
                }
                if labels.values.joined().contains(prefix) || shared.contains(prefix) { continue }
            }
            if lines.count == 1 { values.append(line) }
        }
        guard values.count == 1, let value = values.first, !value.isEmpty,
              ![oldTitle,label,"なし","完了","未設定","未入力","-","—"].contains(value),
              ReportDraft.blockedOwner(value) == nil else { throw Issue.unclear }
        return value
    }
}

extension PersonalTasks {
    var managedCount: Int { plan.steps.filter { !isPastRoutine($0) }.count }
    func isPastRoutine(_ step:ProjectPlan.Step) -> Bool {
        studyReady == true && plan.repeatsDaily(step) && StudyStage.allCases.contains { $0.oldTitle == step.title }
    }
    func currentWork(_ stage:StudyStage) -> ProjectPlan.Step? {
        let pending = plan.steps.filter { !$0.done && info[$0.id]?.stage == stage }
        return pending.first { info[$0.id]?.additionalStudy != true } ?? pending.first
    }
    @discardableResult
    mutating func setWork(_ stage:StudyStage, input:String, on day:String,
                          target:UUID? = nil, enqueue:Bool = false) throws -> UUID {
        let name = try stage.action(from:input)
        let available = max(day,LearningPlan.start)
        let format = TaskDraft.format("yyyy-MM-dd")
        guard let date = format.date(from:day), format.string(from:date) == day else { throw TaskDraft.Issue.date }
        let current: ProjectPlan.Step?
        if let target {
            guard let selected = plan.steps.first(where:{ $0.id == target && !$0.done }),
                  info[target]?.stage == stage else { throw TaskDraft.Issue.stale }
            current = selected
        } else { current = enqueue ? nil : currentWork(stage) }
        if let other = plan.steps.last(where:{ info[$0.id]?.stage != nil &&
            $0.id != current?.id && (!$0.done || $0.wasCompleted(on:day)) &&
            ProjectOverview.key($0.title) == ProjectOverview.key(name) }) {
            if other.done && info[other.id]?.stage == stage { return other.id }
            throw StudyStage.Issue.duplicate
        }
        if let current, let i = plan.steps.firstIndex(of:current) {
            if current.title != name, info[current.id]?.detail == stage.initialDetail {
                info[current.id]?.detail = nil
            }
            plan.steps[i].title = name
            return current.id
        }
        let step = ProjectPlan.Step(title:name,repeatsDaily:false)
        plan.steps.append(step)
        info[step.id] = TaskInfo(activity:stage.activity,scheduledDay:available,minutes:stage.minutes,
                                 detail:name == stage.initial ? stage.initialDetail : nil,
                                 handoff:ProjectOverview.key(name),continuationDay:available,stage:stage)
        return step.id
    }
}

extension DevData {
    // Automatic repair requires the exact two untouched rows the old migration
    // emitted. Deleted learning records remain evidence of that earlier input,
    // but do not count towards the current learning summary.
    private func missingFirstLesson(_ tasks:PersonalTasks, in library:ProjectLibrary) -> Bool {
        guard tasks.installed, tasks.plan.steps.count == 2, tasks.info.count == 2,
              activeTodo == nil, learning?.count == 1, let entry = learning?.first,
              entry.state == nil, entry.unstartedFirstLesson, entry.revises == nil,
              library.removed?.isEmpty != false, !hasTheoryCommitment(in:library) else { return false }
        return zip(tasks.plan.steps,[StudyStage.practice,.review]).allSatisfy { step,stage in
            step == ProjectPlan.Step(id:step.id,title:stage.initial,repeatsDaily:false) &&
            tasks.info[step.id] == TaskInfo(activity:stage.activity,scheduledDay:LearningPlan.start,
                minutes:stage.minutes,handoff:ProjectOverview.key(stage.initial),
                continuationDay:LearningPlan.start,stage:stage)
        }
    }

    // Check local and project ownership, including completed or dormant rows
    // which are no longer visible in Today's list. Only the learning page can
    // point at an existing, currently due first lesson.
    private func hasTheoryCommitment(in library:ProjectLibrary, allowingInitialOn day:String? = nil) -> Bool {
        let theory = StudyStage.theory
        if library.removed?.contains(ProjectOverview.key(ManagedValues.seeds[0].name)) == true { return true }
        if cases.values.contains(where: {
            $0.activity == .theory && !($0.proposedNext ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        }) { return true }
        func marked(_ field:TaskInfo) -> Bool {
            field.stage == theory || (field.stage == nil && field.activity == .theory &&
                (field.handoff != nil || field.theme.flatMap(LearningPlan.unit) != nil))
        }
        // A step can have been explicitly deleted while its local metadata
        // survives. That is a reason to leave the slot empty, not refill it.
        func conflicts(_ plan:ProjectPlan, _ fields:[UUID:TaskInfo]) -> Bool {
            var tracked = Set(fields.compactMap { marked($0.value) ? $0.key : nil })
            for step in plan.steps {
                let known = tracked.remove(step.id) != nil
                let extra = fields[step.id] ?? TaskInfo()
                if step.title == theory.oldTitle && plan.repeatsDaily(step) {
                    if step.done || !(step.dailyDoneDays ?? []).isEmpty { return true }
                    continue
                }
                guard known || theory.matchesFirst(step.title) else { continue }
                guard let day, [.active,.planned].contains(plan.status ?? .active),
                      extra.stage == theory, theory.matchesFirst(step.title),
                      extra.theme == nil || extra.theme == LearningPlan.firstUnit,
                      !step.done, !extra.delegated, extra.additionalStudy != true,
                      extra.includes(step,in:plan,on:day) else { return true }
            }
            return !tracked.isEmpty
        }
        if let personal, conflicts(personal.plan,personal.info) { return true }
        let projects = Set(library.plans.map(\.identity))
        if info.contains(where:{ !projects.contains($0.key) && $0.value.values.contains(where:marked) }) { return true }
        return library.plans.contains { conflicts($0,info[$0.identity] ?? [:]) }
    }

    func shouldOfferFirstLesson(on day:String, in library:ProjectLibrary) -> Bool {
        guard (LearningPlan.start...LearningPlan.end).contains(day),
              LearningPlan.phase(on:day) != .rest, personal?.routineStatus(on:day) == nil,
              LearningSummary(learning ?? []).canOfferFirstLesson else { return false }
        return !hasTheoryCommitment(in:library,allowingInitialOn:day)
    }

    func hasTodaysFirstLesson(_ title:String, unit:String?, on day:String, in library:ProjectLibrary) -> Bool {
        guard unit == LearningPlan.firstUnit, StudyStage.theory.matchesFirst(title),
              LearningPlan.phase(on:day) != .rest, personal?.routineStatus(on:day) == nil else { return false }
        let queue = ProjectOverview.collect(posts:[],days:[:],library:library)
        let projects = Today.items(day:day,queue:queue,info:[:],activities:activities,scoped:info,carryOverdue:true)
        return studyRows(on:day,projects:projects).contains { row in
            row.info.stage == .theory && !row.done && !row.isAdditionalStudy && !row.info.delegated &&
                (row.info.theme == nil || row.info.theme == unit) && StudyStage.theory.matchesFirst(row.title)
        }
    }

    // Migrate the Build 33 calendar without changing old checks or putting
    // learning data on the wire. Explicit transfers retain their owning plan.
    mutating func prepareStudy(library:ProjectLibrary) {
        var local = personal ?? PersonalTasks()
        guard local.firstLessonChecked != true else { return }
        local.firstLessonChecked = true
        if local.studyReady == true {
            if missingFirstLesson(local,in:library) {
                _ = try? local.setWork(.theory,input:StudyStage.theory.initial,on:LearningPlan.start)
            }
            personal = local
            return
        }
        local.studyReady = true
        local.plan.studyRoutineInstalled = true
        let summary = LearningSummary(learning ?? [])
        // A fresh Build 33 setup offered the first two tasks as static
        // case proposals. Once represented by stages, retire only these defaults.
        for seed in ManagedValues.seeds {
            guard let proposal = seed.next, let plan = library.plans.first(where:{
                $0.keys.contains(ProjectOverview.key(seed.name))
            }), cases[plan.identity]?.activity == seed.activity,
                cases[plan.identity]?.proposedNext == proposal else { continue }
            cases[plan.identity]?.proposedNext = nil
        }
        // A prior explicit learning transfer may already be on U02 or later.
        // Keep every such step, its owner, its title and its original ID.
        func transferred(_ fields:TaskInfo?) -> Bool {
            guard let fields, let unit = fields.theme, fields.handoff != nil,
                  fields.activity == .theory, !fields.delegated else { return false }
            return LearningPlan.unit(unit) != nil
        }
        var transferredLesson = false
        for step in local.plan.steps where !local.plan.repeatsDaily(step) && transferred(local.info[step.id]) {
            local.info[step.id]?.adopt(.theory,original:step.title)
            transferredLesson = true
        }
        for plan in library.plans where [.active,.planned].contains(plan.status ?? .active)
            && cases[plan.identity]?.activity != .agentic {
            for step in plan.steps where !plan.repeatsDaily(step) && transferred(info[plan.identity]?[step.id]) {
                info[plan.identity]?[step.id]?.adopt(.theory,original:step.title)
                transferredLesson = true
            }
        }
        for stage in StudyStage.allCases {
            if stage == .theory && transferredLesson { continue }
            if local.currentWork(stage) != nil { continue }
            func matches(_ step:ProjectPlan.Step, _ fields:TaskInfo?) -> Bool {
                guard fields?.delegated != true, fields?.activity != .agentic, step.repeatsDaily != true else { return false }
                return stage.matchesFirst(step.title) || fields?.handoff.map(stage.matchesFirst) == true
            }
            if let item = local.plan.steps.first(where:{ matches($0,local.info[$0.id]) }) {
                if !item.done {
                    local.info[item.id,default:TaskInfo()].adopt(stage,original:item.title)
                }
                continue
            }
            var matched = false
            for plan in library.plans where (plan.status == nil || plan.status == .active || plan.status == .planned)
                  && cases[plan.identity]?.activity != .agentic {
                if let step = plan.steps.first(where:{ matches($0,info[plan.identity]?[$0.id]) }) {
                    if !step.done {
                        info[plan.identity,default:[:]][step.id,default:TaskInfo()].adopt(stage,original:step.title)
                    }
                    matched = true
                    break
                }
            }
            if matched { continue }
            // A legacy checked routine is kept as history, never promoted to
            // learning credit. Do not issue the initial work a second time.
            if local.plan.steps.contains(where:{ $0.title == stage.oldTitle && local.isPastRoutine($0)
                && ($0.done || !($0.dailyDoneDays ?? []).isEmpty) }) { continue }
            if stage == .theory {
                // An unrelated free-form note does not prove curriculum progress.
                let assigned = summary.latest.contains {
                    !$0.next.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ||
                        (!$0.unitID.isEmpty && !$0.unstartedFirstLesson)
                }
                if assigned || summary.hasFirstLessonHistory || hasTheoryCommitment(in:library) { continue }
            }
            // These are the three supplied actions for 12/27, never templates
            // to be repeated on the following day.
            _ = try? local.setWork(stage,input:stage.initial,on:LearningPlan.start)
        }
        personal = local
    }

    func studyRows(on day:String, projects:[TodayItem]) -> [TodayItem] {
        let resting = personal?.routineStatus(on:day) != nil
        let local = personal?.visibleItems(on:day) ?? []
        let visible = projects.filter { !resting || $0.info.stage == nil || $0.done }
        let all = visible + local
        var daily = [TodayItem]()
        var additional = [TodayItem]()
        for stage in StudyStage.allCases {
            let matches = all.filter { $0.info.stage == stage }
            // A restored, unmarked handoff may precede today's completion.
            let eligible = matches.filter { $0.info.additionalStudy != true }
            let primary = eligible.first(where:\.done) ?? eligible.first
            if var row = primary {
                if row.done, let unfinished = eligible.first(where:{ !$0.done }) {
                    // Older archives can have an unfinished, unmarked action already visible today.
                    row.nextStudyID = unfinished.scopedID
                } else if row.done, let tasks = personal, let next = tasks.currentWork(stage),
                   let extra = tasks.info[next.id], extra.additionalStudy != true,
                   let scheduled = extra.scheduledDay, scheduled > day {
                    row.nextStudyID = "personal:" + next.id.uuidString
                    row.nextStudyDay = scheduled
                }
                daily.append(row)
            }
            for var row in matches where row.scopedID != primary?.scopedID {
                row.isAdditionalStudy = true
                additional.append(row)
            }
        }
        return daily + additional + (local + visible).filter { $0.info.stage == nil }
    }
}

private extension TaskInfo {
    mutating func adopt(_ stage:StudyStage, original:String) {
        handoff = handoff ?? ProjectOverview.key(original)
        self.stage = stage
        activity = stage.activity
        minutes = minutes ?? stage.minutes
        continuationDay = continuationDay ?? scheduledDay ?? LearningPlan.start
    }
}

extension DevData {
    /// No report is auto-applied to a task. Only offer current, confirmed words
    /// after the user has reviewed the report. Removed evidence stays excluded.
    func suggestedWork(_ stage:StudyStage, library:ProjectLibrary) -> [String] {
        var options = [String]()
        let recent = LearningEntry.latest(in:learning ?? [])
        for entry in recent where (try? entry.validate()) != nil {
            let report = reports?.last { $0.learningID == entry.id }
            let review = report?.selected.first { $0.kind == .review }?.value
            let kind:StudyStage = entry.review == .planned && (review == nil || review == entry.next) ? .review : .theory
            if kind == stage { options.append(entry.next) }
            if stage == .review, let review, review != entry.next,
               report?.selected.contains(where:{ $0.kind == .studyNext && $0.value == entry.next }) == true {
                options.append(review)
            }
        }
        for plan in library.plans where (plan.status == nil || plan.status == .active || plan.status == .planned) {
            guard let details = cases[plan.identity], let text = details.proposedNext,
                  details.activity == stage.activity, stage != .review,
                  !stage.matchesFirst(text) else { continue }
            options.append(text)
        }
        var seen = Set<String>()
        return options.compactMap { raw in
            guard let value = try? stage.action(from:raw), seen.insert(ProjectOverview.key(value)).inserted else { return nil }
            return value
        }
    }

    struct StudyTarget {
        let step: ProjectPlan.Step
        let fields: TaskInfo
        let plan: ProjectPlan?
        var scopedID: String { (plan.map { $0.identity + "/" } ?? "personal:") + step.id.uuidString }
        func matches(_ name:String, stage:StudyStage) -> Bool {
            let key = ProjectOverview.key(name)
            return ProjectOverview.key(step.title) == key || fields.handoff == key ||
                (stage.matchesFirst(name) && (stage.matchesFirst(step.title) || fields.handoff.map(stage.matchesFirst) == true))
        }
    }

    private func studyTargets(_ stage:StudyStage, in library:ProjectLibrary) -> [StudyTarget] {
        func targets(_ steps:[ProjectPlan.Step], _ fields:[UUID:TaskInfo], _ plan:ProjectPlan?) -> [StudyTarget] {
            steps.compactMap { step in
                guard let extra = fields[step.id], extra.stage == stage else { return nil }
                return StudyTarget(step:step,fields:extra,plan:plan)
            }
        }
        let local = personal.map { targets($0.plan.steps,$0.info,nil) } ?? []
        let projects = library.plans.filter { [.active,.planned].contains($0.status ?? .active) }
        return local + projects.flatMap { targets($0.steps,info[$0.identity] ?? [:],$0) }
    }

    func existingStudyAction(_ title:String, in library:ProjectLibrary, stage:StudyStage) -> Bool {
        studyTargets(stage,in:library).contains { $0.matches(title,stage:stage) }
    }

    func editTarget(_ stage:StudyStage, scopedID:String?, in library:ProjectLibrary) throws -> StudyTarget? {
        let active = studyTargets(stage,in:library).filter { !$0.step.done }
        guard let scopedID else {
            guard active.allSatisfy({ $0.fields.additionalStudy == true }) else { throw StudyStage.Issue.successor }
            return nil
        }
        guard let row = active.first(where:{ $0.scopedID == scopedID }) else { throw TaskDraft.Issue.stale }
        return row
    }

    func checkStudyToggle(_ plan:ProjectPlan?, step id:UUID, in library:ProjectLibrary, on day:String) throws {
        let extra = plan.map { info[$0.identity]?[id] } ?? personal?.info[id]
        guard let stage = extra?.stage else { return }
        let rows = studyTargets(stage,in:library)
        guard let current = rows.first(where:{ $0.plan == plan && $0.step.id == id }) else { throw TaskDraft.Issue.stale }
        if current.step.done {
            guard current.step.wasCompleted(on:day) else { throw TaskDraft.Issue.stale }
            if current.fields.additionalStudy != true, rows.contains(where:{ !$0.step.done }) {
                throw StudyStage.Issue.successor
            }
        } else {
            guard personal?.routineStatus(on:day) == nil else { throw StudyStage.Issue.paused }
            guard let owner = plan ?? personal?.plan, current.fields.includes(current.step,in:owner,on:day) else {
                throw TaskDraft.Issue.date
            }
        }
    }

    func validateStudyName(_ name:String, stage:StudyStage, excluding id:String?, in library:ProjectLibrary) throws {
        if let existing = studyTargets(stage,in:library).first(where:{ $0.scopedID != id && $0.matches(name,stage:stage) }) {
            throw existing.step.done ? StudyStage.Issue.completed : StudyStage.Issue.duplicate
        }
    }

    // Explicitly selecting another next action never overwrites unfinished work.
    // Consume the originating proposal in the same archive transaction.
    mutating func addStudyAction(_ stage:StudyStage, input:String, unit:String?, project:ProjectPlan?,
                                 in library:ProjectLibrary, on day:String) throws {
        if let unit, !unit.isEmpty, LearningPlan.unit(unit) == nil { throw TaskDraft.Issue.stale }
        if let project, library.plan(project.id) != project { throw TaskDraft.Issue.stale }
        let name = try stage.action(from:input)
        try validateStudyName(name,stage:stage,excluding:nil,in:library)
        var copy = personal ?? PersonalTasks()
        let hasStage = studyTargets(stage,in:library).contains {
            $0.fields.additionalStudy != true && (!$0.step.done || $0.step.wasCompleted(on:day))
        }
        let id = try copy.setWork(stage,input:name,on:day,enqueue:true)
        copy.info[id]?.additionalStudy = hasStage ? true : nil
        copy.info[id]?.theme = unit
        personal = copy
        if let project, cases[project.identity]?.proposedNext == input {
            cases[project.identity]?.proposedNext = nil
        }
    }
}

extension DevData {
    func studyCompleted(_ stage:StudyStage, on day:String, in library:ProjectLibrary) -> Bool {
        studyTargets(stage,in:library).contains {
            $0.fields.additionalStudy != true && $0.step.wasCompleted(on:day)
        }
    }

    // Recording a successor from a completed day supplies the effective
    // date to the regular editor. Editing never changes the original date.
    mutating func recordStudyInput(_ stage:StudyStage, input:String, target:UUID?, in library:ProjectLibrary,
                                   today day:String) throws {
        let successor = target == nil && studyCompleted(stage,on:day,in:library)
        let start = successor ? try (personal ?? PersonalTasks()).nextStudyDay(after:day) : day
        try saveStudyInput(stage,input:input,target:target,in:library,on:start)
    }

    mutating func saveStudyInput(_ stage:StudyStage, input:String, target:UUID?, in library:ProjectLibrary,
                                 on day:String) throws {
        let name = try stage.action(from:input)
        let key = target.map { "personal:" + $0.uuidString }
        _ = try editTarget(stage,scopedID:key,in:library)
        try validateStudyName(name,stage:stage,excluding:key,in:library)
        var copy = personal ?? PersonalTasks()
        try copy.setWork(stage,input:name,on:day,target:target,enqueue:target == nil)
        personal = copy
        let sources = library.plans.filter { [.active,.planned].contains($0.status ?? .active) &&
            cases[$0.identity]?.activity == stage.activity && cases[$0.identity]?.proposedNext == name }
        if stage != .review, sources.count == 1, let plan = sources.first {
            cases[plan.identity]?.proposedNext = nil
        }
    }
}

extension DevData {
    // All project save paths share this check, including edits made directly
    // in project settings. Only changed fields on a staged step are checked.
    func validateStudyChanges(from old:ProjectPlan, to new:ProjectPlan, in library:ProjectLibrary, on day:String) throws {
        guard let fields = info[old.identity] else { return }
        for row in new.steps {
            guard let stage = fields[row.id]?.stage,
                  let before = old.steps.first(where:{ $0.id == row.id }), before != row else { continue }
            if new.repeatsDaily(row) != old.repeatsDaily(before) || row.dailyDoneDays != before.dailyDoneDays {
                throw StudyStage.Issue.recurrence
            }
            if row.done != before.done {
                try checkStudyToggle(old,step:row.id,in:library,on:day)
            }
            if row.title != before.title {
                let name = try stage.action(from:row.title)
                guard name == row.title.trimmingCharacters(in:.whitespacesAndNewlines) else {
                    throw StudyStage.Issue.unclear
                }
                try validateStudyName(name,stage:stage,excluding:old.identity + "/" + row.id.uuidString,in:library)
                if new.steps.contains(where:{ $0.id != row.id && fields[$0.id]?.stage == stage &&
                    ProjectOverview.key($0.title) == ProjectOverview.key(name) }) {
                    throw StudyStage.Issue.duplicate
                }
            }
        }
    }
}

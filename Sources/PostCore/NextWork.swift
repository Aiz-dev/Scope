import Foundation

/// A staged change. The app commits this through the existing task editor's save path.
struct TodayTransfer {
    let plan: ProjectPlan
    let fields: [UUID:TaskInfo]
    let personal: Bool
    let local: PersonalTasks
    let stepID: UUID
}

extension DevData {
    func toToday(title:String, unit:String? = nil, plan project:ProjectPlan?,
                 step selected:ProjectPlan.Step? = nil, on day:String) throws -> TodayTransfer {
        let clean = title.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else { throw TaskDraft.Issue.title }
        guard ReportDraft.blockedOwner(clean) == nil else { throw ReportDraft.Issue.ownership }
        if let unit, !unit.isEmpty, LearningPlan.unit(unit) == nil { throw TaskDraft.Issue.stale }
        let format = TaskDraft.format("yyyy-MM-dd")
        guard let date = format.date(from:day), format.string(from:date) == day else { throw TaskDraft.Issue.date }
        var local = personal ?? PersonalTasks()
        let source = project ?? local.plan
        guard [.active,.planned].contains(source.status ?? .active) else { throw TaskDraft.Issue.stale }
        let current = project == nil ? local.info : (info[source.identity] ?? [:])
        let key = ProjectOverview.key(clean)
        // U01 is initially offered with a session label. After a study record
        // the same default omits it. Do not collapse user-specified sessions.
        let first = LearningPlan.units[0]
        let defaults = Set([first.action, first.taskTitle].map(ProjectOverview.key))
        // A project suggestion and the same lesson can reach this point through either tab.
        // Preserve the first ID, even if the user edited the title after adding the task.
        let match = selected ?? source.steps.first { step in
            let fields = current[step.id]
            let firstLesson = (unit ?? fields?.theme) == first.id && defaults.contains(key)
            let keys: Set<String> = firstLesson ? defaults : [key]
            return !source.repeatsDaily(step) && (!step.done || step.wasCompleted(on:day))
                && (fields?.handoff.map(keys.contains) == true || keys.contains(ProjectOverview.key(step.title)))
                && (unit == nil || fields?.theme == nil || fields?.theme == unit)
        }
        var extra = match.flatMap { current[$0.id] } ?? TaskInfo()
        guard !extra.delegated else { throw DevArchive.Issue.delegated }
        if let match, !source.steps.contains(match) { throw TaskDraft.Issue.stale }
        if unit != nil {
            if extra.activity == nil { extra.activity = .theory }
            if extra.theme == nil { extra.theme = unit }
        } else if project == nil && extra.activity == nil { extra.activity = .theory }
        extra.handoff = extra.handoff ?? key
        if let match, source.repeatsDaily(match) {
            guard extra.includes(match, in:source, on:day) else { throw TaskDraft.Issue.date }
            extra.continuationDay = nil
        } else {
            if extra.continuationDay == nil || (extra.continuationDay ?? day) > day {
                extra.scheduledDay = day
                extra.continuationDay = day
            }
        }
        var updated = source
        let id:UUID
        if let match {
            id = match.id
        } else {
            var draft = TaskDraft(plan:source,step:nil,info:extra)
            draft.title = clean
            updated = try draft.change(on:day).plan
            guard let added = updated.steps.last else { throw TaskDraft.Issue.stale }
            id = added.id
        }
        if project == nil {
            local.plan = updated
            local.info[id] = extra
        }
        return TodayTransfer(plan:updated,fields:[id:extra],personal:project == nil,local:local,stepID:id)
    }
}

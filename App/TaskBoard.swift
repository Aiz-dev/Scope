import SwiftUI

/// The stored project owns order and completion. Activity, timing and learning
/// references are device-local, even when the plan itself has been synced.
struct TaskBoard: View {
    let day: String
    let projects: [ProjectOverview]
    let info: [String: [UUID: TaskInfo]]
    let activities: [String: DevActivity]
    let toggle: (ProjectPlan, UUID) -> Void
    let save: (ProjectPlan, String?, [UUID: TaskInfo]) throws -> Void
    let order: () -> Void
    let open: (ProjectOverview) -> Void
    var personal: PersonalTasks = PersonalTasks()
    var savePersonal: (PersonalTasks, PersonalTasks) throws -> Void = { _, _ in throw DevArchive.Issue.unavailable }

    var editStage: (StudyStage, String?) -> Void = { _,_ in }
    var studyItems: [TodayItem] = []

    private enum RangeChoice: String, CaseIterable {
        case all = "すべて", today = "今日", date = "日付・履歴"
    }
    private struct Edit: Identifiable {
        let id = UUID()
        let project: ProjectOverview?
        let step: ProjectPlan.Step?
        let extra: TaskInfo
        let choices: [ProjectOverview]
        let personal: PersonalTasks
        let day: String
    }
    private struct Setup: Identifiable {
        let id = UUID()
        let original: PersonalTasks
        let day: String
    }
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var range: RangeChoice = .all
    @State private var chosen = Date()
    @State private var selectedActivity: DevActivity?
    @State private var editing: Edit?
    @State private var setup: Setup?
    @State private var error: String?
    private var selectedDay: String? {
        switch range {
        case .all: return nil
        case .today: return day
        case .date: return TaskDraft.format("yyyy-MM-dd").string(from: chosen)
        }
    }

    private func edit(_ project: ProjectOverview? = nil, step: ProjectPlan.Step? = nil) {
        let stored = project == nil ? personal.info : project?.plan.flatMap { info[$0.identity] }
        let extra = step.flatMap { stored?[$0.id] } ?? TaskInfo(
            activity: step == nil ? selectedActivity : nil, scheduledDay: step == nil ? selectedDay : nil)
        editing = Edit(project: project, step: step, extra: extra, choices: projects, personal: personal, day: day)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                Text("タスク").font(.largeTitle.weight(.regular)).accessibilityAddTraits(.isHeader)
                Spacer()
                if !projects.isEmpty {
                    Button(action: order) { Image(systemName: "arrow.up.arrow.down").frame(minWidth: 44, minHeight: 44) }
                        .accessibilityLabel("今日の案件の順番を変更").foregroundStyle(DevStyle.accent)
                }
                Button { edit() } label: {
                    Label("追加", systemImage: "plus").lineLimit(1).fixedSize()
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .foregroundStyle(DevStyle.bg).background(DevStyle.accent, in: RoundedRectangle(cornerRadius: 8))
                }.accessibilityIdentifier("task-add")
            }
            Button { setup = Setup(original: personal, day: day) } label: {
                Label("学習日と休養日", systemImage: "calendar.badge.clock")
                    .frame(minHeight: 44).foregroundStyle(DevStyle.accent)
            }.accessibilityIdentifier("task-routine-settings")
            Picker("表示日", selection: $range) {
                ForEach(RangeChoice.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 440, alignment: .leading)
            if range == .date {
                DatePicker("予定・実績の日付", selection: $chosen, displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .transition(ScopeMotion.item(reduced: reduced))
            }
            Picker("活動", selection: $selectedActivity) {
                Text("すべての活動").tag(DevActivity?.none)
                ForEach(DevActivity.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }.pickerStyle(.menu).fixedSize(horizontal: false, vertical: true)
            if let status = personal.routineStatus(on: selectedDay ?? day) {
                Text(status).foregroundStyle(DevStyle.accent).font(.callout)
            }
            Text("学習の3段階と案件なしの単発はこの端末に保存します。案件に追加したタスク名は計画の同期対象です。")
                .font(.caption).foregroundStyle(DevStyle.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private struct Group: Identifiable {
        var id: String { project.id }
        let project: ProjectOverview
        let plan: ProjectPlan
        let rows: [ProjectPlan.Step]
        var local = false
    }

    private func localRows(study: Bool) -> [ProjectPlan.Step] {
        let date = selectedDay
        let rows = personal.plan.steps.filter { step in
            if personal.isPastRoutine(step) { return false }
            guard (personal.info[step.id]?.stage != nil) == study else { return false }
            if let selectedActivity, personal.info[step.id]?.activity != selectedActivity { return false }
            return date.map { personal.includes(step, on: $0) } ?? true
        }
        // Recovered lessons may have been appended after practice and review.
        // Group the display without reordering stored steps or same-stage work.
        guard study else { return rows }
        return StudyStage.allCases.flatMap { stage in
            rows.filter { personal.info[$0.id]?.stage == stage }
        }
    }

    @ViewBuilder private func localSection(_ title: String, rows: [ProjectPlan.Step]) -> some View {
        if !rows.isEmpty {
            let group = Group(project: .unassigned, plan: personal.plan, rows: rows, local: true)
            Text(title).font(.title3.weight(.regular)).foregroundStyle(DevStyle.accent)
                .frame(minHeight: 44).padding(.top, 15).accessibilityAddTraits(.isHeader)
            ForEach(rows) { step in row(step, group: group) }
        }
    }

    private var groups: [Group] {
        let filterDay = selectedDay
        return projects.compactMap { project in
            guard let plan = project.plan else { return nil }
            let rows = plan.steps.filter { step in
                let extra = info[plan.identity]?[step.id] ?? TaskInfo()
                if let selectedActivity, (extra.activity ?? activities[plan.identity]) != selectedActivity { return false }
                if let filterDay {
                    if extra.stage != nil, personal.routineStatus(on:filterDay) != nil,
                       !step.wasCompleted(on:filterDay) { return false }
                    return extra.includes(step, in: plan, on: filterDay)
                }
                return true
            }
            guard !rows.isEmpty else { return nil }
            return Group(project: project, plan: plan, rows: rows)
        }
    }

    private func move(_ step: ProjectPlan.Step, in group: Group, by amount: Int) {
        var updated = group.plan
        updated.move(step.id, by: amount)
        do {
            if group.local {
                var local = personal
                local.plan = updated
                try savePersonal(personal, local)
            } else {
                try save(updated, group.plan.id, [:])
            }
        }
        catch { self.error = error.localizedDescription }
    }

    private func summary(_ step: ProjectPlan.Step, in plan: ProjectPlan, extra: TaskInfo, local: Bool) -> String {
        var parts: [String] = [(extra.activity ?? activities[plan.identity])?.rawValue ?? "未分類"]
        if let stage = extra.stage { parts = [stage.number + "  " + stage.label] }
        if extra.delegated { parts.append("AIに委任") }
        if let theme = extra.theme, !theme.isEmpty { parts.append(theme) }
        if let p = step.priority, p != .normal { parts.append("優先度 " + p.rawValue) }
        if plan.repeatsDaily(step) { parts.append(local ? "週6日" : "毎日") }
        else if let since = extra.continuationDay, !step.done, since <= day { parts.append(since < day ? "続き" : "今日に追加") }
        if let start = extra.scheduledDay { parts.append((plan.repeatsDaily(step) ? "開始 " : "予定 ") + start) }
        if let time = extra.time { parts.append("時刻 " + time) }
        if let deadline = extra.deadline { parts.append("期限 " + deadline) }
        if let minutes = extra.minutes { parts.append("目安 \(minutes)分") }
        if let selectedDay, step.wasCompleted(on: selectedDay) {
            parts.append("完了 " + selectedDay)
        } else if !plan.repeatsDaily(step), step.done {
            parts.append(step.completedDay.map { "完了 " + $0 } ?? "完了日未記録")
        }
        return parts.joined(separator: "  ·  ")
    }

    private func row(_ step: ProjectPlan.Step, group: Group) -> some View {
        let plan = group.plan
        let extra = (group.local ? personal.info[step.id] : info[plan.identity]?[step.id]) ?? TaskInfo()
        let routine = group.local && plan.repeatsDaily(step)
        let stage = extra.stage
        let key = (group.local ? "personal:" : plan.identity + "/") + step.id.uuidString
        let completedStage = stage != nil && step.done
        let owner = completedStage ? studyItems.first { $0.scopedID == key && $0.canRecordSuccessor } : nil
        let locked = completedStage && (owner == nil || personal.routineStatus(on:day) != nil)
        let openEditor = {
            if let stage {
                guard !locked else { return }
                editStage(stage,step.done ? owner?.nextStudyID : key)
            }
            else if routine { setup = Setup(original: personal, day: day) }
            else { edit(group.local ? nil : group.project, step: step) }
        }
        let done = selectedDay.map { step.wasCompleted(on: $0) } ?? plan.isComplete(step, on: day)
        let historic = stage != nil && step.done && !step.wasCompleted(on:day)
        let readOnlyDate = (selectedDay.map { $0 != day } ?? false) || historic
        let paused = stage != nil && personal.routineStatus(on:day) != nil && !done
        let beforeStart = routine ? !personal.includes(step, on: day)
            : (plan.repeatsDaily(step) || stage != nil) && (extra.scheduledDay.map { $0 > day } ?? false)
        return HStack(alignment: .top, spacing: 4) {
            Button {
                if group.local {
                    do {
                        var local = personal
                        try local.toggle(step.id, on: day)
                        try savePersonal(personal, local)
                    } catch { self.error = error.localizedDescription }
                } else { toggle(plan, step.id) }
            } label: {
                Image(systemName: done ? "checkmark.square" : "square")
                    .font(.title2.weight(.light))
                    .contentTransition(reduced ? .identity : .opacity)
                    .foregroundStyle(done ? DevStyle.accent : DevStyle.muted)
                    .frame(width: 44, height: 44)
            }.disabled(readOnlyDate || owner?.nextStudyID != nil || beforeStart || extra.delegated || paused || personal.isPastRoutine(step))
                .accessibilityLabel(step.title + (done ? "を未完了に戻す" : "を完了する"))
                .accessibilityValue(done ? "完了" : "未完了")
            Button(action: openEditor) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(step.title).font(.body).strikethrough(done).foregroundStyle(done ? DevStyle.muted : DevStyle.ink)
                    Text(summary(step, in: plan, extra: extra, local: group.local))
                        .font(.caption).monospacedDigit().foregroundStyle(DevStyle.muted)
                }.padding(.vertical, 10).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.disabled(locked || (stage != nil && readOnlyDate) || paused || personal.isPastRoutine(step))
                .accessibilityIdentifier("scope-board-edit-" + step.id.uuidString)
                .accessibilityHint(locked ? "" : (stage != nil ? "学習の作業を開きます" : "タスクの詳細を編集します"))
            if !routine && stage == nil {
                Menu {
                    Button("編集・分割", action: openEditor)
                    Button("上へ移動") { move(step, in: group, by: -1) }
                        .disabled((group.local ? group.rows : plan.steps).first?.id == step.id)
                    Button("下へ移動") { move(step, in: group, by: 1) }
                        .disabled((group.local ? group.rows : plan.steps).last?.id == step.id)
                    if !group.local { Button("案件を開く") { open(group.project) } }
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(DevStyle.accent).frame(width: 44, height: 44)
                }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel(step.title + "の操作")
            }
        }.padding(.vertical, 4).overlay(alignment: .bottom) { DevStyle.line.frame(height: 1) }
        .animation(reduced ? nil : ScopeMotion.row, value: done)
        .transition(ScopeMotion.item(reduced: reduced))
    }

    var body: some View {
        let shown = groups
        let study = localRows(study:true)
        let singles = localRows(study:false)
        let history = personal.plan.steps.filter { step in
            guard personal.isPastRoutine(step), let selectedDay, range == .date else { return false }
            if let selectedActivity, personal.info[step.id]?.activity != selectedActivity { return false }
            return step.wasCompleted(on:selectedDay)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                controls.padding(.bottom, 12)
                localSection("学習の作業", rows: study)
                localSection("以前の日課の達成履歴", rows: history)
                localSection("単発  ·  案件なし", rows: singles)
                if shown.isEmpty && study.isEmpty && history.isEmpty && singles.isEmpty {
                    Text("表示するタスクはありません").font(.title3).padding(.top, 35)
                    Text("「追加」から新しいタスクを登録できます。")
                        .font(.callout).foregroundStyle(DevStyle.muted).padding(.top, 8)
                }
                ForEach(shown) { group in
                    HStack {
                        Button { open(group.project) } label: {
                            HStack {
                                Text(group.project.name).font(.title3.weight(.regular))
                                Image(systemName: "chevron.right").font(.caption)
                            }.multilineTextAlignment(.leading).frame(minHeight: 44)
                        }
                        Spacer()
                        Button { edit(group.project) } label: {
                            Image(systemName: "plus").frame(width: 44, height: 44)
                        }.accessibilityLabel(group.project.name + "にタスクを追加")
                    }.foregroundStyle(DevStyle.accent).padding(.top, 15)
                    ForEach(group.rows) { step in row(step, group: group) }
                }
            }
            .animation(reduced ? nil : ScopeMotion.row, value: (study + singles).map(\.id))
            .animation(reduced ? nil : ScopeMotion.detail, value: range)
            .animation(reduced ? nil : ScopeMotion.detail, value: selectedActivity)
            .animation(reduced ? nil : ScopeMotion.row, value: shown.map(\.id))
            .animation(reduced ? nil : ScopeMotion.row, value: shown.map { $0.rows.map(\.id) })
            .frame(maxWidth: 860, alignment: .leading)
                .padding(.horizontal, 20).padding(.vertical, 24).frame(maxWidth: .infinity)
        }.background(DevStyle.bg).foregroundStyle(DevStyle.ink).buttonStyle(ScopePressStyle())
        .sheet(item: $setup) { setup in
            RoutineEditor(original: setup.original, day: setup.day) { updated in
                guard day == setup.day else { throw TaskDraft.Issue.stale }
                try savePersonal(setup.original, updated)
            }
        }
        .sheet(item: $editing) { edit in
            TaskEditor(project: edit.project, step: edit.step, extra: edit.extra, choices: edit.choices,
                       activities: activities, day: edit.day, personal: edit.personal, saveLocal: { draft in
                guard day == edit.day else { throw TaskDraft.Issue.stale }
                var updated = edit.personal
                try updated.apply(draft, on: day)
                try savePersonal(edit.personal, updated)
            }) { updated, previous, changes in
                guard day == edit.day else { throw TaskDraft.Issue.stale }
                if let previous {
                    guard let current = projects.first(where: { $0.id == previous }),
                          current.plan == edit.choices.first(where: { $0.id == previous })?.plan
                    else { throw TaskDraft.Issue.stale }
                }
                if let step = edit.step, (info[updated.identity]?[step.id] ?? TaskInfo()) != edit.extra {
                    throw TaskDraft.Issue.stale
                }
                try save(updated, previous, changes)
            }
        }
        .alert("タスクを更新できません", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("閉じる") {}
        } message: { Text(error ?? "") }
    }
}

struct TaskEditor: View {
    private enum Destination: Hashable {
        case personal, new, existing(String)
    }
    let personal: PersonalTasks
    let saveLocal: (TaskDraft) throws -> Void
    let choices: [ProjectOverview]
    let activities: [String: DevActivity]
    let day: String
    let save: (ProjectPlan, String?, [UUID: TaskInfo]) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var draft: TaskDraft
    @State private var destination: Destination
    @State private var newProjectName = ""
    @State private var duration: String
    @State private var parts = ""
    @State private var error: String?

    init(project: ProjectOverview?, step: ProjectPlan.Step?, extra: TaskInfo, choices: [ProjectOverview],
         activities: [String: DevActivity], day: String, personal: PersonalTasks,
         saveLocal: @escaping (TaskDraft) throws -> Void,
         save: @escaping (ProjectPlan, String?, [UUID: TaskInfo]) throws -> Void) {
        self.choices = choices
        self.activities = activities
        self.day = day
        self.save = save
        self.personal = personal
        self.saveLocal = saveLocal
        _destination = State(initialValue: project.map { .existing($0.id) } ?? .personal)
        _draft = State(initialValue: TaskDraft(plan: project.map { $0.plan ?? ProjectPlan(name: $0.name) } ?? personal.plan,
                                              step: step, info: extra))
        _duration = State(initialValue: extra.minutes.map(String.init) ?? "")
    }

    private var projectID: String? {
        if case let .existing(id) = destination { return id }
        return nil
    }
    private var project: ProjectOverview? { choices.first { $0.id == projectID } }
    private var inherited: DevActivity? { project?.plan.flatMap { activities[$0.identity] } }
    private func clean(_ text: String) -> String? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
    private func optional(_ value: Binding<String?>) -> Binding<String> {
        Binding(get: { value.wrappedValue ?? "" }, set: { value.wrappedValue = $0 })
    }

    private func commit() {
        do {
            var edit = draft
            if destination == .personal {
                edit.plan = personal.plan
                edit.daily = false
            } else if let project {
                edit.plan = project.plan ?? ProjectPlan(name: project.name)
            } else {
                guard projectID == nil else { throw TaskDraft.Issue.stale }
                guard let name = clean(newProjectName) else { throw ProjectLibrary.Failure.empty }
                edit.plan = ProjectPlan(name: name)
            }
            edit.info.minutes = nil
            if let value = clean(duration) {
                guard let minutes = Int(value) else { throw TaskDraft.Issue.duration }
                edit.info.minutes = minutes
            }
            edit.info.theme = clean(edit.info.theme ?? "")
            edit.info.detail = clean(edit.info.detail ?? "")
            edit.parts = parts.components(separatedBy: .newlines)
            if destination == .personal {
                try saveLocal(edit)
            } else {
                let result = try edit.change(on: day)
                try save(result.plan, projectID, result.info)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private var assignment: some View {
        Section {
            if draft.step == nil {
                Picker("案件", selection: $destination) {
                    Text("案件なし（単発）").tag(Destination.personal)
                    Text("新しい案件").tag(Destination.new)
                    ForEach(choices) { Text($0.name).tag(Destination.existing($0.id)) }
                }.accessibilityIdentifier("task-project-choice")
            }
            if destination == .new {
                TextField("新しい案件名", text: $newProjectName)
                    .accessibilityIdentifier("task-project-name")
            } else if draft.step != nil {
                LabeledContent("案件", value: project?.name ?? "案件なし（単発）")
            }
            TextField("タスク名", text: $draft.title, axis: .vertical).lineLimit(1...4)
                .accessibilityIdentifier("task-name")
            Picker("活動", selection: $draft.info.activity) {
                Text(inherited.map { "案件と同じ（\($0.rawValue)）" } ?? "未分類").tag(DevActivity?.none)
                ForEach(DevActivity.allCases) { Text($0.rawValue).tag(Optional($0)) }
            }
            Picker("担当", selection: $draft.info.delegated) {
                Text("自分").tag(false)
                Text("AIに委任").tag(true)
            }.pickerStyle(.segmented)
            let needsActivity = destination != .personal && draft.info.activity == nil && inherited == nil
                && (draft.info.handoff == nil || draft.daily)
            if draft.info.delegated || needsActivity {
                Text(draft.info.delegated ? "AIに委任した作業は、自分の進捗に含めません。" : "ホームに表示するには活動を選んでください。")
                    .foregroundStyle(DevStyle.muted).font(.callout)
            }
        }
    }

    private func scheduleField(_ title: String, value: Binding<String?>, time: Bool = false) -> some View {
        let formatter = TaskDraft.format(time ? "HH:mm" : "yyyy-MM-dd")
        let initial = time ? formatter.string(from: Date()) : day
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(title, isOn: Binding(get: { value.wrappedValue != nil }, set: { value.wrappedValue = $0 ? initial : nil }))
            if value.wrappedValue != nil {
                DatePicker(title, selection: Binding(get: {
                    formatter.date(from: value.wrappedValue ?? initial) ?? Date()
                }, set: { value.wrappedValue = formatter.string(from: $0) }),
                           displayedComponents: time ? .hourAndMinute : .date)
                    .labelsHidden().datePickerStyle(.compact)
                    .transition(ScopeMotion.item(reduced: reduced))
            }
        }
        .animation(reduced ? nil : ScopeMotion.detail, value: value.wrappedValue != nil)
    }

    private var schedule: some View {
        Section("予定と期限") {
            if destination != .personal {
                Toggle("毎日繰り返す", isOn: $draft.daily)
            }
            scheduleField(destination != .personal && draft.daily ? "繰り返し開始日" : "予定日", value: $draft.info.scheduledDay)
            scheduleField("予定時刻", value: $draft.info.time, time: true)
            scheduleField("期限日", value: $draft.info.deadline)
            TextField("目安（分）", text: $duration)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
            Picker("優先度", selection: $draft.priority) {
                ForEach(ProjectPlan.Priority.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
        }
    }

    @ViewBuilder private var details: some View {
        Section("関連と詳細") {
            TextField("学習テーマ・単元ID", text: optional($draft.info.theme))
            TextField("詳細", text: optional($draft.info.detail), axis: .vertical).lineLimit(2...8)
        }
        if draft.step.map({ !draft.plan.isComplete($0, on: day) }) ?? true {
            Section("タスクを分割") {
                Text("タスク名を最初の作業にして、続きの作業を1行ずつ入力します。予定時刻・目安・詳細は最初の作業だけに残ります。")
                    .font(.callout).foregroundStyle(DevStyle.muted)
                TextEditor(text: $parts).frame(minHeight: 72)
                    .accessibilityLabel("続きの作業").accessibilityIdentifier("task-split")
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                assignment
                schedule
                details
            }.formStyle(.grouped)
                .scrollContentBackground(.hidden).background(DevStyle.bg)
                .navigationTitle(draft.step == nil ? "タスクを追加" : "タスクを編集")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("キャンセル") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { commit() }.accessibilityIdentifier("task-save")
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 520, minHeight: 480, idealHeight: 640)
        #endif
        .preferredColorScheme(.dark).tint(DevStyle.accent).buttonStyle(.automatic)
        .interactiveDismissDisabled()
        .alert("タスクを保存できません", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("閉じる") {}
        } message: { Text(error ?? "") }
    }
}

// Stage all edits, including the initial three routines, until explicit confirmation.
private struct RoutineEditor: View {
    private struct Period: Identifiable {
        let id = UUID()
        var from: Date
        var through: Date
    }
    let original: PersonalTasks
    let day: String
    let save: (PersonalTasks) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var weekday: Int
    @State private var periods: [Period]
    @State private var error: String?
    private let weekdays = ["日曜日", "月曜日", "火曜日", "水曜日", "木曜日", "金曜日", "土曜日"]

    init(original: PersonalTasks, day: String, save: @escaping (PersonalTasks) throws -> Void) {
        self.original = original
        self.day = day
        self.save = save
        _weekday = State(initialValue: original.restWeekday)
        let format = TaskDraft.format("yyyy-MM-dd")
        _periods = State(initialValue: original.pauses.map {
            Period(from: format.date(from: $0.from) ?? Date(), through: format.date(from: $0.through) ?? Date())
        })
    }

    private func commit() {
        let format = TaskDraft.format("yyyy-MM-dd")
        do {
            var updated = original
            let pauses = periods.map {
                PersonalTasks.Pause(from: format.string(from: $0.from), through: format.string(from: $0.through))
            }
            try updated.configure(restWeekday: weekday, pauses: pauses)
            try save(updated)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    private var calendar: some View {
        Section("毎週の休養日") {
            Picker("休む曜日", selection: $weekday) {
                ForEach(1...7, id: \.self) { index in
                    Text(weekdays[index-1]).tag(index)
                }
            }.accessibilityIdentifier("routine-weekday")
        }
    }

    private var exceptions: some View {
        Section("追加の休養日・旅行") {
            Text("1日だけ休むときは開始日と終了日を同じにします。両端を含み、重なった期間はまとめて保存します。")
                .font(.callout).foregroundStyle(DevStyle.muted)
            ForEach($periods) { $period in
                VStack(alignment: .leading, spacing: 8) {
                    DatePicker("開始日", selection: $period.from, displayedComponents: .date)
                    DatePicker("終了日", selection: $period.through, displayedComponents: .date)
                    if period.through < period.from {
                        Text("終了日を開始日以降にしてください。").foregroundStyle(.red).font(.callout)
                    }
                    Button("この休養期間を削除", role: .destructive) {
                        let id = period.id
                        periods.removeAll { $0.id == id }
                    }.frame(minHeight: 44).buttonStyle(.borderless)
                }.datePickerStyle(.compact).transition(ScopeMotion.item(reduced: reduced))
            }
            Button {
                let date = TaskDraft.format("yyyy-MM-dd").date(from: day) ?? Date()
                periods.append(Period(from: date, through: date))
            } label: {
                Label("休養日・期間を追加", systemImage: "plus").frame(minHeight: 44)
            }.accessibilityIdentifier("routine-add-pause")
        }.animation(reduced ? nil : ScopeMotion.detail, value: periods.map(\.id))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("週6日  ·  " + LearningPlan.start + " 開始") {
                    ForEach(StudyStage.allCases) { stage in
                        LabeledContent(stage.label, value: "目安 \(stage.minutes)分")
                    }
                    Text("未完了の作業は次の学習日に続けられます。休んだ分は増えません。履修と習得度は学習の記録から計算します。")
                        .font(.callout).foregroundStyle(DevStyle.muted)
                }
                calendar
                exceptions
                Section {
                    Text("休養日を変更しても完了履歴は残ります。タスクの「日付・履歴」から確認できます。")
                        .font(.callout).foregroundStyle(DevStyle.muted)
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden).background(DevStyle.bg)
                .navigationTitle("学習日と休養日")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { commit() }
                            .disabled(periods.contains { $0.through < $0.from })
                            .accessibilityIdentifier("routine-save")
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 520, minHeight: 480, idealHeight: 640)
        #endif
        .preferredColorScheme(.dark).tint(DevStyle.accent).buttonStyle(.automatic)
        .interactiveDismissDisabled()
        .alert("学習日を保存できません", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("閉じる") {}
        } message: { Text(error ?? "") }
    }
}

// The editor always saves against the same workspace and date it opened on.
struct StudyEditor: View {
    let stage: StudyStage
    let original: String?
    let suggested: [String]
    let successor: Bool
    let scheduled: String?
    let save: (String) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var text = ""
    @State private var notice: String?
    @FocusState private var focused: Bool

    init(stage:StudyStage, original:String?, suggested:[String], successor:Bool, scheduled:String?, save:@escaping (String) throws -> Void) {
        self.stage = stage
        self.original = original
        self.suggested = suggested
        self.successor = successor
        self.scheduled = scheduled
        self.save = save
        _text = State(initialValue:original ?? "")
    }
    private var guidance: String {
        if successor {
            let start = scheduled.map { $0.replacingOccurrences(of:"-",with:"/") } ?? "次の学習日"
            return "\(start)からホームに表示します。今日の完了と進捗は変わりません。"
        }
        if original == nil { return "保存するとホームに反映されます。習得度は変わりません。" }
        return "途中の作業は同じタスクのまま更新します。別の作業に進むときは、今の作業を先に完了してください。"
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    Text(stage.number + "    " + stage.label + "    目安 \(stage.minutes)分")
                        .font(.subheadline.monospacedDigit()).foregroundStyle(DevStyle.accent)
                    Text(original == nil ? "次の作業を記録" : (successor ? "次回の作業を編集" : "続きから始める作業を編集"))
                        .font(.title2.weight(.light))
                    TextField("自分で入力するか、Codexの引き継ぎ文を貼り付ける", text:$text,axis:.vertical)
                        .textFieldStyle(.plain).lineLimit(3...7).focused($focused)
                        .font(.body).accessibilityIdentifier("study-action-input")
                    Divider()
                    if !suggested.isEmpty {
                        Text("学習記録・報告から選ぶ").font(.callout).foregroundStyle(DevStyle.muted)
                        ForEach(suggested,id:\.self) { value in
                            Button { text = value } label: {
                                Text(value).frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                                    .multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                            }.buttonStyle(ScopePressStyle()).foregroundStyle(DevStyle.accent)
                        }
                    }
                    Text(guidance)
                        .font(.callout).foregroundStyle(DevStyle.muted)
                    if let notice { Text(notice).font(.callout).foregroundStyle(DevStyle.accent) }
                }.padding(22).frame(maxWidth:680,alignment:.leading)
                .animation(reduced ? nil : ScopeMotion.detail,value:notice)
            }
            .background(DevStyle.bg)
            .foregroundStyle(DevStyle.ink)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("保存") {
                        do {
                            try save(stage.action(from:text))
                            dismiss()
                        } catch { notice = error.localizedDescription }
                    }.disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("study-action-save")
                }
            }
        }
        #if os(macOS)
        .frame(minWidth:420,idealWidth:530,minHeight:370,idealHeight:480)
        #endif
        .preferredColorScheme(.dark).tint(DevStyle.accent)
    }
}

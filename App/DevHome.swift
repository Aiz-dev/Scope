import SwiftUI

enum DevStyle {
    static let bg = Color(.sRGB, red: 18/255, green: 19/255, blue: 20/255, opacity: 1)
    static let side = Color(.sRGB, red: 25/255, green: 26/255, blue: 27/255, opacity: 1)
    static let panel = Color(.sRGB, red: 34/255, green: 35/255, blue: 36/255, opacity: 1)
    static let ink = Color(red: 237/255, green: 241/255, blue: 247/255)
    static let muted = Color(red: 156/255, green: 169/255, blue: 187/255)
    static let accent = Color(red: 182/255, green: 201/255, blue: 233/255)
    static let line = Color(.sRGB, red: 45/255, green: 46/255, blue: 48/255, opacity: 1)
    static let bar = Color(red: 142/255, green: 168/255, blue: 207/255)
    static let track = Color(.sRGB, red: 42/255, green: 43/255, blue: 45/255, opacity: 1)
}

struct DevHome: View {
    let compact: Bool
    let day: String
    let items: [TodayItem]
    let started: String?
    let start: (TodayItem) -> Void
    let toggle: (TodayItem) -> Void
    let memo: () -> Void
    let tasks: () -> Void
    let order: () -> Void
    let log: () -> Void
    var canOrder: Bool = true
    var routineStatus: String? = nil

    var editStage: (StudyStage, String?) -> Void = { _, _ in }
    var addTask: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var expandedDay: String?
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    // The three study periods are time guides. Only concrete tasks count.
    private var personal: [TodayItem] { items.filter { !$0.info.delegated } }
    // Explicit extra study stays actionable without changing today's three stages.
    private var daily: [TodayItem] { personal.filter { !$0.isAdditionalStudy } }
    var dailyProgress: (done:Int,total:Int) {
        let rows = daily
        return (rows.filter(\.done).count,rows.count)
    }
    var pending: [TodayItem] { personal.filter { !$0.done } }
    var completed: [TodayItem] { personal.filter(\.done) }
    private var next: TodayItem? { Today.next(in: personal, started: started) }
    private var finishedExtras: [TodayItem] { completed.filter { $0.info.stage == nil } }
    var schedule: [TodayItem] {
        personal.filter { !($0.info.time ?? "").isEmpty }
            .sorted { ($0.info.time ?? "") < ($1.info.time ?? "") }
    }

    private var dateParts: (date: String, weekday: String) {
        let formatter = TaskDraft.format("yyyy-MM-dd")
        guard let date = formatter.date(from: day) else { return (day, "") }
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = "MM.dd"
        let label = formatter.string(from: date)
        formatter.dateFormat = "EEEE"
        return (label, formatter.string(from: date))
    }

    var body: some View {
        GeometryReader { bounds in
            ScrollView { content(width: bounds.size.width) }
        }
        .background(DevStyle.bg)
    }

    // Both the scroll view and the isolated SwiftUI rendering use this layout.
    func content(width: CGFloat) -> some View {
        let width = min(width, 1490)
        let inset: CGFloat = width < 350 ? 16 : (compact || width < 600 ? 20 : (width < 940 ? 32 : 52))
        let gap: CGFloat = width < 940 ? 34 : 60
        let wide = !compact && width >= 720 * max(1, scale)
        let rightWidth = max(218, (width - inset * 2 - gap) * 0.29)
        return VStack(alignment: .leading, spacing: compact ? 14 : 28) {
            if wide {
                HStack(alignment: .top, spacing: gap) {
                    VStack(alignment: .leading, spacing: 24) {
                        heading
                        focus(wide: true)
                        actions
                    }
                    VStack(alignment: .leading, spacing: 32) {
                        overview(wide: true)
                        timetable
                    }
                    .frame(width: rightWidth, alignment: .leading)
                    .padding(.top, 12)
                }
            } else {
                heading
                overview(wide: false)
                focus(wide: false)
                actions
                if routineStatus == nil { carryNote }
                timetable
            }
            shortcuts
        }
        .padding(.horizontal, inset)
        .padding(.top, compact ? 12 : 31)
        .padding(.bottom, compact ? 24 : 44)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: width, alignment: .topLeading)
        .foregroundStyle(DevStyle.ink)
        .buttonStyle(ScopePressStyle())
        .animation(reduced ? nil : ScopeMotion.row, value: pending.map(\.scopedID))
        .animation(reduced ? nil : ScopeMotion.row, value: completed.map(\.scopedID))
        .animation(reduced ? nil : ScopeMotion.disclosure, value: expandedDay)
        .background(DevStyle.bg)
    }

    private func font(_ size: CGFloat, _ weight: Font.Weight = .light) -> Font {
        .system(size: size * scale, weight: weight)
    }

    private var rule: some View { Rectangle().fill(DevStyle.line).frame(height: 1) }

    private var heading: some View {
        let title = Text("今日の開発")
            .font(font(compact ? 28 : 37))
            .accessibilityAddTraits(.isHeader)
        let parts = dateParts
        let date = VStack(alignment: .trailing, spacing: 1) {
            Text(parts.date).font(font(compact ? 22 : 36, .thin).monospacedDigit())
            Text(parts.weekday).font(font(compact ? 11 : 13)).foregroundStyle(DevStyle.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day + " " + parts.weekday)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) { title.fixedSize(); Spacer(minLength: 8); date.fixedSize() }
            VStack(alignment: .leading, spacing: 8) { title; date }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(font(compact ? 17 : 21)).accessibilityAddTraits(.isHeader)
    }

    private var carryNote: some View {
        Text("未完了の学習作業は次の学習日へ")
            .font(font(compact ? 12 : 13))
            .foregroundStyle(DevStyle.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func progress(wide: Bool) -> some View {
        let (done,total) = dailyProgress
        return HStack(alignment: .firstTextBaseline, spacing: wide ? 9 : 5) {
            Text("\(done)").scopeNumber(done)
            Text("/").foregroundStyle(DevStyle.muted)
            Text("\(total)").scopeNumber(total)
        }
        .font(font(wide ? 39 : 22, .thin))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今日の進捗")
        .accessibilityValue("\(total)件中\(done)件完了")
    }

    private func goal(wide: Bool) -> some View {
        let minutes = StudyStage.allCases.reduce(0) { $0 + $1.minutes }
        return HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("\(minutes)").font(font(wide ? 76 : 46, .thin)).scopeNumber(minutes)
            Text("分").font(font(wide ? 23 : 17))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("学習時間の目安")
        .accessibilityValue("\(minutes)分")
    }

    private var periods: some View {
        HStack(spacing: 5) {
            ForEach(StudyStage.allCases) { stage in
                let rows = daily.filter { $0.info.stage == stage }
                let done = rows.filter(\.done).count
                VStack(spacing: 6) {
                    ScopeProgressBar(done: done, total: rows.count, color: DevStyle.accent)
                        .frame(height: 2)
                        .overlay(Capsule().fill(DevStyle.accent.opacity(0.58)))
                    Text("\(stage.minutes)").font(font(compact ? 12 : 14).monospacedDigit())
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(stage.label + "の目安")
                .accessibilityValue("\(stage.minutes)分")
            }
        }
    }

    @ViewBuilder private func overview(wide: Bool) -> some View {
        let label = Text("今日の学習目標").font(font(compact ? 15 : 17))
        if wide {
            if let routineStatus {
                Text(routineStatus).font(font(16)).foregroundStyle(DevStyle.muted)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    label
                    goal(wide: true)
                    periods
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("進捗").font(font(16))
                progress(wide: true)
                ScopeProgressBar(done: dailyProgress.done, total: dailyProgress.total, color: DevStyle.accent)
                    .frame(height: 2)
                if routineStatus == nil { carryNote.padding(.top, 5) }
            }
        } else if let routineStatus {
            ViewThatFits(in: .horizontal) {
                HStack { Text(routineStatus).fixedSize(); Spacer(); progress(wide: false).fixedSize() }
                VStack(alignment: .leading, spacing: 6) { Text(routineStatus); progress(wide: false) }
            }
            .font(font(15))
        } else {
            VStack(alignment: .leading, spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        label.fixedSize()
                        goal(wide: false).fixedSize()
                        Spacer(minLength: 0)
                        progress(wide: false).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        label
                        ViewThatFits(in: .horizontal) {
                            HStack { goal(wide: false).fixedSize(); Spacer(); progress(wide: false).fixedSize() }
                            VStack(alignment: .leading) { goal(wide: false); progress(wide: false) }
                        }
                    }
                }
                periods
            }
        }
    }

    @ViewBuilder private func focus(wide: Bool) -> some View {
        if let item = next {
            let active = started == item.scopedID
            let label = Text(active ? "取り組み中" : "次の作業")
                .font(font(compact ? 13 : 15)).foregroundStyle(DevStyle.accent)
            let action = Button {
                if active { toggle(item) } else { start(item) }
            } label: {
                Text(active ? "完了して次へ" : "始める")
                    .font(font(16)).foregroundStyle(DevStyle.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier(active ? "scope-home-complete" : "scope-home-start")
            .accessibilityHint(item.title)
            let title = Text(item.title).font(font(16))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    if wide {
                        HStack(spacing: 10) {
                            label.fixedSize()
                            Text("—").foregroundStyle(DevStyle.muted)
                            Text(item.title).font(font(15)).fixedSize()
                            Spacer(minLength: 0)
                            if let minutes = item.info.minutes { Text("\(minutes)分").font(font(15)).fixedSize() }
                            action.fixedSize()
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        label
                        if scale > 1.25 {
                            title
                            action
                        } else {
                            HStack(spacing: 12) {
                                title.frame(maxWidth: .infinity, alignment: .leading)
                                action.fixedSize()
                            }
                        }
                    }
                }
                if let detail = item.info.detail, !detail.isEmpty {
                    Text(detail).font(font(13)).foregroundStyle(DevStyle.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .contentTransition(reduced ? .identity : .opacity)
            .animation(reduced ? nil : ScopeMotion.press, value: started)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !completed.isEmpty {
            Text("今日のタスクはすべて完了しました")
                .font(font(compact ? 16 : 19)).foregroundStyle(DevStyle.accent)
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: compact ? 13 : 22) {
            if routineStatus == nil || personal.contains(where: { $0.info.stage != nil }) {
                sectionTitle("今日のToDo")
                VStack(alignment: .leading, spacing: compact ? 12 : 19) {
                    ForEach(StudyStage.allCases) { stage in
                        let rows = daily.filter { $0.info.stage == stage }
                        if rows.isEmpty {
                            if routineStatus == nil { emptyStage(stage) }
                        } else {
                            ForEach(rows, id: \.scopedID) { item in
                                studyRow(item, stage: stage)
                            }
                        }
                    }
                }
                rule.padding(.vertical, compact ? 3 : 6)
            }
            let additional = personal.filter(\.isAdditionalStudy)
            if !additional.isEmpty {
                VStack(alignment:.leading, spacing:8) {
                    sectionTitle("追加の学習")
                    Text("今日の進捗には含めません").font(font(13)).foregroundStyle(DevStyle.muted)
                    ForEach(additional,id:\.scopedID) { item in
                        if let stage = item.info.stage { studyRow(item,stage:stage) }
                    }
                }
                rule
            }
            extras
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func status(_ item: TodayItem) -> String? {
        if item.done { return "完了" }
        if item.scopedID == started { return "取り組み中" }
        let continued = item.info.continuationDay.map { $0 < day } ?? false
        if next?.scopedID == item.scopedID { return continued ? "続きから" : "次の作業" }
        return continued ? "続きから" : nil
    }

    private func stageHeading(_ stage: StudyStage, status: String?) -> some View {
        let label = Text(stage.number + "   " + stage.label + "   \(stage.minutes)分")
            .font(font(compact ? 13 : 16).monospacedDigit())
        return ViewThatFits(in: .horizontal) {
            if let status {
                let note = Text(status).font(font(compact ? 12 : 13)).foregroundStyle(DevStyle.accent)
                HStack(spacing: 14) { label.fixedSize(); note.fixedSize() }
                VStack(alignment: .leading, spacing: 4) { label; note }
            } else {
                label
            }
        }
    }

    private func emptyStage(_ stage: StudyStage) -> some View {
        Button { editStage(stage, nil) } label: {
            VStack(alignment: .leading, spacing: 4) {
                stageHeading(stage, status: nil).foregroundStyle(DevStyle.muted)
                Text("次の作業を記録").font(font(compact ? 15 : 16)).foregroundStyle(DevStyle.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .padding(.leading, compact ? 44 : 52)
            .contentShape(Rectangle())
        }
        .multilineTextAlignment(.leading)
        .accessibilityIdentifier("scope-home-record-" + stage.number)
    }

    private func studyRow(_ item: TodayItem, stage: StudyStage) -> some View {
        HStack(alignment: .top, spacing: compact ? 0 : 8) {
            check(item)
            Button { editStage(stage, item.done ? item.nextStudyID : item.scopedID) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    if item.isAdditionalStudy {
                        Text([stage.label,status(item)].compactMap { $0 }.joined(separator:"　"))
                            .font(font(13)).foregroundStyle(DevStyle.muted)
                    } else {
                        stageHeading(stage, status: status(item))
                    }
                    Text(item.title).font(font(compact ? 15 : 16))
                        .strikethrough(item.done)
                        .foregroundStyle(item.done ? DevStyle.muted : DevStyle.ink)
                    if item.canRecordSuccessor && routineStatus == nil {
                        if let date = item.nextStudyDay, item.nextStudyID != nil {
                            Text("\(date.suffix(5).replacingOccurrences(of:"-",with:"/")) の作業を編集")
                                .font(font(13)).foregroundStyle(DevStyle.accent)
                        } else if item.nextStudyID != nil {
                            Text("未完了の作業を編集").font(font(13)).foregroundStyle(DevStyle.accent)
                        } else {
                            Text("次の作業を記録").font(font(13)).foregroundStyle(DevStyle.accent)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 44)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .multilineTextAlignment(.leading)
            .accessibilityIdentifier(item.isAdditionalStudy ? "scope-home-extra-" + item.scopedID : "scope-home-edit-" + stage.number)
            .disabled(routineStatus != nil || (item.done && !item.canRecordSuccessor))
            .accessibilityHint(item.done ? (item.nextStudyID == nil ? "次の学習日の作業を記録します" : "引き継ぐ作業を編集します") : "作業を編集して引き継ぎます")
        }
        .transition(ScopeMotion.item(reduced: reduced))
    }

    private func check(_ item: TodayItem) -> some View {
        Button { toggle(item) } label: {
            Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                .font(font(compact ? 18 : 20))
                .foregroundStyle(item.done ? DevStyle.accent : DevStyle.ink)
                .contentTransition(reduced ? .identity : .opacity)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .disabled(item.done && item.nextStudyID != nil)
        .accessibilityLabel(item.title)
        .accessibilityValue(item.done ? "完了" : "未完了")
        .accessibilityHint(item.nextStudyID != nil ? "次回分を登録済みです" : (item.done ? "完了を取り消します" : "完了にします"))
        .accessibilityIdentifier("scope-home-task-\(item.id.uuidString)")
    }

    private var extras: some View {
        let other = pending.filter { $0.info.stage == nil }
        let manual = other.filter { $0.activity != .agentic && !$0.isRoutine }
        let projectRoutines = other.filter { $0.activity != .agentic && $0.isRoutine }
        let agentic = other.filter { $0.activity == .agentic }
        return VStack(alignment: .leading, spacing: 4) {
            sectionTitle("単発タスク").padding(.bottom, 4)
            ForEach(manual, id: \.scopedID) { taskRow($0) }
            link("タスクを追加", icon: "plus", action: addTask)
                .accessibilityIdentifier("scope-home-add-task")
            if !agentic.isEmpty {
                sectionTitle(DevActivity.agentic.rawValue).padding(.top, 12)
                ForEach(agentic, id: \.scopedID) { taskRow($0) }
            }
            if !projectRoutines.isEmpty {
                sectionTitle("案件の日課").padding(.top, 12)
                ForEach(projectRoutines, id: \.scopedID) { taskRow($0) }
            }
            if !finishedExtras.isEmpty {
                finishedButton.transition(ScopeMotion.item(reduced: reduced))
                if expandedDay == day {
                    ForEach(finishedExtras, id: \.scopedID) { taskRow($0) }
                }
            }
        }
    }

    private func taskRow(_ item: TodayItem) -> some View {
        var parts: [String] = []
        if !item.isPersonal { parts.append(item.project.name) }
        if let activity = item.activity, !parts.contains(activity.rawValue),
           activity != .agentic || item.done { parts.append(activity.rawValue) }
        if let duration = item.info.minutes { parts.append("\(duration)分") }
        if let deadline = item.info.deadline { parts.append("期限 " + deadline) }
        if let state = status(item), !item.done { parts.append(state) }
        let note = parts.joined(separator: "  ·  ")
        return Button { toggle(item) } label: {
            HStack(spacing: compact ? 0 : 8) {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(font(compact ? 18 : 20))
                    .foregroundStyle(item.done ? DevStyle.accent : DevStyle.ink)
                    .frame(minWidth: 44, minHeight: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title).font(font(16)).strikethrough(item.done)
                        .foregroundStyle(item.done ? DevStyle.muted : DevStyle.ink)
                    if !note.isEmpty {
                        Text(note).font(font(12)).foregroundStyle(DevStyle.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .accessibilityValue(item.done ? "完了" : "未完了")
        .accessibilityHint(item.done ? "完了を取り消します" : "完了にします")
        .accessibilityIdentifier("scope-home-task-\(item.id.uuidString)")
        .transition(ScopeMotion.item(reduced: reduced))
    }

    private var finishedButton: some View {
        let expanded = expandedDay == day
        let count = finishedExtras.count
        return Button(action: { expandedDay = expanded ? nil : day }) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").accessibilityHidden(true)
                Text("完了済み  \(count)件").scopeNumber(count)
                Image(systemName: "chevron.down").font(font(10))
                    .rotationEffect(.degrees(expanded ? 180 : 0)).accessibilityHidden(true)
            }
            .font(font(13))
            .foregroundStyle(DevStyle.muted)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("完了済み \(count)件")
        .accessibilityValue(expanded ? "展開中" : "閉じています")
        .accessibilityHint(expanded ? "完了済みの一覧を閉じます" : "一覧を開くと完了を取り消せます")
        .accessibilityIdentifier("scope-home-finished")
    }

    @ViewBuilder private var timetable: some View {
        if !schedule.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                sectionTitle("予定")
                ForEach(schedule, id: \.scopedID) { item in
                    let layout = scale > 1.4
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
                    layout {
                        Text(item.info.time ?? "")
                            .font(font(16).monospacedDigit())
                            .foregroundStyle(DevStyle.accent)
                        Text(item.title).font(font(14)).strikethrough(item.done)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(item.done ? "完了" : "未完了")
                    .foregroundStyle(item.done ? DevStyle.muted : DevStyle.ink)
                    .animation(reduced ? nil : ScopeMotion.row, value: item.done)
                }
            }
        }
    }

    private func link(_ text: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(font(15)).accessibilityHidden(true)
                Text(text).font(font(compact ? 14 : 15))
            }
            .foregroundStyle(DevStyle.accent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
    }

    private var shortcuts: some View {
        let messages = HStack(spacing: 18) {
            link("メモを書く", icon: "square.and.pencil", action: memo)
                .accessibilityIdentifier("scope-home-memo")
            link("開発ログを書く", icon: "note.text", action: log)
                .accessibilityIdentifier("scope-general-log")
        }
        let list = HStack(spacing: 18) {
            link("タスク一覧", icon: "checklist", action: tasks)
            if canOrder { link("案件の順番", icon: "arrow.up.arrow.down", action: order) }
        }
        return VStack(alignment: .leading, spacing: 8) {
            rule
            ViewThatFits(in: .horizontal) {
                HStack { list.fixedSize(); Spacer(minLength: 16); messages.fixedSize() }
                VStack(alignment: .leading, spacing: 0) { list; messages }
            }
        }
    }
}

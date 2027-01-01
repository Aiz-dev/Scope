import SwiftUI

struct LearningPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let entries: [LearningEntry]
    let save: (LearningEntry) throws -> Void
    let report: () -> Void
    let tasks: () -> Void
    let addToday: (String, String?) throws -> Void
    let deleted: [LearningEntry]
    let change: (LearningChange) throws -> Void
    var day: String = TaskDraft.format("yyyy-MM-dd").string(from:Date())
    var openingAllowed: Bool? = nil
    var routineStatus: String? = nil
    var plannedLesson: TodayItem? = nil
    var firstLessonIsToday = false
    @State private var correcting: LearningEntry?
    @State private var deleting: LearningEntry?
    @State private var message: String?

    @State private var editing: LearningEntry?
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        GeometryReader { space in
            ScrollView { content(width: space.size.width) }
        }
        .background(DevStyle.bg)
        .sheet(item: $editing) { initial in
            LearningEditor(initial: initial, save: save)
        }
        .sheet(item: $correcting) { original in
            LearningEditor(initial:original, correcting:true,
                           unitLocked:original.revises != nil || entries.contains { $0.revises == original.id }) { updated in
                try change(.edit(original,updated))
            }
        }
        .alert("Scope", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("閉じる") { message = nil }
        } message: { Text(message ?? "") }
    }

    func content(width: CGFloat) -> some View {
        let width = min(width, 1490)
        let compact = width < 600
        let inset: CGFloat = compact ? 20 : (width < 940 ? 32 : 52)
        let gap: CGFloat = width < 940 ? 34 : 58
        let wide = width >= 715 * max(scale, 1)
        let summary = LearningSummary(entries)
        let phase = LearningPlan.phase(on: day)
        return VStack(alignment: .leading, spacing: compact ? 22 : 32) {
            heading(compact: compact, phase: phase)
            if wide {
                HStack(alignment: .top, spacing: gap) {
                    VStack(alignment: .leading, spacing: 28) {
                        action(summary, phase: phase, compact: false)
                        themes(summary)
                    }
                    VStack(alignment: .leading, spacing: 32) {
                        progress(summary)
                        curriculum(summary)
                    }.frame(width: max(248, (width - inset * 2 - gap) * 0.36), alignment: .leading)
                }
            } else {
                action(summary, phase: phase, compact: true)
                themes(summary)
                progress(summary)
                curriculum(summary)
            }
        }
        .padding(.horizontal, inset)
        .padding(.top, compact ? 22 : 31)
        .padding(.bottom, compact ? 24 : 44)
        .frame(width: width, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(DevStyle.ink)
        .tint(DevStyle.accent)
        .buttonStyle(ScopePressStyle())
        .background(DevStyle.bg)
    }

    private func heading(compact: Bool, phase: LearningPlan.Phase) -> some View {
        let title = VStack(alignment: .leading, spacing: 8) {
            Text("2026.12.27 – 2027.06.30　\(phase.rawValue)")
                .font(.subheadline.monospacedDigit()).foregroundStyle(DevStyle.muted)
            Text("JS・TS 体系学習")
                .font(.system(size: (compact ? 29 : 36) * scale, weight: .light))
                .accessibilityAddTraits(.isHeader)
        }
        let reportButton = Button(action: report) {
            Label("報告を取り込む", systemImage: "text.badge.plus")
                .foregroundStyle(DevStyle.accent).frame(minHeight: 44)
        }.accessibilityIdentifier("learning-import")
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom) { title.fixedSize(); Spacer(minLength: 20); reportButton.fixedSize() }
            VStack(alignment: .leading, spacing: 2) { title; reportButton }
        }
    }

    private func addToToday(_ title: String, unitID: String?) -> some View {
        let registered = firstLessonIsToday && unitID == LearningPlan.firstUnit && StudyStage.theory.matchesFirst(title)
        return Button {
            if registered {
                tasks()
                return
            }
            do {
                try addToday(title, unitID)
                message = "今日のタスクに反映しました。\n" + title
            } catch {
                message = error.localizedDescription
            }
        } label: {
            Label(registered ? "今日のタスクに追加済み" : "今日のタスクに追加",
                  systemImage: registered ? "checkmark.circle" : "plus.circle")
                .foregroundStyle(DevStyle.accent).frame(minHeight: 44)
        }
        .accessibilityIdentifier("learning-today-" + (unitID ?? "theme"))
        .accessibilityHint(registered ? "登録済みの作業をタスク一覧で確認します" : title)
    }

    private func action(_ summary: LearningSummary, phase: LearningPlan.Phase, compact: Bool) -> some View {
        let next = summary.latest.first { !$0.next.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let rest = phase == .rest || (routineStatus != nil && phase != .before)
        let opening = !rest && (openingAllowed ?? DevData(learning:entries).shouldOfferFirstLesson(on:day,in:.init()))
        let focus = opening ? summary.record(for:LearningPlan.units[0]) : summary.actionFocus(planned:plannedLesson)
        let planned = focus == nil && !opening ? plannedLesson : nil
        let unit = planned?.info.theme.flatMap { LearningPlan.unit($0) }
        let title = rest ? (phase == .rest ? "1月10日まで休養" : routineStatus ?? "学習は休養日")
            : opening ? LearningPlan.firstTheme
            : focus?.theme ?? unit?.taskTitle ?? planned?.title ?? "学ぶテーマを記録する"
        let detail = rest ? (phase == .rest ? "第2週は1月11日から。休んだ分を翌日に詰め込む必要はありません。" : "次の学習日に続きを再開できます。")
            : opening ? StudyStage.theory.initial
            : next?.next ?? (planned == nil ? "次に取り組む具体的な作業を記録してください。" : "今日のタスクに登録済みです。")
        let add = Button(action: {
            if opening {
                editing = focus?.revision() ?? LearningPlan.units[0].draft()
            } else {
                editing = rest ? LearningEntry() : focus?.revision() ?? unit?.draft() ?? LearningEntry()
            }
        }) {
            Label(opening ? "U01を記録" : (focus == nil || rest ? "学習を記録" : "記録を追記"), systemImage: "pencil")
                .padding(.horizontal, 16).frame(minHeight: 44)
                .foregroundStyle(DevStyle.bg).background(DevStyle.accent, in: RoundedRectangle(cornerRadius: 8))
        }.accessibilityIdentifier("learning-action")
        let openTasks = Button(action: tasks) {
            Label("タスクを見る", systemImage: "checklist").frame(minHeight: 44).foregroundStyle(DevStyle.accent)
        }
        return VStack(alignment: .leading, spacing: compact ? 12 : 18) {
            Text(rest ? "休養期間" : opening ? "次に学ぶテーマ　／　U01" : next != nil || planned != nil ? "次にやること" : "学習テーマ")
                .foregroundStyle(DevStyle.muted).font(.subheadline)
            Text(title).font(.system(size: (compact ? 22 : 28) * scale, weight: .light))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(detail).foregroundStyle(DevStyle.accent).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            if opening {
                Text("教材　JS Primer「JavaScriptとは」")
                    .font(.subheadline).foregroundStyle(DevStyle.muted).fixedSize(horizontal: false, vertical: true)
                addToToday(StudyStage.theory.initial, unitID: LearningPlan.firstUnit)
            } else if !rest, let next {
                addToToday(next.next, unitID: next.unit?.id)
            }
            ViewThatFits(in: .horizontal) {
                HStack { add.fixedSize(); Spacer(minLength: 14); openTasks.fixedSize() }
                VStack(alignment: .leading, spacing: 4) { add; openTasks }
            }
        }
        .padding(compact ? 18 : 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DevStyle.panel, in: RoundedRectangle(cornerRadius: 11))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 18 * scale, weight: .light)).accessibilityAddTraits(.isHeader)
    }

    private func progress(_ summary: LearningSummary) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionTitle("テーマ別の進捗")
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(summary.latest.count)").font(.system(size: 52 * scale, weight: .light)).scopeNumber(summary.latest.count)
                Text("テーマ").font(.body).foregroundStyle(DevStyle.muted)
            }.monospacedDigit().accessibilityElement(children: .combine)
            if summary.latest.contains(where: { $0.state != nil }) {
                Text("定着確認済み　\(summary.retained)件").scopeNumber(summary.retained)
                    .font(.subheadline.monospacedDigit()).foregroundStyle(DevStyle.accent)
            }
            ForEach(summary.axes, id: \.label) { axis in
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(axis.label)
                        Spacer(minLength: 8)
                        Text(axis.known == 0 ? "未確認" : "\(axis.achieved) / \(axis.known)")
                            .font(.body.monospacedDigit()).foregroundStyle(DevStyle.accent)
                            .scopeNumber(axis.achieved)
                            .animation(ScopeMotion.Phase.progress.animation(reduced: reduced), value: axis.known)
                    }
                    ScopeProgressBar(done: axis.achieved, total: axis.known, color: DevStyle.bar)
                        .frame(height: 4)
                }.accessibilityElement(children: .combine)
            }
            Text("分母は項目ごとに確認できたテーマ数です。AIのみの作業は除きます。")
                .font(.subheadline).foregroundStyle(DevStyle.muted).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func apply(_ operation: LearningChange) {
        do {
            try change(operation)
            ScopeMotion.feedback()
        } catch { message = error.localizedDescription }
    }

    private func recordActions(_ row: LearningEntry) -> some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:24) {
                Button { correcting = row } label: {
                    Label("編集",systemImage:"pencil").frame(minHeight:44).foregroundStyle(DevStyle.accent)
                }.accessibilityIdentifier("learning-correct-" + row.id.uuidString)
                Button(role:.destructive) { deleting = row } label: {
                    Label("削除",systemImage:"trash").frame(minHeight:44)
                }.accessibilityIdentifier("learning-delete-" + row.id.uuidString)
            }
            .disabled(deleting == row)
            if let pending = deleting, pending == row {
                VStack(alignment:.leading,spacing:8) {
                    Text("「\(pending.theme)」のこの1件を集計から外します。報告原文は残り、「削除した記録」から復元できます。")
                        .font(.callout).foregroundStyle(DevStyle.muted)
                        .fixedSize(horizontal:false,vertical:true)
                    HStack(spacing:18) {
                        Button { deleting = nil } label: {
                            Text("キャンセル").frame(minHeight:44).foregroundStyle(DevStyle.accent)
                        }.accessibilityIdentifier("learning-keep-" + row.id.uuidString)
                        Button(role:.destructive) {
                            guard deleting == pending else { return }
                            deleting = nil
                            apply(.delete(pending))
                        } label: {
                            Text("この記録を削除").frame(minHeight:44).foregroundStyle(.red)
                        }.accessibilityIdentifier("learning-confirm-" + row.id.uuidString)
                    }
                    .multilineTextAlignment(.leading)
                }
                .transition(ScopeMotion.item(reduced:reduced))
            }
        }
        .animation(ScopeMotion.Phase.row.animation(reduced:reduced),value:deleting == row)
        .onDisappear { if deleting?.id == row.id { deleting = nil } }
        .onChange(of:row) { _ in if deleting?.id == row.id { deleting = nil } }
    }

    @ViewBuilder private var recycleBin: some View {
        if !deleted.isEmpty {
            DisclosureGroup("削除した記録　\(deleted.count)件") {
                Text("復元した記録は元の位置に戻ります。各テーマの最新の有効な記録で進捗を計算します。")
                    .font(.callout).foregroundStyle(DevStyle.muted)
                    .fixedSize(horizontal:false,vertical:true).padding(.vertical,6)
                ForEach(deleted) { row in
                    VStack(alignment:.leading,spacing:8) {
                        Text([row.unitID,row.theme].filter { !$0.isEmpty }.joined(separator:"　"))
                            .font(.body).fixedSize(horizontal:false,vertical:true)
                        if let date = row.deletedAt {
                            Text("削除　" + date.formatted(date:.numeric,time:.standard))
                                .font(.caption.monospacedDigit()).foregroundStyle(DevStyle.muted)
                        }
                        details(row)
                        Button { apply(.restore(row)) } label: {
                            Label("復元",systemImage:"arrow.uturn.backward")
                                .foregroundStyle(DevStyle.accent).frame(minHeight:44)
                        }.accessibilityIdentifier("learning-restore-" + row.id.uuidString)
                        DevStyle.line.frame(height:1)
                    }.padding(.vertical,8)
                        .transition(ScopeMotion.item(reduced:reduced))
                }
            }
            .disclosureGroupStyle(RecordDisclosureStyle(identifier: "learning-deleted"))
            .transition(ScopeMotion.item(reduced:reduced))
        }
    }

    private func themes(_ summary: LearningSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionTitle("学習の記録")
                Spacer(minLength: 10)
                Button(action: { editing = LearningEntry() }) {
                    Label("新規", systemImage: "plus").frame(minHeight: 44).foregroundStyle(DevStyle.accent)
                }.accessibilityIdentifier("learning-add")
            }
            if summary.latest.isEmpty {
                Text("まだ記録はありません。テーマ名だけでも登録できます。")
                    .foregroundStyle(DevStyle.muted).lineSpacing(4)
            }
            recycleBin
            ForEach(summary.histories, id: \.last?.id) { history in
                if let entry = history.last {
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 14) {
                            details(entry)
                            if !entry.next.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                addToToday(entry.next, unitID: entry.unit?.id)
                            }
                            Button { editing = entry.revision() } label: {
                                Label("記録を追記", systemImage: "plus")
                                    .foregroundStyle(DevStyle.accent).frame(minHeight: 44)
                            }
                            recordActions(entry)
                            if history.count > 1 {
                                DisclosureGroup("以前の記録　\(history.count - 1)件") {
                                    ForEach(history.dropLast().reversed()) { old in
                                        VStack(alignment: .leading, spacing: 10) {
                                            Text(old.theme).font(.body)
                                            details(old)
                                            recordActions(old)
                                            DevStyle.line.frame(height: 1)
                                        }.padding(.vertical, 8)
                                    }
                                }
                                .disclosureGroupStyle(RecordDisclosureStyle(identifier: "learning-history-" + entry.id.uuidString))
                            }
                        }.padding(.vertical, 8)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.theme).font(.body).fixedSize(horizontal: false, vertical: true)
                            Text([entry.unitID, entry.state?.rawValue ?? "状態未確認", entry.practice]
                                .filter { !$0.isEmpty }.joined(separator: "　"))
                                .font(recordFont(13)).foregroundStyle(DevStyle.muted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .disclosureGroupStyle(RecordDisclosureStyle(identifier: "learning-record-" + entry.id.uuidString))
                    .transition(ScopeMotion.item(reduced: reduced))
                    DevStyle.line.frame(height: 1)
                }
            }
        }
        .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: summary.latest.map(\.id))
        .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: deleted.map(\.id))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func recordFont(_ points: CGFloat) -> Font {
        #if os(macOS)
        return .system(size: points * scale, weight: .light)
        #else
        return .subheadline
        #endif
    }

    private func details(_ entry: LearningEntry) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            if let chapter = entry.chapter { Text("第\(chapter)章　" + entry.material) }
            else if !entry.material.isEmpty { Text(entry.material) }
            if !entry.practice.isEmpty { Text("関連する実践　" + entry.practice) }
            Text("学習状態　" + (entry.state?.rawValue ?? "未確認"))
            if let attained = entry.attainedDay, !attained.isEmpty { Text("自力到達日　" + attained) }
            if entry.state == .retained { Text("定着確認日　" + entry.reviewDay) }
            if (try? entry.validate()) == nil {
                Text("以前の記録です。現在の条件を満たすまで集計には含めません。").foregroundStyle(DevStyle.muted)
            }
            Text("履修　\(entry.attendance.rawValue)　\(entry.studiedDay)")
            Text("復習　\(entry.review.rawValue)　\(entry.reviewDay)")
            proof("理解", entry.understanding)
            proof("コード読解", entry.reading)
            proof("自力実装", entry.implementation)
            proof("技術的判断力", entry.judgment)
            if entry.retention != .init() { proof("後日の確認", entry.retention) }
            if !entry.next.isEmpty { Text("次にやること　" + entry.next).foregroundStyle(DevStyle.accent) }
        }.font(recordFont(14)).monospacedDigit().frame(maxWidth: .infinity, alignment: .leading)
    }

    private func proof(_ name: String, _ value: LearningEntry.Evidence) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name + "　" + (value.result?.rawValue ?? "正誤未確認") + "　" + value.level.rawValue)
            if !value.note.isEmpty { Text(value.note).font(recordFont(13)).foregroundStyle(DevStyle.muted) }
        }
    }

    private func unitRow(_ unit: LearningPlan.Unit, summary: LearningSummary) -> some View {
        let record = summary.record(for: unit)
        let next = record?.next.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(unit.id).foregroundStyle(DevStyle.accent).monospacedDigit()
                Text(unit.required ? "必修" : "発展")
                Spacer(minLength: 4)
                Text("\(unit.minutes)分").monospacedDigit()
            }.font(.subheadline)
            Text(unit.title).fixedSize(horizontal: false, vertical: true)
            Text(summary.state(for: unit)?.rawValue ?? "状態未確認").foregroundStyle(DevStyle.accent)
            Text("必須能力　" + unit.skillNames).font(.subheadline).foregroundStyle(DevStyle.muted)
            if !next.isEmpty { Text("次の作業　" + next).font(.subheadline) }
            Button {
                editing = record?.revision() ?? unit.draft()
            } label: {
                Label(record == nil ? "学習を記録" : "記録を追記", systemImage: "pencil")
                    .frame(minHeight: 44).foregroundStyle(DevStyle.accent)
            }.accessibilityIdentifier("learning-edit-" + unit.id)
            addToToday(!next.isEmpty ? next : (record == nil ? unit.action : unit.taskTitle), unitID: unit.id)
            DevStyle.line.frame(height: 1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func curriculum(_ summary: LearningSummary) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            sectionTitle("学習計画　v1.0")
            Text("全10章　必修\(LearningPlan.required)単元・発展\(LearningPlan.advanced)単元").monospacedDigit()
            Text("未着手の単元は未履修です。タスクを完了しても習熟度は変わりません。")
                .font(.subheadline).foregroundStyle(DevStyle.muted)
            Text(LearningPlan.materials.joined(separator: "  /  ")).foregroundStyle(DevStyle.muted)
            ForEach(LearningPlan.chapters.indices, id: \.self) { index in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(LearningPlan.units.filter { $0.chapter == index + 1 }) { unit in
                            unitRow(unit, summary: summary)
                        }
                    }.padding(.vertical, 8)
                } label: {
                    Text("第\(index + 1)章　" + LearningPlan.chapters[index])
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }.accessibilityIdentifier("learning-chapter-\(index + 1)")
            }
            DisclosureGroup("週ごとの進め方") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("12/27〜1/3　第1週　U01・U02・U03前半")
                    Text("1/4〜10　休養")
                    Text("1/11〜17　第2週　U03後半・U04")
                    Text("1/18以降　通常週")
                    Text("通常は20週。週90分×6回で計9時間、目安は10時間です。")
                    Text("体系学習30分・実践40分・復習と記録20分。学校・英検・体調に合わせて調整し、翌日に詰め込みません。")
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
            }
            DisclosureGroup("学習の範囲と記録先") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("TS体系学習 with Codexでは講義・文法・演習・理解度テストを扱います。")
                    Text("体系開発実践学習 with Codexは01-ToDoなどの自力実装、Agentic CodingはAIへの開発委任と自動検証です。")
                    Text("Dev Pathは一旦終了し、既存のPython版は維持します。")
                    Text("正式カリキュラムv1.0の必修は60時間、発展は任意の8時間です。学習の詳細はCodex側のprogress.mdで管理します。")
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
            }
            Text("体系学習の確定記録と履歴を手動で同期できます。自由テーマと根拠の文章はこの端末に残ります。progress.mdへの自動書き戻しはありません。")
                .font(.subheadline).foregroundStyle(DevStyle.muted)
        }.lineSpacing(3)
    }
}

// Only the header is a button. The expanded content has its own controls.
private struct RecordDisclosureStyle: DisclosureGroupStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let identifier: String

    #if os(macOS)
    @available(macOS 14, *)
    private struct HeaderFocus: ViewModifier {
        private enum Ring { case system, hidden, restored }
        @FocusState private var focused: Bool
        @State private var ring = Ring.system
        let toggle: () -> Void

        func body(content: Content) -> some View {
            content.focusable()
                .focused($focused)
                .focusEffectDisabled(ring != .system)
                .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in ring = .hidden })
                .onChange(of: focused) { if !focused { ring = .system } }
                // AppKit redraws its ring on focus changes. A key after a click stays on the same row.
                .overlay {
                    if focused && ring == .restored {
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                            .padding(-1.5)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .onKeyPress(keys: [.space, .return], phases: .down) { key in
                    guard key.modifiers.isEmpty else { return .ignored }
                    if ring == .hidden { ring = .restored }
                    toggle()
                    return .handled
                }
        }
    }
    #endif

    func makeBody(configuration: Configuration) -> some View {
        let arrow = Image(systemName: "chevron.right")
            .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
            .accessibilityHidden(true)
        func toggle() {
            withAnimation(ScopeMotion.Phase.disclosure.animation(reduced: reduced)) {
                configuration.isExpanded.toggle()
            }
        }
        let header = Button(action: toggle) {
            HStack(spacing: 6) {
                #if os(macOS)
                arrow.font(.system(size: 10, weight: .light))
                #endif
                configuration.label
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                #if os(iOS)
                arrow.font(.body.weight(.light)).foregroundStyle(DevStyle.accent)
                #endif
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(identifier)
        .accessibilityValue(configuration.isExpanded ? "展開中" : "折りたたみ中")

        return VStack(alignment: .leading, spacing: 4) {
            #if os(macOS)
            if #available(macOS 14, *) {
                header.modifier(HeaderFocus(toggle: toggle))
            } else {
                header
            }
            #else
            header
            #endif
            if configuration.isExpanded {
                configuration.content.transition(ScopeMotion.item(reduced: reduced))
            }
        }
    }
}

private struct LearningEditor: View {
    let initial: LearningEntry
    let correcting: Bool
    let unitLocked: Bool
    let save: (LearningEntry) throws -> Void
    @State private var entry: LearningEntry
    @State private var error: String?
    @State private var discard = false
    @State private var submitted = false
    @Environment(\.dismiss) private var dismiss

    init(initial: LearningEntry, correcting:Bool = false, unitLocked:Bool = false,
         save: @escaping (LearningEntry) throws -> Void) {
        self.initial = initial
        self.correcting = correcting
        self.unitLocked = unitLocked
        self.save = save
        _entry = State(initialValue: initial)
    }

    private func submit() {
        guard !submitted else { return }
        do {
            try entry.validate()
            submitted = true
            try save(entry)
            dismiss()
        } catch {
            submitted = false
            self.error = error.localizedDescription
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                theme
                Section("履修と理解度") {
                    Picker("学習状態", selection: $entry.state) {
                        Text("未確認").tag(LearningEntry.State?.none)
                        ForEach(LearningEntry.State.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }
                    Picker("履修", selection: $entry.attendance) {
                        ForEach(LearningEntry.Attendance.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    TextField("学習日（任意）", text: $entry.studiedDay, prompt: Text("YYYY-MM-DD"))
                    if let unit = entry.unit {
                        Text("必須能力　" + unit.skillNames).font(.subheadline)
                        Text("自力到達にはすべての必須能力について、正誤を「○」、支援を「自力」とし、根拠を記録してください。").font(.footnote)
                    }
                    if entry.state == .independent || entry.state == .retained || entry.attainedDay != nil {
                        TextField("自力到達日（任意）", text: Binding(
                            get: { entry.attainedDay ?? "" },
                            set: { entry.attainedDay = $0.isEmpty ? nil : $0 }
                        ), prompt: Text("YYYY-MM-DD"))
                    }
                    Text("本人が説明した内容や演習の結果を根拠として記録できます。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("本人の4能力と根拠") {
                    evidence("理解", "自分で説明したこと", $entry.understanding)
                    evidence("コード読解", "読み取った動きや値の流れ", $entry.reading)
                    evidence("自力実装", "自分で書いた処理", $entry.implementation)
                    evidence("技術的判断力", "選んだ方法と理由", $entry.judgment)
                    Text("解答参照や支援ありは自力と区別します。未実行の処理は「動作未確認」を選んでください。AIの実装・テスト合格は本人の自力実装に含めません。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("復習と定着") {
                    Picker("復習", selection: Binding(get: { entry.review }, set: { entry.selectReview($0) })) {
                        ForEach(LearningEntry.Review.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    TextField(entry.review == .planned ? "復習予定日（任意）" : "復習日（任意）",
                              text: $entry.reviewDay, prompt: Text("YYYY-MM-DD"))
                    evidence("後日の確認", "後日に自力でできたこと", $entry.retention)
                    Text("復習予定日は実施日に引き継ぎません。定着確認済みには、学習日より後の復習日と、自力で再確認した内容が必要です。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(correcting ? "学習記録を編集" : (initial.revises == nil ? "学習を記録" : "学習記録を追記"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") {
                        if entry == initial { dismiss() } else { discard = true }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(correcting ? "保存" : "登録", action: submit)
                        .disabled(submitted || ((correcting || initial.revises != nil) && entry == initial))
                        .accessibilityIdentifier("learning-save")
                }
            }
        }
        .interactiveDismissDisabled(entry != initial)
        .confirmationDialog("今回の変更を破棄しますか？", isPresented: $discard, titleVisibility: .visible) {
            Button("変更を破棄", role: .destructive) { dismiss() }
            Button("入力を続ける", role: .cancel) {}
        }
        .alert("登録できません", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("入力に戻る") { error = nil }
        } message: { Text(error ?? "") }
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 560, minHeight: 420, idealHeight: 690)
        #endif
    }

    private var theme: some View {
        Section {
            TextField("学習テーマ（必須）", text: $entry.theme, axis: .vertical)
                .accessibilityIdentifier("learning-theme")
            TextField("次にやること", text: $entry.next, axis: .vertical)
            Picker("章", selection: $entry.chapter) {
                Text("未確認").tag(Int?.none)
                ForEach(LearningPlan.chapters.indices, id: \.self) { index in
                    Text("第\(index + 1)章　" + LearningPlan.chapters[index]).tag(Optional(index + 1))
                }
            }
            .disabled(entry.unit != nil)
            Picker("単元ID", selection: Binding(get: { entry.unitID }, set: { entry.selectUnit($0) })) {
                Text("未確認").tag("")
                if !entry.unitID.isEmpty && entry.unit == nil {
                    Text(entry.unitID + "（以前の記録）").tag(entry.unitID)
                }
                ForEach(LearningPlan.units) { unit in
                    Text(unit.id + "　" + unit.title).tag(unit.id)
                }
            }.disabled(unitLocked || (initial.revises != nil && initial.unit != nil))
            HStack {
                TextField("教材", text: $entry.material, axis: .vertical)
                Menu("選択") {
                    ForEach(LearningPlan.materials, id: \.self) { name in
                        Button(name) { entry.material = name }
                    }
                }.fixedSize().accessibilityLabel("教材から選択")
            }
            HStack {
                TextField("関連する実践", text: $entry.practice, axis: .vertical)
                Button("01-ToDo") { entry.practice = "01-ToDo" }
                    .buttonStyle(.borderless).fixedSize().accessibilityLabel("01-ToDoを関連付ける")
            }
        } footer: {
            Text(correcting
                ? "選んだ1件を訂正します。引き継いだ根拠も再計算します。元の報告は変わりません。"
                : "未確認の単元IDや日付は空欄のままにできます。同じテーマへの追記は以前の内容を履歴に残します。")
        }
    }

    private func evidence(_ label: String, _ prompt: String, _ item: Binding<LearningEntry.Evidence>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.headline.weight(.light))
            Picker(label + "の正誤", selection: item.result) {
                Text("未確認").tag(LearningEntry.Result?.none)
                ForEach(LearningEntry.Result.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
            }.pickerStyle(.segmented).disabled(item.wrappedValue.level == .untested)
            Picker("支援・実施状況", selection: Binding(get: { item.wrappedValue.level }, set: { selected in
                item.wrappedValue.level = selected
                if selected == .untested { item.wrappedValue.result = nil }
            })) {
                ForEach(LearningEntry.Level.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            TextField(prompt, text: item.note, axis: .vertical).accessibilityLabel(label + "の根拠")
        }.padding(.vertical, 4)
    }
}

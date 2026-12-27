import SwiftUI

/// The report and all edits stay in this sheet until the user confirms the exact
/// selection. Neither parsing nor returning to the source invokes the store.
struct ReportPage: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let projects: [ProjectOverview]
    let save: (ReportDraft) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var composition = ScopeComposition()
    @State private var source: String
    @State private var review: ReportDraft?
    @State private var editing: UUID?
    @State private var showOriginal = true
    @State private var returnToSource = false
    @State private var finished = false
    @State private var issue: String?
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    init(projects: [ProjectOverview], initial: ReportDraft? = nil,
         save: @escaping (ReportDraft) throws -> Void) {
        self.projects = projects
        self.save = save
        var draft = initial
        draft?.confirmed = false
        _source = State(initialValue: draft?.original ?? "")
        _review = State(initialValue: draft)
    }

    private var plans: [ProjectPlan] { projects.compactMap(\.plan) }
    private var rule: some View { DevStyle.line.frame(height: 1) }
    private var hasText: Bool { !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func extract() {
        guard !finished, review == nil else { return }
        composition.finish()
        guard !composition.pending, hasText else { return }
        var draft = ReportDraft.parse(source)
        draft.confirmed = false
        review = draft
        showOriginal = true
    }

    private func revise(_ body: (inout ReportDraft) -> Void) {
        guard !finished, var draft = review else { return }
        body(&draft)
        issue = nil
        draft.confirmed = false
        review = draft
    }

    private func update(_ id: UUID, _ body: (inout ReportCandidate) -> Void) {
        revise { draft in
            if let i = draft.candidates.firstIndex(where: { $0.id == id }) { body(&draft.candidates[i]) }
        }
    }

    private func originalOnly(_ kind: ReportKind) -> Bool {
        kind == .ai || kind == .unclear
    }

    private func problem(_ draft: ReportDraft) -> String? {
        let selected = draft.candidates.filter(\.included)
        if selected.isEmpty { return "取り込む候補を1件以上選んでください。" }
        if selected.contains(where: { originalOnly($0.kind) }) {
            return "AIの作業と未確認の内容は、選択を外して原文に残してください。"
        }
        if selected.contains(where: { $0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return "空欄の候補は内容を入力するか、除外してください。"
        }
        if selected.contains(where: { $0.kind.study }) {
            do {
                let identity = try draft.studyIdentity()
                if identity.theme.isEmpty {
                    return "学習記録にはテーマか正式な単元IDが必要です。原文に合わせて候補を確認してください。"
                }
            } catch { return error.localizedDescription }
        }
        if let id = draft.project, !plans.contains(where: { $0.identity == id }) {
            return "指定した案件が見つかりません。案件を選び直してください。"
        }
        if draft.needsProject && draft.project == nil {
            return "計画に反映する案件を選ぶか、計画に関する候補を除外してください。"
        }
        return nil
    }

    private func confirm() {
        guard !finished, editing == nil, !composition.pending, var draft = review,
              problem(draft) == nil else { return }
        issue = nil
        draft.confirmed.toggle()
        review = draft
    }

    private func register() {
        guard !finished, editing == nil, !composition.pending, let draft = review,
              draft.confirmed, problem(draft) == nil else { return }
        finished = true
        do {
            try save(draft)
            dismiss()
        } catch {
            finished = false
            let errorCode = error as? CocoaError
            issue = errorCode?.code == .fileWriteOutOfSpace
                ? "空き容量が不足しています。容量を確保してから再試行してください。"
                : error.localizedDescription
        }
    }

    private func cancel() {
        guard !finished else { return }
        finished = true
        dismiss()
    }

    private var heading: some View {
        HStack(spacing: 12) {
            Text("報告の取り込み").font(.title2.weight(.regular))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button(action: cancel) {
                Text("キャンセル").frame(minHeight: 44)
            }.foregroundStyle(DevStyle.accent).accessibilityIdentifier("report-cancel")
        }.padding(.horizontal, 20).padding(.vertical, 8)
    }

    private func action(_ title: String, enabled: Bool, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).font(.body.weight(.medium))
                .padding(.horizontal, 18).frame(minHeight: 46)
                .foregroundStyle(enabled ? DevStyle.bg : DevStyle.muted)
                .background(enabled ? DevStyle.accent : DevStyle.panel, in: RoundedRectangle(cornerRadius: 8))
        }
        .animation(ScopeMotion.Phase.press.animation(reduced: reduced), value: enabled)
        .disabled(!enabled)
    }

    private func input(height: CGFloat) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("学習・開発の報告を貼り付ける").font(.title3.weight(.regular))
                Text("この端末で原文から候補を抽出します。内容を確認して登録するまで保存されません。")
                    .font(.callout).foregroundStyle(DevStyle.muted)
                ScopeEditor(composition: composition, placeholder: "Codexから受け取った報告の原文",
                            text: $source, height: max(170, min(400, height * 0.44)), autofocus: true)
                    .accessibilityIdentifier("report-source")
                action("候補を抽出", enabled: hasText || composition.pending,
                       perform: extract)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("report-parse")
            }.frame(maxWidth: 680, alignment: .leading).padding(22)
                .frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.interactively)
    }

    private func original(_ draft: ReportDraft, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button { withAnimation(ScopeMotion.Phase.disclosure.animation(reduced: reduced)) { showOriginal.toggle() } } label: {
                    HStack {
                        Text("原文").font(.title3.weight(.regular))
                        Image(systemName: "chevron.down").font(.caption)
                            .rotationEffect(.degrees(showOriginal ? 180 : 0))
                            .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: showOriginal)
                    }.frame(minHeight: 44)
                }.accessibilityLabel(showOriginal ? "原文を閉じる" : "原文を表示")
                Spacer()
                Button("貼り直す") { returnToSource = true }
                    .foregroundStyle(DevStyle.accent).frame(minHeight: 44)
            }
            if showOriginal {
                Text(verbatim: draft.original).font(.body).lineSpacing(5).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("report-original")
                    .transition(ScopeMotion.item(reduced: reduced))
            }
            rule
            projectPicker(draft)
        }.padding(.horizontal, wide ? 24 : 20).padding(.top, 10).padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func projectPicker(_ draft: ReportDraft) -> some View {
        let name = plans.first { $0.identity == draft.project }?.name
        return VStack(alignment: .leading, spacing: 4) {
            Text(draft.needsProject ? "反映する案件" : "関連する案件（任意）")
                .font(.callout).foregroundStyle(DevStyle.muted)
            Menu {
                Button("案件なし") { revise { $0.project = nil } }
                ForEach(plans, id: \.identity) { plan in
                    Button(plan.name) { revise { $0.project = plan.identity } }
                }
            } label: {
                HStack {
                    Text(name ?? (draft.needsProject ? "案件を選ぶ" : "案件なし")).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }.foregroundStyle(DevStyle.accent).frame(minHeight: 44).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).accessibilityIdentifier("report-project")
            if draft.project == nil {
                Text(draft.needsProject ? "計画に関する候補を選んでいます。反映先の案件が必要です。" :
                       "案件を指定しない場合は、案件なしの報告として残ります。")
                    .font(.callout).foregroundStyle(DevStyle.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func explanation(_ kind: ReportKind) -> String {
        switch kind {
        case .unit: return "必修U01〜U30、発展E01〜E04から、原文と一致するIDを確認してください。"
        case .chapter: return "正式な章と単元IDの組み合わせを確認します。"
        case .studyNext: return "学習の次の作業に記録し、学習タブから今日のタスクに追加できます。"
        case .theme: return "テーマ名や単元IDを原文と照合してください。"
        case .attendance: return "授業を受けた記録です。理解度は別に確認します。"
        case .explanationAssisted, .implementationAssisted: return "支援ありで記録します。自力での達成には数えません。"
        case .explanationReference, .implementationReference: return "解答参照で記録します。自力での達成には数えません。"
        case .untested: return "動作を確認できていないため、正誤は未確認のまま記録します。"
        case .implementationHint: return "ヒントを用いた実装です。自力実装には数えません。"
        case .hint: return "ヒントを使った説明として扱います。"
        case .explain: return "自分で説明できた内容が原文にあるか確認してください。"
        case .practice: return "取り組んだ課題と、実装した人を区別します。"
        case .implemented: return "自分で書いた処理と実行結果を確認してください。単元の正誤は学習タブで別に記録します。"
        case .notDone: return "本人の自力実装は未実施として扱います。"
        case .review: return "復習の予定と、復習した記録を区別してください。"
        case .development: return "開発ログに残す内容です。"
        case .stage: return "案件の現在の段階に反映します。"
        case .acceptance: return "完了を判断するための条件です。"
        case .next: return "次に取り組む行動です。完了には含めません。"
        case .decision: return "自分で判断する項目として扱います。"
        case .ai: return "AIの実装やテスト合格を本人の習熟度に加えません。"
        case .unclear: return "内容は未確認です。根拠が分かるまで原文だけに残します。"
        }
    }

    private func endEditing() {
        composition.finish()
        if !composition.pending { editing = nil }
    }

    private func candidate(_ row: ReportCandidate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Menu {
                    Button("この原文から別の候補を追加") {
                        endEditing()
                        revise { draft in
                            guard let i = draft.candidates.firstIndex(where:{ $0.id == row.id }) else { return }
                            draft.candidates.insert(.init(source:row.source,kind:.unclear,value:row.source,included:false),at:i+1)
                        }
                    }
                    Divider()
                    ForEach(ReportKind.allCases, id: \.rawValue) { kind in
                        Button {
                            endEditing()
                            update(row.id) {
                                $0.kind = kind
                                if originalOnly(kind) { $0.included = false }
                            }
                        } label: {
                            if row.kind == kind { Label(kind.rawValue, systemImage: "checkmark") }
                            else { Text(kind.rawValue) }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(row.kind.rawValue).multilineTextAlignment(.leading)
                        Image(systemName: "chevron.down").font(.caption)
                    }.foregroundStyle(DevStyle.accent).frame(minHeight: 44)
                }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                    .accessibilityLabel("分類 " + row.kind.rawValue)
                Spacer(minLength: 0)
                if originalOnly(row.kind) && !row.included {
                    Text("原文のみ").font(.callout).foregroundStyle(DevStyle.muted)
                } else {
                    Button {
                        endEditing()
                        update(row.id) { $0.included.toggle() }
                    } label: {
                        Label(row.included ? "選択中" : "除外中", systemImage: row.included ? "checkmark.square" : "square")
                            .font(.callout).foregroundStyle(row.included ? DevStyle.accent : DevStyle.muted)
                            .contentTransition(reduced ? .identity : .opacity)
                            .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: row.included)
                            .frame(minHeight: 44)
                    }.accessibilityLabel(row.included ? "この候補を除外" : "この候補を追加")
                        .accessibilityValue(row.included ? "選択中" : "除外中")
                }
            }
            Text("原文　" + row.source).font(.callout).foregroundStyle(DevStyle.muted)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            if editing == row.id {
                ScopeEditor(composition: composition, placeholder: "登録する内容",
                            text: Binding(get: {
                                 review?.candidates.first { $0.id == row.id }?.value ?? row.value
                            }, set: { value in update(row.id) { $0.value = value } }),
                            height: max(98, 96 * scale), autofocus: true)
                Button("編集を終える", action: endEditing)
                    .foregroundStyle(DevStyle.accent).frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
            } else {
                Button {
                    endEditing()
                    guard !composition.pending else { return }
                    issue = nil
                    review?.confirmed = false
                    editing = row.id
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.value.isEmpty ? "内容を入力" : row.value)
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(row.included ? DevStyle.ink : DevStyle.muted)
                        Spacer(minLength: 0)
                        Image(systemName: "pencil").foregroundStyle(DevStyle.accent)
                    }.padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                        .background(DevStyle.panel, in: RoundedRectangle(cornerRadius: 8))
                }.accessibilityHint("登録する内容を編集します")
            }
            Text(explanation(row.kind)).font(.callout).foregroundStyle(DevStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
            rule.padding(.top, 10)
        }.accessibilityElement(children: .contain)
    }

    private func candidates(_ draft: ReportDraft) -> some View {
        let included = draft.candidates.filter(\.included).count
        return LazyVStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("取り込み候補").font(.title3.weight(.regular)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 6)
                Text(String(included)).font(.largeTitle.weight(.light)).scopeNumber(included)
                Text("/ \(draft.candidates.count) 件").font(.callout).monospacedDigit().foregroundStyle(DevStyle.muted)
            }.accessibilityElement(children: .ignore)
                .accessibilityLabel("取り込み候補 \(draft.candidates.count)件のうち\(included)件を選択")
            if draft.candidates.isEmpty {
                Text("候補を抽出できませんでした。「貼り直す」から原文を確認してください。")
                    .foregroundStyle(DevStyle.muted)
            } else {
                Text("分類や内容を修正し、登録しない候補は選択を外してください。")
                    .font(.callout).foregroundStyle(DevStyle.muted)
                if let identity = try? draft.studyIdentity(), let unit = identity.unit {
                    Text("第\(unit.chapter)章　\(unit.id)　\(unit.title)")
                        .foregroundStyle(DevStyle.accent).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(draft.candidates) { candidate($0) }
            }
        }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 12)
    }

    private func approval(_ draft: ReportDraft) -> some View {
        let message = problem(draft)
        let check = Button(action: confirm) {
            HStack(spacing: 10) {
                Image(systemName: draft.confirmed ? "checkmark.square" : "square").font(.title3)
                    .contentTransition(reduced ? .identity : .opacity)
                    .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: draft.confirmed)
                Text("原文と登録内容を確認しました").font(.callout).multilineTextAlignment(.leading)
            }.foregroundStyle(message == nil ? DevStyle.accent : DevStyle.muted)
                .frame(minHeight: 44).contentShape(Rectangle())
        }.disabled(message != nil).accessibilityValue(draft.confirmed ? "確認済み" : "未確認")
            .accessibilityIdentifier("report-confirm")
        let submit = action(issue == nil ? "登録する" : "再試行", enabled: draft.confirmed && message == nil,
                            perform: register).accessibilityIdentifier("report-save")
        return VStack(alignment: .leading, spacing: 6) {
            if let issue {
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("報告を登録できませんでした").font(.callout.weight(.medium))
                        Text(issue).font(.callout)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                }
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(DevStyle.ink)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("report-registration-error")
                .transition(reduced ? .identity : .opacity)
                .onAppear {
                    if #available(iOS 17, macOS 14, *) {
                        AccessibilityNotification.Announcement("報告を登録できませんでした。" + issue).post()
                    }
                }
            }
            if let message {
                Text(message).font(.callout).foregroundStyle(DevStyle.muted).fixedSize(horizontal: false, vertical: true)
            }
            ViewThatFits(in: .horizontal) {
                HStack { check.fixedSize(); Spacer(); submit.fixedSize() }
                VStack(alignment: .leading) { check; submit.frame(maxWidth: .infinity, alignment: .trailing) }
            }
        }
        .animation(ScopeMotion.Phase.press.animation(reduced: reduced), value: issue != nil)
        .padding(.horizontal, 20).padding(.vertical, 12).background(DevStyle.side)
    }

    private func detail(_ draft: ReportDraft, wide: Bool) -> some View {
        VStack(spacing: 0) {
            if wide {
                HStack(spacing: 0) {
                    ScrollView { original(draft, wide: true) }
                        .frame(maxWidth: 360).background(DevStyle.side)
                    DevStyle.line.frame(width: 1)
                    ScrollView { candidates(draft) }
                }
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        original(draft, wide: false).background(DevStyle.side)
                        candidates(draft)
                    }
                }.scrollDismissesKeyboard(.interactively)
            }
            if editing == nil {
                rule
                approval(draft)
            }
        }
    }

    var body: some View {
        GeometryReader { size in
            VStack(spacing: 0) {
                heading
                rule
                ZStack(alignment: .top) {
                    if let review {
                        detail(review, wide: size.size.width >= 760 * max(1, scale))
                            .transition(ScopeMotion.panel(reduced: reduced))
                    } else {
                        input(height: size.size.height)
                            .transition(reduced ? .identity : .opacity)
                    }
                }
                .animation(ScopeMotion.Phase.screen.animation(reduced: reduced), value: review != nil)
            }.foregroundStyle(DevStyle.ink).buttonStyle(ScopePressStyle()).tint(DevStyle.accent)
                .background(DevStyle.bg.ignoresSafeArea())
        }
        #if os(macOS)
        .frame(minWidth: 320, idealWidth: 900, minHeight: 460, idealHeight: 680)
        #endif
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled()
        .confirmationDialog("候補の編集を破棄して原文に戻りますか？", isPresented: $returnToSource, titleVisibility: .visible) {
            Button("原文に戻る", role: .destructive) {
                endEditing()
                issue = nil
                review = nil
            }
            Button("編集を続ける", role: .cancel) {}
        }
    }
}

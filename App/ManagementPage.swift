import SwiftUI

struct ManagementReview: Identifiable {
    let id = UUID()
    let snapshot: ManagementSnapshot
    let records: [ManagementStore.Record]
    let projects: Int
    let tasks: Int
    let learning: Int
}

struct ManagementPage: View {
    let review: ManagementReview
    let commit: (ManagementStore.Operation) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: ManagementStore.Record?
    @State private var confirming = false
    @State private var word = ""
    @State private var message: String?

    private var verb: String { selection == nil ? "初期化" : "復元" }
    private var detail: String {
        if let record = selection {
            if let title = record.title {
                return "「\(title)」の管理情報だけを戻します。同名の案件がある場合や初期化をまたぐ場合は中止します。"
            }
            return "この端末の管理情報を選んだ時点に戻します。現在の記録も先に退避します。"
        }
        return "この端末の案件、タスクと学習作業の履歴、学習記録を退避して初期化します。新しい計画に3案件と初日の学習作業3件を登録し、全34単元を未履修から始めます。"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("この端末の管理データ") {
                    LabeledContent("プロジェクト",value:"\(review.projects)件")
                    LabeledContent("タスク・学習作業",value:"\(review.tasks)件")
                    LabeledContent("学習記録",value:"\(review.learning)件")
                    Text("メモ、開発ログ、日報、添付、報告原文、認証と同期設定は残ります。Codexのファイルには触れません。")
                        .foregroundStyle(DevStyle.muted)
                }
                Section("学習計画 v1.0 で再構成") {
                    ForEach(ManagedValues.seeds.map(\.name),id:\.self) { Text($0) }
                    Text("12月27日開始　週6日・目安90分\n1月4日〜10日は休養。曜日や休止期間はタスクで変更できます。")
                        .font(.callout).foregroundStyle(DevStyle.muted)
                    Button("初期化の内容を確認") { selection = nil; word = ""; confirming = true }
                        .accessibilityIdentifier("manage-reset-review")
                }
                Section("この端末のバックアップ") {
                    Text("案件の削除、初期化、復元の直前に自動保存します。読み直せない場合は変更を中止します。両端末の初期化がそろうまで計画の同期は保留になります。")
                        .font(.callout).foregroundStyle(DevStyle.muted)
                    if review.records.isEmpty { Text("バックアップはまだありません").foregroundStyle(DevStyle.muted) }
                    ForEach(review.records) { row in
                        Button {
                            selection = row; word = ""; confirming = true
                        } label: {
                            VStack(alignment:.leading,spacing:5) {
                                Text([row.operation,row.title].compactMap { $0 }.joined(separator:"　"))
                                Text(row.date.formatted(date:.numeric,time:.standard)).monospacedDigit()
                                    .font(.callout).foregroundStyle(DevStyle.muted)
                                if row.project == nil {
                                    Text("\(row.planCount)案件・\(row.taskCount)タスク").font(.caption)
                                }
                            }
                        }
                    }
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden).background(DevStyle.bg)
            .navigationTitle("管理データと復元")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("閉じる") { dismiss() } } }
            .alert("この端末で\(verb)しますか？", isPresented:$confirming) {
                TextField(verb, text:$word)
                Button("キャンセル",role:.cancel) {}
                Button(verb,role:.destructive) {
                    guard word == verb else { return }
                    do {
                        try commit(selection.map { .restore($0) } ?? .reset)
                        dismiss()
                    } catch { message = error.localizedDescription }
                }.disabled(word != verb)
            } message: { Text(detail + "\n続けるには「\(verb)」と入力してください。") }
            .alert("処理を中止しました",isPresented:Binding(get:{message != nil},set:{if !$0 { message = nil }})) {
                Button("閉じる") {}
            } message: { Text(message ?? "") }
        }
        #if os(macOS)
        .frame(minWidth:480,idealWidth:540,minHeight:540,idealHeight:700)
        #endif
        .preferredColorScheme(.dark).tint(DevStyle.accent).buttonStyle(.automatic)
    }
}

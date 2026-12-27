import SwiftUI

struct CasePanel:View {
    let name:String
    let details:CaseDetails?
    let revisions:[CaseDetails]
    let save:(CaseDetails?,CaseDetails) throws -> Void
    @State private var edit:Edit?
    struct Edit:Identifiable { let id = UUID(); let original:CaseDetails? }
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var value:CaseDetails { details ?? CaseDetails() }
    @ViewBuilder private func line(_ title:String,_ content:String) -> some View {
        VStack(alignment:.leading,spacing:5) {
            Text(title).font(.caption).foregroundStyle(DevStyle.muted)
            Text(content.isEmpty ? "未設定" : content).font(.body.weight(.regular))
                .foregroundStyle(content.isEmpty ? DevStyle.muted : DevStyle.ink)
                .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                .contentTransition(reduced ? .identity : .opacity)
                .animation(ScopeMotion.Phase.detail.animation(reduced: reduced), value: content)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Text(value.activity?.rawValue ?? "活動を選択").foregroundStyle(DevStyle.accent).font(.callout)
                Spacer()
                Button(action: { edit = Edit(original:details) }) {
                    Label("段階・条件を編集",systemImage:"square.and.pencil").frame(minHeight:44)
                }.font(.callout).foregroundStyle(DevStyle.accent)
            }
            Text(value.stage.isEmpty ? "段階は未設定" : value.stage)
                .contentTransition(reduced ? .identity : .opacity)
                .animation(ScopeMotion.Phase.detail.animation(reduced: reduced), value: value.stage)
                .font(.title.weight(.light)).accessibilityLabel("現在の段階 " + value.stage)
            line("完了条件",value.acceptance)
            line("自分の判断待ち",value.decision)
            if let next = value.proposedNext, !next.isEmpty { line("報告の次の作業（自動完了なし）",next) }
            if let reference = value.reference {
                Link(destination:reference) { Label("Observatoryで検証記録を開く",systemImage:"arrow.up.right.square") }
                    .foregroundStyle(DevStyle.accent)
            }
            if !revisions.isEmpty {
                DisclosureGroup("以前の段階・判断　"+String(revisions.count)+"件") {
                    ForEach(revisions.indices.reversed(),id:\.self) { index in
                        let old = revisions[index]
                        VStack(alignment:.leading,spacing:8) {
                            Divider()
                            Text([old.activity?.rawValue ?? "未分類",old.stage].filter { !$0.isEmpty }.joined(separator:"　"))
                            line("完了条件",old.acceptance)
                            line("判断待ち",old.decision)
                            if let ref = old.reference { Link("以前の参照",destination:ref) }
                        }.padding(.vertical,8)
                    }
                }.foregroundStyle(DevStyle.muted).font(.callout)
            }
        }.padding(.horizontal,20).padding(.top,10).padding(.bottom,20)
            .background(DevStyle.side,in:RoundedRectangle(cornerRadius:12)).buttonStyle(ScopePressStyle())
            .sheet(item:$edit) { request in
                CaseEditor(name:name,original:request.original) { new in try save(request.original,new) }
            }
    }
}

struct CaseEditor:View {
    let name:String
    let save:(CaseDetails) throws -> Void
    @State private var entry:CaseDetails
    @State private var message = ""
    @Environment(\.dismiss) private var dismiss
    init(name:String,original:CaseDetails?,save:@escaping(CaseDetails)throws->Void) {
        self.name = name; self.save = save; _entry = State(initialValue:original ?? CaseDetails())
    }
    private func field(_ title:String,_ hint:String,_ binding:Binding<String>) -> some View {
        VStack(alignment:.leading,spacing:7) {
            Text(title).foregroundStyle(DevStyle.muted).font(.callout)
            TextField(hint,text:binding,axis:.vertical).lineLimit(1...6).textFieldStyle(.plain)
                .padding(12).background(DevStyle.panel,in:RoundedRectangle(cornerRadius:8))
        }
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                HStack {
                    Text(name).font(.title2.weight(.light))
                    Spacer()
                    Button("閉じる") { dismiss() }.frame(minHeight:44)
                }
                Picker("活動",selection:$entry.activity) {
                    Text("未分類").tag(DevActivity?.none)
                    ForEach(DevActivity.allCases) { Text($0.rawValue).tag(Optional($0)) }
                }
                Text("タスクごとの設定を優先します。AIに委任したタスクは、あなたの進捗から除きます。")
                    .font(.callout).foregroundStyle(DevStyle.muted)
                field("現在の段階","例　仕様の確認",$entry.stage)
                field("完了条件","何ができれば完了か",$entry.acceptance)
                field("自分の判断待ち","次に決めること",$entry.decision)
                field("Observatory の参照先（任意）","https://…",$entry.observatory)
                if !message.isEmpty { Text(message).foregroundStyle(.orange) }
                Button("この端末に保存") {
                    do {
                        entry.observatory = entry.observatory.trimmingCharacters(in:.whitespacesAndNewlines)
                        try save(entry); dismiss()
                    } catch { message = error.localizedDescription }
                }.buttonStyle(.borderedProminent).tint(DevStyle.accent).foregroundStyle(DevStyle.bg)
            }.padding(24)
        }.background(DevStyle.bg).foregroundStyle(DevStyle.ink)
        #if os(macOS)
        .frame(minWidth:470,minHeight:580)
        #endif
    }
}

import SwiftUI

struct ReportArchive:View {
    let reports:[ConfirmedReport]
    let projects:[ProjectOverview]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var query = ""
    private var matches:[ConfirmedReport] {
        reports.reversed().filter { report in
            query.isEmpty || report.original.localizedCaseInsensitiveContains(query) ||
                report.selected.contains { $0.value.localizedCaseInsensitiveContains(query) }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Text("登録した報告").font(.title2.weight(.light))
                Spacer()
                Button("閉じる") { dismiss() }.frame(minHeight:44)
            }
            TextField("原文・登録内容を検索",text:$query).textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:18) {
                    if matches.isEmpty {
                        Text(reports.isEmpty ? "確認して登録した報告が、ここに残ります。" : "該当する報告はありません。")
                            .foregroundStyle(DevStyle.muted)
                    }
                    ForEach(matches) { report in
                        VStack(alignment:.leading,spacing:12) {
                            let project = projects.first { $0.plan?.identity == report.project && report.project != nil }
                            Text(project?.name ?? report.previousProject.map { "以前の案件　"+$0 } ?? (report.project != nil ? "以前の案件" : "案件の指定なし"))
                                .font(.callout).foregroundStyle(DevStyle.accent)
                            ForEach(report.selected) { item in
                                VStack(alignment:.leading,spacing:4) {
                                    Text(item.kind.rawValue).font(.caption).foregroundStyle(DevStyle.muted)
                                    Text(item.value).textSelection(.enabled)
                                }
                            }
                            DisclosureGroup("原文を表示") {
                                Text(report.original).frame(maxWidth:.infinity,alignment:.leading).padding(.top,8).textSelection(.enabled)
                            }
                        }.padding(16).background(DevStyle.side,in:RoundedRectangle(cornerRadius:12))
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
                    .animation(ScopeMotion.Phase.press.animation(reduced: reduced), value: matches.map(\.id))
            }
        }.padding(22).background(DevStyle.bg).foregroundStyle(DevStyle.ink).tint(DevStyle.accent)
        #if os(macOS)
        .frame(minWidth:520,minHeight:530)
        #endif
    }
}

import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import CoreImage.CIFilterBuiltins
#else
import AVFoundation
import VisionKit
#endif

private let ink = DevStyle.bg
private let paper = Color(red: 0.96, green: 0.94, blue: 0.89)
private let steel = Color(red: 0.65, green: 0.73, blue: 0.77)

private enum TypeScale {
    #if os(macOS)
    static let body = Font.system(size: 17, weight: .light)
    static let label = Font.system(size: 18, weight: .light)
    static let title = Font.system(size: 28, weight: .light)
    static let section = Font.system(size: 22, weight: .light)
    static let note = Font.system(size: 14, weight: .light)
    static let tab = Font.system(size: 14, weight: .light)
    static let icon = Font.system(size: 21, weight: .light)
    static let formWidth: CGFloat = 560
    #else
    static let body = Font.body.weight(.light)
    static let label = Font.headline.weight(.light)
    static let title = Font.title.weight(.light)
    static let section = Font.title2.weight(.light)
    static let note = Font.footnote.weight(.light)
    static let tab = Font.footnote.weight(.light)
    static let icon = Font.title2.weight(.light)
    static let formWidth: CGFloat = 520
    #endif
}

@main
struct DevPostApp: App {
    @StateObject private var session = ScopeSession()
    var body: some Scene {
        WindowGroup("Scope") {
            ScopeRoot(session: session)
                .preferredColorScheme(.dark)
                #if os(macOS)
                .frame(minWidth: 550, minHeight: 520)
                #endif
        }
        #if os(macOS)
        .commands { ScopeRecordCommands() }
        #endif
    }
}

#if os(macOS)
struct ScopeRecordActions {
    let writeLog: () -> Void
    let canWrite: Bool
}
private struct ScopeRecordKey: FocusedValueKey { typealias Value = ScopeRecordActions }
extension FocusedValues {
    var scopeRecords: ScopeRecordActions? {
        get { self[ScopeRecordKey.self] }
        set { self[ScopeRecordKey.self] = newValue }
    }
}
private struct ScopeRecordCommands: Commands {
    @FocusedValue(\.scopeRecords) private var actions
    var body: some Commands {
        CommandMenu("記録") {
            Button("ログを書く") { actions?.writeLog() }
                .keyboardShortcut("l",modifiers:[.command,.shift]).disabled(actions?.canWrite != true)
        }
    }
}
#endif

private extension Post {
    var status: String {
        let storage = sync == .localOnly ? "端末に保存" : "Macが受領"
        switch answer {
        case .idle: return storage
        case .requested: return storage + (sync == .localOnly ? " · 送信待ち" : " · 回答待ち")
        case .failed: return storage + " · 回答処理に失敗"
        case .answered: return storage + " · 回答あり"
        }
    }
}

private struct Mark: View {
    var body: some View {
        Canvas { ctx, size in
            func stroke(_ points: [CGPoint], _ color: Color) {
                var path = Path()
                path.addLines(points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) })
                ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: size.width * 0.12, lineJoin: .miter))
            }
            stroke([.init(x:0.43,y:0.18),.init(x:0.88,y:0.18),.init(x:0.88,y:0.82),.init(x:0.43,y:0.82)], steel)
            stroke([.init(x:0.09,y:0.24),.init(x:0.39,y:0.5),.init(x:0.09,y:0.76)], paper)
        }.frame(width: 28, height: 28).accessibilityHidden(true)
    }
}

private enum Page: String, CaseIterable {
    case home = "ホーム", posts = "投函", answers = "回答", more = "その他"
    var icon: String {
        switch self { case .home: return "house"; case .posts: return "tray"; case .answers: return "bubble.left"; case .more: return "square.grid.2x2" }
    }
}
private struct FormDraft: Codable, Equatable {
    var id = UUID()
    var body = ""
    var fields = MemoFields()
    var attachment: UUID?
}
private extension Post {
    var listTitle: String {
        if let title = memo?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty { return title }
        return String(text.prefix(90))
    }
    var answered: Bool { if case .answered = answer { return true }; return false }
}
private let surface = DevStyle.panel
struct Home: View {
    @EnvironmentObject var notebook: Notebook
    @State private var tab = Page.home
    @State private var draft = FormDraft()
    @State private var loaded = false
    @State private var saving = false
    @State private var message = ""
    @State private var selectingFile = false
    @State private var filter: MemoCategory?
    @State private var query = ""
    @State private var onlyUnread = true
    @State private var selection: UUID?
    @State private var path: [UUID] = []
    @State private var connecting = false
    private let showingSync: Bool
    @Environment(\.dismiss) private var dismiss
    init(showingSync: Bool = false) { self.showingSync = showingSync }
    @State private var scanning = false
    @State private var scanIssue = ""
    @FocusState private var writing: Bool
    private var draftKey: String { "DevPost.form.v1." + (notebook.dataFolder?.lastPathComponent ?? "DevPost") }
    private var roots: [Post] { notebook.posts.reversed().filter { $0.parentID == nil } }
    private func unread(_ p: Post) -> Bool {
        notebook.posts.contains { ($0.id == p.id || $0.parentID == p.id) && $0.answered && $0.readAt == nil }
    }
    var body: some View {
        if showingSync {
            ScrollView { connection }.frame(idealHeight: 560)
                .background(ink).foregroundStyle(paper).tint(steel)
        } else {
            recordsView
        }
    }

    private var recordsView: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                switch tab {
                case .home:
                    HStack(spacing: 0) {
                        #if os(macOS)
                        if geo.size.width >= 760 {
                            ScrollView { VStack(alignment: .leading, spacing: 14) {
                                Text("最近の投函").font(TypeScale.section)
                                if roots.isEmpty { Text("保存したメモがここに並びます。").foregroundStyle(steel) }
                                ForEach(roots) { p in Button { switchPage(.posts); select(p) } label: { Text(p.listTitle).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain) }
                            }.padding(22) }.frame(width: min(295, geo.size.width * 0.25))
                            Divider()
                        }
                        #endif
                        ScrollView { form.frame(maxWidth: TypeScale.formWidth).padding(22).frame(maxWidth: .infinity) }.scrollDismissesKeyboard(.interactively)
                    }
                case .posts, .answers:
                    #if os(macOS)
                    HStack(spacing: 0) {
                        ScrollView { listing.padding(18) }.frame(width: max(160,min(300,geo.size.width * 0.35)))
                        Divider()
                        ScrollView {
                            if let post = roots.first(where: { $0.id == selection }) { detail(post).padding(22) }
                            else { Text(tab == .posts ? "投函を選んでください。" : "回答を選んでください。").foregroundStyle(steel).padding(24) }
                        }.frame(maxWidth: .infinity)
                    }
                    #else
                    NavigationStack(path: $path) {
                        ScrollView { listing.padding(20) }.background(ink)
                            .navigationDestination(for: UUID.self) { id in
                                ScrollView { if let p = roots.first(where: { $0.id == id }) { detail(p).padding(20) } }
                                    .background(ink).navigationTitle(tab.rawValue).navigationBarTitleDisplayMode(.inline)
                            }
                    }
                    #endif
                case .more:
                    ScrollView { VStack(alignment: .leading, spacing: 22) {
                        heading("その他")
                        #if os(macOS)
                        Text("iPhoneとの接続").font(TypeScale.section)
                        Text(notebook.listening ? "受信待機中" : "受信停止中")
                        #else
                        Text("Macとの接続").font(TypeScale.section)
                        Text(notebook.offline ? "オフライン" : (notebook.syncKey.isEmpty ? "未設定" : "接続情報を入力済み"))
                        #endif
                        Text("同期の状態").font(TypeScale.label)
                        Text(notebook.syncMessage.isEmpty ? "待機中" : notebook.syncMessage)
                        Button("接続・同期を開く") { connecting = true }.buttonStyle(.borderedProminent)
                        Divider()
                        DisclosureGroup("データの扱い") {
                            Text("メモ・ログ・案件・体系学習の確定記録・ToDoは、同じWi-Fi上でペアリングした端末と手動で同期します。報告原文や下書き、学習の自由記述、添付ファイル、設定、認証情報は端末に残ります。回答の依頼は別操作です。MacのCodexに渡すのは依頼した質問、同じスレッドの回答履歴、Macで選んだファイルです。").padding(.vertical, 8)
                        }
                    }.frame(maxWidth: TypeScale.formWidth, alignment: .leading).padding(24).frame(maxWidth: .infinity) }
                }
            }
            Divider()
            HStack(spacing: 0) {
                ForEach(Page.allCases, id: \.self) { page in
                    Button { switchPage(page) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: page.icon).font(TypeScale.icon)
                            Text(page.rawValue).font(TypeScale.tab)
                        }.padding(.horizontal, 12).padding(.vertical, 5)
                            .background(tab == page ? surface : .clear, in: Capsule())
                    }.buttonStyle(.plain).frame(maxWidth: .infinity).accessibilityAddTraits(tab == page ? .isSelected : [])
                }
            }.frame(maxWidth: 630).padding(.vertical, 6)
        }.background(ink).foregroundStyle(paper).tint(steel)
        .task(id: notebook.ready) {
            guard notebook.ready, !loaded else { return }
            if let data = UserDefaults.standard.data(forKey: draftKey), let saved = try? JSONDecoder().decode(FormDraft.self, from: data) { draft = saved }
            loaded = true
            #if DEBUG
            if CommandLine.arguments.contains("--receive") { tab = .more; connecting = true }
            #endif
        }
        .task(id: message) {
            guard !message.isEmpty else { return }; try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled { message = "" }
        }
        .onChange(of: draft) { _ in
            if loaded, let data = try? JSONEncoder().encode(draft) { UserDefaults.standard.set(data, forKey: draftKey) }
        }
        .fileImporter(isPresented: $selectingFile, allowedContentTypes: [.item]) { result in
            guard case let .success(url) = result, let folder = notebook.dataFolder else { return }
            do {
                let active = url.startAccessingSecurityScopedResource()
                defer { if active { url.stopAccessingSecurityScopedResource() } }
                let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard info.isRegularFile == true, info.isSymbolicLink != true else { throw CocoaError(.fileReadUnsupportedScheme) }
                let id = UUID(), dest = folder.appendingPathComponent("Attachments").appendingPathComponent(id.uuidString)
                try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: url, to: dest.appendingPathComponent(url.lastPathComponent))
                draft.attachment = id; draft.fields.attachmentName = url.lastPathComponent
            } catch { notebook.problem = "添付ファイルを保存できませんでした。" }
        }
        .sheet(isPresented: $connecting) { ScrollView { connection }.frame(idealHeight: 560) }
        .alert("保存のお知らせ", isPresented: Binding(get: { notebook.problem != nil }, set: { if !$0 { notebook.problem = nil } })) {
            Button("閉じる") {}
            if !notebook.ready { Button("保存先を開き直す") { Task { await notebook.open() } } }
        } message: { Text(notebook.problem ?? "") }
    }
    private func heading(_ title: String) -> some View {
        Text(title).font(TypeScale.title).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
    }
    private func switchPage(_ page: Page) {
        guard page != tab else { return }
        writing = false; tab = page; selection = nil; path = []; message = ""
    }
    private func select(_ p: Post) {
        selection = p.id
        #if os(iOS)
        path = [p.id]
        #endif
        if tab == .answers { Task { await notebook.markRead(p.id) } }
    }
    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("メモを書く")
            HStack { ForEach(MemoCategory.allCases, id: \.self) { c in
                Button { draft.fields.category = draft.fields.category == c ? nil : c } label: {
                    Text(c.rawValue).frame(maxWidth: .infinity).padding(.vertical, 9)
                        .foregroundStyle(draft.fields.category == c ? ink : paper)
                        .background(draft.fields.category == c ? steel : surface, in: Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(draft.fields.category == c ? .isSelected : [])
            } }
            Text("タイトル").font(TypeScale.label)
            TextField("タイトル（任意）", text: Binding(get: { draft.fields.title ?? "" }, set: { draft.fields.title = $0.isEmpty ? nil : $0 })).textFieldStyle(.plain).font(TypeScale.body).padding(12).background(surface, in: RoundedRectangle(cornerRadius: 11))
            Text("本文").font(TypeScale.label)
            TextField("気になったことをひとこと", text: $draft.body, axis: .vertical)
                .lineLimit(4...10).font(TypeScale.body).textFieldStyle(.plain).focused($writing).padding(14)
                .background(surface, in: RoundedRectangle(cornerRadius: 12))
            Text("関連ファイル").font(TypeScale.label)
            Button { selectingFile = true } label: {
                Label(draft.fields.attachmentName ?? "ファイルを選ぶ（任意）", systemImage: "doc")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(surface, in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
            Button { saveForm() } label: {
                Text("保存").font(TypeScale.label).frame(maxWidth: .infinity).padding(.vertical, 13)
                    .foregroundStyle(ink).background(steel, in: RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).disabled(!loaded || saving || draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1)
            if !message.isEmpty { Text(message).font(TypeScale.note).accessibilityLabel(message) }
        }.disabled(saving)
    }
    private func saveForm() {
        guard !saving else { return }
        saving = true
        Task {
            if await notebook.saveMemo(id: draft.id, body: draft.body, fields: draft.fields, attachment: draft.attachment) {
                draft = FormDraft(); writing = false; message = "端末に保存した"
            }
            saving = false
        }
    }
    private var listing: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(tab.rawValue)
            if tab == .posts {
                TextField("投函を検索", text: $query).textFieldStyle(.plain).padding(10).background(surface, in: Capsule())
                Picker("種類", selection: $filter) {
                    Text("すべて").tag(nil as MemoCategory?)
                    ForEach(MemoCategory.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }.pickerStyle(.segmented).controlSize(.large)
                if !draft.body.isEmpty || !(draft.fields.title ?? "").isEmpty {
                    Button("下書きを再開") { switchPage(.home) }
                }
            } else {
                Picker("回答", selection: $onlyUnread) { Text("新着").tag(true); Text("既読").tag(false) }.pickerStyle(.segmented).controlSize(.large)
            }
            let items = roots.filter { p in
                if tab == .answers { return p.answered && unread(p) == onlyUnread }
                return (filter == nil || p.memo?.category == filter) && (query.isEmpty || p.listTitle.localizedCaseInsensitiveContains(query) || p.text.localizedCaseInsensitiveContains(query))
            }
            if items.isEmpty { Text(tab == .answers ? (onlyUnread ? "新着の回答はありません。" : "既読の回答はありません。") : "該当する投函はありません。").foregroundStyle(steel) }
            ForEach(items) { p in
                Button { select(p) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(p.listTitle).lineLimit(2)
                        Text(p.status).font(TypeScale.note).foregroundStyle(steel)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider()
            }
        }
    }
    @ViewBuilder private func detail(_ p: Post) -> some View {
        if tab == .answers { Detail(post: p) }
        else {
            VStack(alignment: .leading, spacing: 16) {
                Text(p.memo?.category?.rawValue ?? (p.kind == .draft ? "下書き" : "投函")).font(TypeScale.note).foregroundStyle(steel)
                Text(p.listTitle).font(TypeScale.section)
                if p.listTitle != p.text { Text(p.text).textSelection(.enabled) }
                if let name = p.memo?.attachmentName {
                    if let id = p.attachmentID, let dir = notebook.dataFolder {
                        ShareLink(item: dir.appendingPathComponent("Attachments").appendingPathComponent(id.uuidString).appendingPathComponent(name)) { Label(name, systemImage: "doc") }
                    } else { Label(name, systemImage: "doc") }
                }
                Text(p.status).font(TypeScale.note).foregroundStyle(steel)
                if p.kind == .draft {
                    Button("下書きを再開") {
                        guard draft.body.isEmpty && (draft.fields.title ?? "").isEmpty && draft.attachment == nil else {
                            notebook.problem = "ホームの書きかけのメモを先に保存してください。"; return
                        }
                        draft = FormDraft(id: p.id, body: p.text, fields: p.memo ?? MemoFields(), attachment: p.attachmentID)
                        switchPage(.home)
                    }
                } else if p.answer == .idle {
                    if p.kind == .note && notebook.posts.contains(where: { $0.sourceMemoID == p.id }) {
                        Text("回答依頼を作成済み").font(TypeScale.note).foregroundStyle(steel)
                    } else { Button("回答を依頼") { Task { await notebook.request(p.id) } } }
                }
                if p.answered { Button("回答を開く") { switchPage(.answers); select(p) } }
                #if os(macOS)
                if p.answer == .requested { AnswerEntry(post: p) }
                #endif
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var syncGround: Color { Color(white: 0.055) }
    private var syncMuted: Color { Color(white: 0.71) }
    private var syncOutline: Color { Color.white.opacity(0.15) }

    private func syncCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(white: 0.105), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(syncOutline).allowsHitTesting(false))
    }

    private func syncHeading(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon).font(.headline.weight(.light)).accessibilityAddTraits(.isHeader)
    }

    private var connection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "wifi")
                    .font(.title3.weight(.light)).frame(width: 44, height: 44)
                    .background(Color(white: 0.14), in: RoundedRectangle(cornerRadius: 11))
                    .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(syncOutline))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Wi-Fi同期").font(.title2.weight(.light)).accessibilityAddTraits(.isHeader)
                    Text("同じWi-Fiで記録と計画を交換").font(.footnote).foregroundStyle(syncMuted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("閉じる") { if showingSync { dismiss() } else { connecting = false } }
                    .fixedSize()
            }
            #if os(macOS)
            macConnection
            #else
            phoneConnection
            #endif
            Label("報告原文・自由記述の根拠・下書き・添付・設定は端末ごとに保持します。", systemImage: "info.circle")
                .font(.footnote).foregroundStyle(syncMuted)
        }
        .padding(visibleSyncPadding)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, alignment: .top)
        .foregroundStyle(.white).tint(.white)
        .buttonStyle(ScopeButton())
        .background(syncGround)
        .accessibilityIdentifier("scope-wifi-screen")
    }

    private var visibleSyncPadding: CGFloat {
        #if os(macOS)
        24
        #else
        16
        #endif
    }

    #if os(macOS)
    private var macConnection: some View {
        VStack(alignment: .leading, spacing: 14) {
            syncCard {
                syncHeading("接続状態", icon: "dot.radiowaves.left.and.right")
                Label(notebook.listening ? (notebook.pairing.isEmpty ? "受信を準備中" : "受信待機中") : "受信停止中",
                      systemImage: notebook.listening ? "circle.fill" : "circle")
                    .font(.subheadline.weight(.light))
                    .foregroundStyle(notebook.listening && !notebook.pairing.isEmpty ? Color(red: 0.69, green: 0.83, blue: 0.75) : syncMuted)
                if !notebook.syncMessage.isEmpty {
                    Text(notebook.syncMessage).font(.footnote).foregroundStyle(syncMuted)
                        .textSelection(.enabled)
                }
                if !notebook.developmentNotice.isEmpty {
                    Text(notebook.developmentNotice).font(.subheadline).foregroundStyle(syncMuted)
                }
                Text("受信を開始し、iPhoneの「Wi-Fi同期」でQRを読み取ります。")
                    .font(.footnote).foregroundStyle(syncMuted)
                Button {
                    if notebook.listening { notebook.stopReceiving() } else { notebook.startReceiving() }
                } label: {
                    Label(notebook.listening ? "受信を停止" : "受信を開始",
                          systemImage: notebook.listening ? "stop.circle" : "play.circle")
                        .frame(maxWidth: .infinity)
                }.buttonStyle(ScopeButton(primary: !notebook.listening)).disabled(!notebook.ready)
            }
            if !notebook.pairing.isEmpty {
                syncCard {
                    syncHeading("iPhoneを接続", icon: "qrcode")
                    if let info = notebook.pairingURL, let image = pairingImage(info) {
                        Image(decorative: image, scale: 1)
                            .interpolation(.none).resizable().scaledToFit()
                            .frame(width: 160, height: 160).padding(10)
                            .background(.white, in: RoundedRectangle(cornerRadius: 8))
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("接続用QR")
                    }
                    Text("QRと鍵は接続する端末にだけ見せてください。").font(.footnote).foregroundStyle(syncMuted)
                    DisclosureGroup("ペアリング鍵を表示") {
                        Text(verbatim: notebook.pairing).font(.footnote)
                            .textSelection(.enabled).privacySensitive().padding(.top, 8)
                    }.font(.subheadline)
                }
                syncCard {
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 10) {
                            if let file = notebook.automaticSource {
                                Text(file.lastPathComponent).font(.subheadline)
                                Button("自動回答を解除") { Task { await notebook.setAutomaticSource(nil) } }
                            } else {
                                Text("依頼した質問、同じスレッドの履歴、選んだ資料をCodexに送ります。")
                                    .font(.footnote).foregroundStyle(syncMuted)
                                Button("資料を選んで自動回答を開始…") {
                                    let panel = NSOpenPanel()
                                    panel.prompt = "この資料で自動回答"
                                    if panel.runModal() == .OK, let url = panel.url {
                                        Task { await notebook.setAutomaticSource(url) }
                                    }
                                }
                            }
                        }.padding(.top, 10)
                    } label: { syncHeading("Codexへの自動回答依頼", icon: "text.bubble") }
                }
            }
        }
    }
    #else
    private var hasPairingInfo: Bool {
        !notebook.syncAddress.isEmpty && !notebook.syncPort.isEmpty && !notebook.syncKey.isEmpty
    }
    private var canSync: Bool { notebook.ready && !notebook.busy && hasPairingInfo }

    private var phoneConnection: some View {
        VStack(alignment: .leading, spacing: 14) {
            syncCard {
                syncHeading("Macとペアリング", icon: "desktopcomputer")
                Label(notebook.offline ? "オフライン" : (hasPairingInfo ? "接続情報あり" : "接続情報なし"),
                      systemImage: notebook.offline ? "wifi.slash" : (hasPairingInfo ? "checkmark.circle" : "circle"))
                    .font(.subheadline).foregroundStyle(syncMuted)
                Text("Macで受信を開始して、表示されたQRを読み取ります。")
                    .font(.footnote).foregroundStyle(syncMuted)
                Button {
                    Task {
                        if await AVCaptureDevice.requestAccess(for: .video),
                           DataScannerViewController.isSupported, DataScannerViewController.isAvailable {
                            scanIssue = ""
                            scanning = true
                        } else { scanIssue = "カメラを使用できません。設定で許可するか、接続情報を入力してください。" }
                    }
                } label: {
                    Label("接続用QRを読み取る", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
                }.buttonStyle(ScopeButton(primary: !hasPairingInfo))
                .sheet(isPresented: $scanning) {
                    NavigationStack {
                        PairScanner { value in
                            scanning = false
                            guard let parts = URLComponents(string: value), parts.scheme == "devpost",
                                  parts.host == "pair", let ip = parts.queryItems?.first(where: { $0.name == "ip" })?.value,
                                  let number = parts.port, number > 0, number <= 65535,
                                  let code = parts.fragment, (try? PairingKey(code: code)) != nil else {
                                scanIssue = "開発ポストの接続用QRを読み取ってください。"
                                return
                            }
                            notebook.syncAddress = ip; notebook.syncPort = String(number); notebook.syncKey = code
                            scanIssue = "接続情報を入力しました。"
                        }
                        .navigationTitle("Macの接続用QR")
                        .toolbar { Button("閉じる") { scanning = false } }
                    }
                }
                if !scanIssue.isEmpty { Text(scanIssue).font(.footnote).foregroundStyle(syncMuted) }
                DisclosureGroup("接続情報を手入力") {
                    VStack(alignment: .leading, spacing: 9) {
                        TextField("MacのLAN IPv4", text: $notebook.syncAddress).keyboardType(.decimalPad)
                        TextField("ポート", text: $notebook.syncPort).keyboardType(.numberPad)
                        SecureField("ペアリング鍵", text: $notebook.syncKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }.textFieldStyle(.roundedBorder).padding(.top, 8)
                }.font(.subheadline)
            }
            syncCard {
                syncHeading("学習・ToDo・記録と計画", icon: "note.text")
                Text("メモ・ログ・案件に加え、体系学習の確定記録と履歴、次の作業、単発、担当・予定・完了状態を双方向に同期します。学習記録の削除と復元も反映します。競合した内容は両端末に残します。")
                    .font(.footnote).foregroundStyle(syncMuted)
                Button {
                    Task { await notebook.syncMemos(address: notebook.syncAddress, port: notebook.syncPort, code: notebook.syncKey) }
                } label: {
                    Label("学習・ToDo・記録と計画を同期", systemImage: "arrow.trianglehead.2.clockwise").frame(maxWidth: .infinity)
                }.buttonStyle(ScopeButton(primary: true)).disabled(!canSync)
                if notebook.busy { ProgressView("通信中…").font(.footnote) }
                if !notebook.syncMessage.isEmpty {
                    Text(notebook.syncMessage).font(.subheadline).foregroundStyle(syncMuted)
                }
            }
            syncCard {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        Button("依頼済みの質問を送信") {
                            Task { await notebook.send(address: notebook.syncAddress, port: notebook.syncPort, code: notebook.syncKey) }
                        }
                        Button("Macの回答を受け取る") {
                            Task { await notebook.send(address: notebook.syncAddress, port: notebook.syncPort, code: notebook.syncKey, fetching: true) }
                        }
                    }.disabled(!canSync).padding(.top, 8)
                } label: { syncHeading("質問・回答", icon: "bubble.left.and.bubble.right") }
            }
        }
    }
    #endif
}

private struct Detail: View {
    @EnvironmentObject var notebook: Notebook
    let post: Post
    @State private var followUp = ""
    private var replies: [Post] { notebook.posts.filter { $0.parentID == post.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            AnswerEntry(post: post)
            ForEach(replies) { child in
                Divider()
                AnswerEntry(post: child).id(child.id)
            }
            #if os(iOS)
            if case .answered = post.answer {
                Divider()
                Text("追質問").font(TypeScale.label).accessibilityAddTraits(.isHeader)
                TextField("この回答について聞く", text: $followUp, axis: .vertical)
                    .lineLimit(2...8).textFieldStyle(.roundedBorder)
                ViewThatFits(in: .horizontal) {
                    HStack { followUpButtons }
                    VStack(alignment: .leading) { followUpButtons }
                }.disabled(notebook.busy || followUp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            #endif
        }.frame(maxWidth: .infinity, alignment: .leading).id(post.id)
    }

    @ViewBuilder private var followUpButtons: some View {
        Button("端末に保存") { save(false) }
        Button("追質問を依頼") { save(true) }.buttonStyle(.borderedProminent)
    }

    private func save(_ request: Bool) {
        Task {
            if await notebook.save(.question, text: followUp, requestingAnswer: request, parentID: post.id) { followUp = "" }
        }
    }
}

private struct AnswerEntry: View {
    @EnvironmentObject var notebook: Notebook
    let post: Post
    @State private var expanded = false
    #if os(macOS)
    @State private var sourceText: String?
    @State private var selectedFile: URL?
    @State private var confirming = false
    #endif
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(post.kind == .draft ? "下書き" : (post.parentID == nil ? "質問" : "追質問")).font(TypeScale.label).foregroundStyle(steel)
            Text(post.text).font(TypeScale.section).textSelection(.enabled)
            Text(post.status).font(TypeScale.note).foregroundStyle(steel)
            if post.kind == .question {
                Text("回答").font(TypeScale.section).accessibilityAddTraits(.isHeader)
                if case let .answered(answer) = post.answer {
                    if let notes = post.notes {
                        ForEach([("結論", notes.conclusion), ("理由", notes.reason), ("具体例", notes.example)], id: \.0) { label, value in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(label).font(TypeScale.note).foregroundStyle(steel)
                                Text(value).textSelection(.enabled)
                            }.accessibilityElement(children: .combine)
                        }
                        DisclosureGroup("全文を読む", isExpanded: $expanded) { Text(answer).textSelection(.enabled).padding(.vertical, 8) }
                        Text("読取範囲　" + notes.fileName + "  1–" + String(notes.linesRead) + "行").font(TypeScale.note)
                        if notes.firstLine > 0 {
                            Text("根拠　" + notes.fileName + "  " + String(notes.firstLine) + "–" + String(notes.lastLine) + "行").font(TypeScale.note)
                            #if os(macOS)
                            Button("根拠の箇所を開く") { openEvidence(notes) }
                            if let sourceText { Text(sourceText).font(TypeScale.body).textSelection(.enabled) }
                            #endif
                        } else { Text("この資料では根拠を特定できませんでした。").font(TypeScale.note) }
                    } else { Text(answer).textSelection(.enabled) }
                } else {
                    Text(post.answer == .idle ? "端末に保存しました。依頼すると送信対象になります。" : "回答が届くとここで読めます。").foregroundStyle(steel)
                }
                #if os(macOS)
                if post.sync != .delivered && post.answer == .requested {
                    Text("Codexには質問、同じスレッドの回答履歴、選んだファイルの本文が送られます。").font(TypeScale.note)
                    Button("資料を選んで回答…") {
                        let panel = NSOpenPanel()
                        panel.title = "Codexに渡すテキストファイルを1つ選択"
                        panel.canChooseDirectories = false
                        if panel.runModal() == .OK { selectedFile = panel.url; confirming = true }
                    }
                    Button("同梱の ArraySample.swift で回答…") {
                        selectedFile = Bundle.main.url(forResource: "ArraySample", withExtension: "swift", subdirectory: "Samples")
                        confirming = true
                    }
                    .confirmationDialog("選んだ資料をCodexに送りますか？", isPresented: $confirming, titleVisibility: .visible) {
                        if let file = selectedFile {
                            Button(file.lastPathComponent + " で回答を作成") { Task { await notebook.answer(post, file: file) } }
                        }
                        Button("キャンセル", role: .cancel) {}
                    } message: { Text("質問・回答履歴と、このファイルの全文（UTF-8、最大32 KiB）を送ります。") }
                    if notebook.answering == post.id { ProgressView("Codexが回答中…") }
                    if notebook.pairing.isEmpty { Text("左下のWi-Fi同期から受信を開始してください。").font(TypeScale.note) }
                    if !notebook.answerIssue.isEmpty { Text(notebook.answerIssue).font(TypeScale.note) }
                }
                #else
                if post.answer == .idle || post.answer == .failed {
                    Button("回答を依頼") { Task { await notebook.request(post.id) } }
                }
                #endif
            }
        }
        #if os(macOS)
        .disabled(post.answer == .requested && (notebook.pairing.isEmpty || notebook.answering != nil))
        #endif
    }
    #if os(macOS)
    private func openEvidence(_ notes: AnswerNotes) {
        guard let path = post.localSourcePath else { sourceText = "このMacに元ファイルの場所がありません。"; return }
        do {
            let current = try SelectedSource.read(URL(fileURLWithPath: path))
            guard notes.matches(current.data) else {
                sourceText = "回答後にファイルが変更されました。現在の行は表示しません。"
                return
            }
            guard notes.firstLine > 0, notes.lastLine >= notes.firstLine, notes.lastLine <= current.lines.count else { throw LANError.invalid }
            sourceText = (notes.firstLine...notes.lastLine).map { String($0) + "  " + current.lines[$0 - 1] }.joined(separator: "\n")
        } catch { sourceText = "元ファイルを開けません。移動または削除された可能性があります。" }
    }
    #endif
}

#if os(macOS)
private func pairingImage(_ text: String) -> CGImage? {
    let qr = CIFilter.qrCodeGenerator()
    qr.message = Data(text.utf8)
    qr.correctionLevel = "M"
    guard let code = qr.outputImage else { return nil }
    return CIContext().createCGImage(code, from: code.extent)
}
#else
private struct PairScanner: UIViewControllerRepresentable {
    let finish: (String) -> Void
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let finish: (String) -> Void
        private var completed = false
        init(_ finish: @escaping (String) -> Void) { self.finish = finish }
        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !completed else { return }
            for case let .barcode(barcode) in added {
                if let value = barcode.payloadStringValue {
                    completed = true
                    scanner.stopScanning()
                    finish(value)
                    return
                }
            }
        }
        func dataScanner(_ scanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            if !completed { completed = true; finish("") }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                               qualityLevel: .balanced, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        if !controller.isScanning { do { try controller.startScanning() } catch { DispatchQueue.main.async { finish("") } } }
    }
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) { controller.stopScanning() }
}
#endif

import SwiftUI

enum Area: String, CaseIterable {
    case home = "ホーム", tasks = "タスク", learn = "学習", development = "開発", memo = "メモ", log = "開発ログ"
    static let tabs: [Self] = [.home,.tasks,.learn,.development,.memo]
    var title: String { rawValue }
    var symbol: String {
        switch self {
        case .home: return "house"
        case .tasks: return "checkmark.circle"
        case .learn: return "book"
        case .development: return "chevron.left.forwardslash.chevron.right"
        case .memo: return "square.and.pencil"
        case .log: return "calendar"
        }
    }
    var shortcut: KeyEquivalent {
        switch self {
        case .home: return "1"
        case .memo: return "2"
        case .log: return "3"
        case .tasks: return "4"
        case .learn: return "5"
        case .development: return "6"
        }
    }
}

struct WorkspaceFrame<Content: View, Tools: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var activeTab
    let selected: Area
    let route: Area
    let receipt: ScopeReceipts.Receipt?
    let back: (() -> Void)?
    let go: (Area) -> Void
    let memo: () -> Void
    @ViewBuilder let content: (Bool) -> Content
    @ViewBuilder let tools: () -> Tools
    private func brand(_ small: Bool) -> some View {
        HStack(spacing: 11) {
            ScopeBrandMark()
                .frame(width:small ? 28 : 32,height:small ? 28 : 32)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            Text("Scope").font(.system(size:small ? 21 : 24,weight:.regular))
        }.fixedSize()
    }

    @ViewBuilder private func tabs(_ small: Bool) -> some View {
        ForEach(Area.tabs, id: \.self) { area in
            let current = area == selected
            Button(action: { go(area) }) {
                let icon = Image(systemName:area.symbol).font(.system(size:small ? 19 : 18,weight:.light)).frame(width:23,height:22)
                    .accessibilityHidden(true)
                Group {
                    if small {
                        VStack(spacing:4) { icon; Text(area.title).font(.caption) }
                            .overlay(alignment:.top) {
                                if current {
                                    Capsule().fill(DevStyle.accent).frame(width:22,height:2).offset(y:-6)
                                        .matchedGeometryEffect(id:"compact",in:activeTab)
                                        .transition(.identity)
                                }
                            }
                            .frame(maxWidth:.infinity,minHeight:54)
                    } else {
                        HStack(spacing:14) {
                            icon
                            Text(area.title).font(.system(size:16,weight:.light))
                            Spacer()
                        }.padding(.horizontal,17).frame(minHeight:48)
                            .background {
                                if current {
                                    RoundedRectangle(cornerRadius:10).fill(DevStyle.accent.opacity(0.11))
                                        .matchedGeometryEffect(id:"rail",in:activeTab)
                                        .transition(.identity)
                                }
                            }
                    }
                }.foregroundStyle(current ? DevStyle.accent : DevStyle.muted)
                    .contentShape(Rectangle())
            }.accessibilityLabel(area.title)
                .accessibilityAddTraits(current ? .isSelected : [])
                .accessibilityRemoveTraits(current ? [] : .isSelected)
                .accessibilityIdentifier("tab-" + area.title)
                .keyboardShortcut(area.shortcut,modifiers:.command)
        }
    }
    private var rail: some View {
        VStack(alignment:.leading,spacing:7) {
            brand(false).padding(.leading,12).padding(.top,28).padding(.bottom,38)
            tabs(false)
                .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: selected)
            Spacer(minLength:8)
            Button(action:memo) {
                Label("クイックメモ",systemImage:"square.and.pencil")
                    .font(.system(size:15,weight:.light)).frame(maxWidth:.infinity,minHeight:46)
                    .background(DevStyle.accent.opacity(0.08),in:RoundedRectangle(cornerRadius:10))
            }.keyboardShortcut("n",modifiers:.command).foregroundStyle(DevStyle.accent)
            Label("端末内で保存・手動同期",systemImage:"lock")
                .font(.system(size:12)).foregroundStyle(DevStyle.muted)
                .padding(.vertical,20).frame(maxWidth:.infinity)
        }.padding(.horizontal,16).frame(width:216).background(DevStyle.side)
    }
    private func header(_ small:Bool) -> some View {
        HStack(spacing:8) {
            if let back {
                Button(action:back) { Image(systemName:"chevron.left").frame(width:36,height:44) }
                    .accessibilityLabel("戻る")
            }
            ZStack(alignment: .leading) {
                if let receipt {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle").accessibilityHidden(true)
                        Text(small ? receipt.compact : receipt.message)
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(DevStyle.accent)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(receipt.message)
                    .accessibilityIdentifier("scope-receipt")
                    .id(receipt.id)
                    .transition(ScopeMotion.item(reduced: reduced))
                } else if small {
                    brand(true).transition(reduced ? .identity : .opacity)
                } else {
                    Text("開発ワークスペース").font(.system(size:14,weight:.light))
                        .foregroundStyle(DevStyle.muted).transition(reduced ? .identity : .opacity)
                }
            }
            .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: receipt?.id)
            .allowsHitTesting(false)
            Spacer(minLength:4)
            if selected != .home || back != nil {
                Button(action:memo) {
                    if small { Image(systemName:"square.and.pencil").frame(width:36,height:44) }
                    else { Label("メモを書く",systemImage:"square.and.pencil") }
                }.accessibilityLabel("メモを書く")
            } else {
                Text(small ? "端末内" : "端末内で保存").font(.system(size:13,weight:.light)).foregroundStyle(DevStyle.muted)
            }
            Menu(content:tools) {
                Image(systemName:"ellipsis.circle").font(.system(size:18,weight:.light)).frame(width:36,height:44)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Scopeの操作")
        }.padding(.leading, small ? 18 : 36).padding(.trailing,small ? 12 : 28)
            .frame(minHeight:small ? 58 : 68)
    }
    var body: some View {
        GeometryReader { space in
            #if os(iOS)
            let compact = true
            #else
            let compact = space.size.width < 790 || space.size.height < 505
            #endif
            HStack(spacing:0) {
                if !compact { rail; DevStyle.line.frame(width:1) }
                VStack(spacing:0) {
                    header(compact)
                    DevStyle.line.frame(height:1)
                    ZStack { content(compact) }
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                        .clipped()
                        .animation(ScopeMotion.Phase.screen.animation(reduced: reduced), value: route)
                    if compact {
                        DevStyle.line.frame(height:1)
                        HStack(spacing:0) { tabs(true) }
                            .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: selected)
                            .padding(.vertical,5).background(DevStyle.side)
                    }
                }
            }.buttonStyle(ScopePressStyle()).foregroundStyle(DevStyle.ink)
                .background(DevStyle.bg.ignoresSafeArea())
        }
    }
}

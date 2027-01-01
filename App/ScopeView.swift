import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

private let ground = DevStyle.bg
private let panel = DevStyle.panel
private let muted = DevStyle.muted

@MainActor
final class ScopeSession: ObservableObject {
    enum Phase { case locked, checks, accepted, inside, countdown, blackout }
    @Published var phase = Phase.locked
    @Published var notebook = Notebook()
    // Keep the failure state in memory across windows and scene changes, never across app launches.
    private(set) var failureDeadline: ContinuousClock.Instant?

    // WindowGroup shares this session. A new window or a relock is not a new launch.
    private var launchClaimed = false
    func claimLaunchMark() -> Bool {
        guard !launchClaimed else { return false }
        launchClaimed = true
        return phase == .locked
    }

    func startFailureCountdown() {
        guard phase == .locked else { return }
        failureDeadline = ContinuousClock.now.advanced(by: .seconds(Int.random(in: 10...60)))
        phase = .countdown
    }

    func finishFailureCountdown() async {
        guard let deadline = failureDeadline else { return }
        do { try await ContinuousClock().sleep(until: deadline) }
        catch { return }
        guard phase == .countdown, failureDeadline == deadline else { return }
        phase = .blackout
    }

    func failureSecondsRemaining() -> Int {
        guard let deadline = failureDeadline else { return 0 }
        let remaining = ContinuousClock.now.duration(to: deadline).components
        return max(0, Int(remaining.seconds) + (remaining.attoseconds > 0 ? 1 : 0))
    }
    func lock() {
        #if os(macOS)
        notebook.stopReceiving()
        #endif
        phase = .locked
        notebook = Notebook()
    }
}

struct ScopeRoot: View {
    @ObservedObject var session: ScopeSession
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @State private var user = ""
    @State private var password = ""
    @State private var login = ScopeLock.LoginState()
    @State private var checkStart = Date()
    @State private var checking = false
    @State private var section = Area.home
    @State private var presentingLaunchMark = false
    private var canShowLaunchMark: Bool {
        session.phase == .locked && login.error.isEmpty && scene != .background
    }
    private var showLaunchMark: Bool {
        presentingLaunchMark && canShowLaunchMark
    }
    private func prepareLaunchMark() {
        guard session.claimLaunchMark(), canShowLaunchMark else { return }
        presentingLaunchMark = true
    }
    private func dismissLaunchMark() {
        presentingLaunchMark = false
    }
    private var canSubmit: Bool {
        login.canSubmit(checking: checking, hasID: !user.isEmpty, hasPassword: !password.isEmpty)
    }
    private func enter() {
        guard session.phase == .locked, canSubmit else { return }
        checking = true
        let id = user, secret = password, initial = login.setup
        password = ""
        Task {
            defer { checking = false }
            do {
                let ok = try await Task.detached { try ScopeLock.authenticate(id: id, password: secret, setup: initial) }.value
                guard ok else { user = ""; session.startFailureCountdown(); return }
                user = ""; checkStart = Date(); session.phase = .checks
                try await Task.sleep(nanoseconds: reduced ? 100_000_000 : 2_800_000_000)
                session.phase = .accepted
                try await Task.sleep(nanoseconds: reduced ? 100_000_000 : 750_000_000)
                section = .home; session.phase = .inside
            } catch { login.block(error) }
        }
    }
    private var failureWarning: some View {
        TimelineView(.periodic(from: .now, by: 0.15)) { _ in
            VStack(alignment: .leading, spacing: 14) {
                Label("認証失敗", systemImage: "exclamationmark.triangle")
                    .font(.callout.weight(.light))
                    .accessibilityAddTraits(.isHeader)
                Text("終了機動部隊到着まであと\(session.failureSecondsRemaining())秒です。")
                    .font(.title3.weight(.light))
                    .monospacedDigit()
                    .accessibilityIdentifier("scope-failure-countdown")
            }
            .foregroundStyle(Color(red: 1, green: 0.39, blue: 0.41))
        }
    }

    private var clearance: some View {
        TimelineView(.periodic(from: checkStart, by: 0.05)) { clock in
            let progress = min(1, max(0, clock.date.timeIntervalSince(checkStart) / (reduced ? 0.1 : 2.8)))
            let stage = min(2, Int(progress * 3))
            VStack(alignment: .leading, spacing: 13) {
                Text("SECURITY CLEARANCE").font(.footnote.weight(.light)).tracking(2)
                // This sequence presents the successful local authentication; it does not grant any permissions.
                ForEach(Array(["認証情報を確認", "セキュリティクリアランスを確認", "セッションを準備"].enumerated()), id: \.offset) { index, title in
                    HStack(spacing: 10) {
                        Text(String(format: "%02d", index + 1)).font(.caption)
                        Text(title).font(.subheadline)
                        Spacer(minLength: 8)
                        if index < stage { Image(systemName: "checkmark").accessibilityLabel("確認済み") }
                    }.foregroundStyle(index == stage ? Color.white : muted.opacity(index > stage ? 0.62 : 1))
                }
                GeometryReader { geo in
                    Rectangle().fill(Color.white.opacity(0.15))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(.white).frame(width: geo.size.width * progress)
                        }
                }.frame(height: 2).padding(.top, 6).accessibilityHidden(true)
            }
        }
    }
    var body: some View {
        ZStack {
            ground.ignoresSafeArea()
            if session.phase == .blackout {
                Color.black.ignoresSafeArea()
                    .accessibilityLabel("操作終了")
                    .accessibilityIdentifier("scope-blackout")
            } else if session.phase == .inside {
                ScopeWorkspace(section: $section, lock: { session.lock() }).environmentObject(session.notebook)
                    .task { await session.notebook.open() }
                    .transition(ScopeMotion.panel(reduced: reduced, distance: 8))
            } else {
                GeometryReader { geometry in
                  ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch session.phase {
                        case .locked:
                            Text("警告：機密記録へのアクセスは、認可された開発者に限られます。不正なアクセスを検知した場合、終了処置を行います。")
                                .font(.footnote).lineSpacing(3).foregroundStyle(Color(red: 0.86, green: 0.57, blue: 0.59))
                            Text("ID").font(.callout)
                            SecureField("", text: $user).accessibilityLabel("ID").scopeField()
                                .disabled(!login.canEdit(checking: checking))
                                #if os(iOS)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                #endif
                            Text(login.setup ? "初回パスワードを設定" : "パスワード").font(.callout)
                            HStack {
                                SecureField("", text: $password).accessibilityLabel("パスワード").scopeField()
                                    .disabled(!login.canEdit(checking: checking))
                                    .onSubmit { enter() }
                                Button("↵") { enter() }.accessibilityLabel("入室").disabled(!canSubmit)
                            }
                            if !login.available {
                                Button("キーチェーンを再確認") { login.recheck(clearing: &password) }.disabled(checking)
                            }
                            if !login.error.isEmpty { Text(login.error).foregroundStyle(muted).accessibilityIdentifier("scope-keychain-error") }
                            let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"
                            let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"
                            Text("Scope  v" + version + "  ·  Build " + build)
                                .font(.caption).foregroundStyle(muted)
                                .frame(maxWidth:.infinity,alignment:.center).padding(.top,6)
                                .accessibilityIdentifier("scope-version")
                        case .checks: clearance
                        case .accepted: Text("ACCEPTED").font(.largeTitle.weight(.light)).foregroundStyle(.red)
                        case .countdown: failureWarning
                        case .inside, .blackout: EmptyView()
                        }
                    }.frame(maxWidth: session.phase == .locked ? 350 : 430, alignment: .leading).padding(20).frame(maxWidth: .infinity).frame(minHeight: geometry.size.height)
                  }
                }
                .accessibilityHidden(showLaunchMark)
                .allowsHitTesting(!showLaunchMark)
            }
            if showLaunchMark {
                ScopeLaunchMark(onFinish: dismissLaunchMark)
                    .transition(.identity)
                    .contentShape(Rectangle())
                    .onTapGesture { dismissLaunchMark() }
            }
        }.foregroundStyle(.white).tint(.white).buttonStyle(ScopeButton())
        .fontWeight(.light)
        .animation(reduced ? nil : ScopeMotion.screen, value: session.phase == .inside)
        #if os(macOS)
        // WindowGroup can appear in the background before its first window is visible.
        // Leave the session's one launch available until it enters the foreground.
        .onChange(of: scene, initial: true) { previous, current in
            guard current != .background, previous == current || previous == .background else { return }
            prepareLaunchMark()
        }
        #else
        .onAppear {
            prepareLaunchMark()
        }
        #endif
        .onChange(of: canShowLaunchMark) { allowed in if !allowed { dismissLaunchMark() } }
        .onDisappear { dismissLaunchMark() }
        .task { if session.phase == .locked { login.recheck(clearing: &password) } }
        .task(id: session.phase) {
            if session.phase == .countdown { await session.finishFailureCountdown() }
        }
        .onChange(of: session.phase) { state in if state == .locked { user = ""; password = ""; login.recheck(clearing: &password) } }
        .overlay { if scene == .background { (session.phase == .blackout ? Color.black : ground).ignoresSafeArea() } }
    }
}

/// Source coordinates are in the approved 1254 × 1254 FOLD master.
/// Keep the grain, bevels and pigments on the paper as each leaf turns.
struct ScopeBrandMark: View {
    var fold: Double = 1
    var light: Double = 0

    private enum Face: Shape {
        case upper, bridge, lower

        func path(in rect: CGRect) -> Path {
            let vertices: [CGPoint]
            switch self {
            case .upper:
                vertices = [.init(x: 259, y: 606), .init(x: 467, y: 304),
                            .init(x: 1004, y: 196), .init(x: 889, y: 424),
                            .init(x: 863, y: 437), .init(x: 572, y: 526)]
            case .bridge:
                vertices = [.init(x: 266, y: 598), .init(x: 571, y: 518),
                            .init(x: 999, y: 664), .init(x: 606, y: 761),
                            .init(x: 270, y: 615)]
            case .lower:
                vertices = [.init(x: 436, y: 791), .init(x: 1003, y: 663),
                            .init(x: 889, y: 921), .init(x: 863, y: 933),
                            .init(x: 264, y: 1037), .init(x: 420, y: 802)]
            }
            var path = Path()
            path.addLines(vertices)
            path.closeSubpath()
            return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
                .scaledBy(x: rect.width / 1254, y: rect.height / 1254))
        }
    }

    private var original: some View {
        Image("ScopeFOLD").resizable().interpolation(.high)
    }

    private func settle(_ fraction: Double) -> Double {
        let t = min(1, max(0, fraction))
        return t * t * (3 - 2 * t)
    }

    // Both axes run along the paper's diagonal creases. The two opposite
    // turns overlap in time. Shading eases away as the leaves settle.
    private func leaf(_ face: Face, progress: Double) -> some View {
        let upper = face == .upper
        let hinge = upper ? UnitPoint(x: 268/1254, y: 603/1254) : UnitPoint(x: 997/1254, y: 665/1254)
        let remaining = 1 - settle(progress)
        return original
            .overlay(Color.black.opacity(0.39 * remaining).mask(original))
            .clipShape(face)
            .rotation3DEffect(.degrees((upper ? -84 : 84) * remaining),
                              axis: (x: 1, y: upper ? -0.257 : -0.233, z: 0),
                              anchor: hinge, perspective: 0.52)
    }

    // Wide, low-contrast diffuse light. The recess and the background stay dark.
    private func illumination(_ face: Face, position: Double) -> some View {
        let x = -0.14 + position * 1.28
        return LinearGradient(colors: [.clear, .white.opacity(0.115), .clear],
                              startPoint: UnitPoint(x: x - 0.31, y: 0.57),
                              endPoint: UnitPoint(x: x + 0.31, y: 0.43))
            .clipShape(face)
            .opacity(sin(.pi * light))
    }

    var body: some View {
        ZStack {
            if fold < 1 {
                original.clipShape(Face.bridge)
                leaf(.lower, progress: fold / 0.78)
                leaf(.upper, progress: (fold - 0.19) / 0.81)
            }
            // Bring the master's soft contact shadows back as the hinges settle.
            if fold > 0.9 {
                original.opacity(settle((fold - 0.9) * 10))
                if light > 0 && light < 1 {
                    illumination(.lower, position: light + 0.06)
                    illumination(.upper, position: light - 0.06)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ScopeLaunchMark: View {
    private static let foldDuration = 1.0
    private static let lightEnd = foldDuration + 0.4
    private static let fadeStart = lightEnd + 0.2
    static let duration = fadeStart + 0.4
    let onFinish: () -> Void
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var clock = FrameClock()

    struct FrameClock {
        private(set) var elapsed: TimeInterval = 0
        private var previous: TimeInterval?

        mutating func advance(to now: TimeInterval?, reduced: Bool) -> Bool {
            defer { previous = now }
            guard let now, let previous else { return false }
            // Cold-start rendering can stall for many frames. Don't skip the fold or the hold.
            elapsed += min(1.0 / 24, max(0, now - previous))
            return elapsed >= (reduced ? 0.12 : ScopeLaunchMark.duration)
        }
    }

    private static func smoothstep(_ fraction: Double) -> Double {
        let t = min(1, max(0, fraction))
        return t * t * (3 - 2 * t)
    }

    static func progress(elapsed: TimeInterval, reduced: Bool) -> Double {
        reduced ? 1 : min(1, max(0, elapsed / foldDuration))
    }

    static func lightProgress(elapsed: TimeInterval, reduced: Bool) -> Double {
        reduced ? 0 : min(1, max(0, (elapsed - foldDuration) / (lightEnd - foldDuration)))
    }

    static func opacity(elapsed: TimeInterval, reduced: Bool) -> Double {
        reduced ? 1 : 1 - smoothstep((elapsed - fadeStart) / (duration - fadeStart))
    }

    var body: some View {
        #if os(iOS)
        let running = scene == .active
        #else
        let running = scene != .background
        #endif
        TimelineView(.animation(paused: !running)) { frame in
            mark(elapsed: clock.elapsed)
                #if os(iOS)
                .onChange(of: running ? frame.date : nil) { _, date in advance(date) }
                #else
                .onChange(of: running ? frame.date : nil, perform: advance)
                #endif
        }
    }

    private func advance(_ date: Date?) {
        let now = date == nil ? nil : ProcessInfo.processInfo.systemUptime
        if clock.advance(to: now, reduced: reduced) { onFinish() }
    }

    private func mark(elapsed: TimeInterval) -> some View {
        ZStack {
            Color("FOLDGround").ignoresSafeArea()
            ScopeBrandMark(
                fold: Self.progress(elapsed: elapsed, reduced: reduced),
                light: Self.lightProgress(elapsed: elapsed, reduced: reduced)
            )
            .frame(width: 204, height: 204)
            // Keep the original feathered launch silhouette; the logo now has an alpha channel.
            .mask(RadialGradient(colors: [.white, .clear], center: .center,
                                 startRadius: 92, endRadius: 102))
        }
        .compositingGroup()
        .opacity(Self.opacity(elapsed: elapsed, reduced: reduced))
        .accessibilityHidden(true)
    }
}

private let rule = Color.white.opacity(0.22)
struct ScopeButton: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        #if os(macOS)
        let font = Font.system(size: 14, weight: .light)
        let height: CGFloat = 46
        #else
        let font = Font.callout.weight(.light)
        let height: CGFloat = 44
        #endif
        configuration.label.font(font)
            .padding(.horizontal, 10).frame(minHeight: height)
            .foregroundStyle(primary ? DevStyle.bg : DevStyle.accent)
            .contentShape(Rectangle())
            .background(primary ? DevStyle.accent : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .opacity(enabled ? (configuration.isPressed ? 0.84 : 1) : 0.55)
            .scaleEffect(ScopeMotion.pressScale(pressed: configuration.isPressed, enabled: enabled, reduced: reduced))
            .animation(reduced ? nil : ScopeMotion.press, value: configuration.isPressed)
    }
}
private extension View {
    func scopeField() -> some View {
        #if os(macOS)
        let height: CGFloat = 48
        #else
        let height: CGFloat = 44
        #endif
        return textFieldStyle(.plain).padding(10).frame(minHeight: height)
            .background(panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(rule))
    }
}
// One composition per form. A save or navigation action must see the text
// currently displayed by TextKit, even before the next SwiftUI render.
@MainActor final class ScopeComposition: ObservableObject {
    @Published private(set) var label: String?
    private weak var editor: ScopeNativeEditor.Editor?
    var pending: Bool { editor != nil }

    fileprivate func track(_ view: ScopeNativeEditor.Editor, marked: Bool) {
        if marked {
            guard editor !== view else { return }
            editor = view
            label = view.fieldName
        } else if editor === view {
            editor = nil
            label = nil
        }
    }

    func finish() {
        guard let editor else { return }
        #if os(macOS)
        editor.unmarkText()
        #else
        editor.commitForAction()
        #endif
    }
}

final class LogCursor {
    var range: NSRange?
}

struct ScopeEditor: View {
    @ObservedObject var composition: ScopeComposition
    let placeholder: String
    @Binding var text: String
    var height: CGFloat = 148
    var codeInput = false
    var autofocus = false
    var cursor: LogCursor? = nil
    private let editorPadding: CGFloat = 7
    private var editorFont: Font {
        #if os(macOS)
        return .system(size: 15, weight: .light)
        #else
        return .body
        #endif
    }
    private var nativeTopInset: CGFloat {
        #if os(macOS)
        return 0
        #else
        return 8
        #endif
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty && composition.label != placeholder {
                Text(placeholder).font(editorFont).foregroundStyle(muted)
                    // TextKit already adds five points of horizontal line padding.
                    .padding(.leading, editorPadding + 5).padding(.top, editorPadding + nativeTopInset)
                    .accessibilityHidden(true).allowsHitTesting(false)
            }
            ScopeNativeEditor(composition: composition, text: $text, label: placeholder, codeInput: codeInput, autofocus: autofocus, cursor: cursor)
                .padding(editorPadding)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background(ground, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(rule).allowsHitTesting(false))
    }
}
// The native editor owns marked (not yet converted) text. Model and draft updates
// must never replace it or reset the insertion point during an unrelated redraw.
#if os(macOS)
private struct ScopeNativeEditor: NSViewRepresentable {
    let composition: ScopeComposition
    @Binding var text: String
    let label: String
    let codeInput: Bool
    let autofocus: Bool
    let cursor: LogCursor?

    final class Editor: NSTextView {
        var initialFocus = false
        weak var cursor: LogCursor?
        var didCommit: (() -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard initialFocus, window != nil else { return }
            initialFocus = false
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let saved = self.cursor?.range
                self.window?.makeFirstResponder(self)
                if self.cursor != nil {
                    let range = saved ?? NSRange(location:self.string.utf16.count,length:0)
                    if NSMaxRange(range) <= self.string.utf16.count {
                        self.setSelectedRange(range)
                        self.scrollRangeToVisible(range)
                    }
                }
            }
        }
        weak var composition: ScopeComposition?
        var fieldName = ""
        private(set) var replacing = false

        override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
            // Candidate replacement may report a temporary deletion and unmark.
            replacing = true
            super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
            replacing = false
            didCommit?()
        }
        override func unmarkText() {
            super.unmarkText()
            if !replacing { didCommit?() }
        }
    }
    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var binding: Binding<String>
        var lastModel: String
        init(_ binding: Binding<String>) {
            self.binding = binding
            self.lastModel = binding.wrappedValue
        }
        func publish(_ view: NSTextView) {
            guard let view = view as? Editor, !view.replacing else { return }
            let marked = view.hasMarkedText()
            view.composition?.track(view, marked: marked)
            guard !marked, !view.string.utf8.elementsEqual(lastModel.utf8) else { return }
            lastModel = view.string
            binding.wrappedValue = view.string
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            if let view = notification.object as? Editor, !view.hasMarkedText(), view.window != nil {
                view.cursor?.range = view.selectedRange()
            }
        }
        func textDidChange(_ notification: Notification) {
            if let view = notification.object as? NSTextView { publish(view) }
        }
        func textDidEndEditing(_ notification: Notification) { textDidChange(notification) }
    }
    func makeCoordinator() -> Coordinator { Coordinator($text) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let view = Editor(frame: scroll.contentView.bounds)
        view.composition = composition
        view.fieldName = label
        view.initialFocus = autofocus
        view.cursor = cursor
        view.isRichText = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.drawsBackground = false
        view.textColor = .white
        view.insertionPointColor = .white
        let font: NSFont = .systemFont(ofSize: 15, weight: .light)
        view.font = font
        view.string = text
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = codeInput ? 0 : 4
        view.defaultParagraphStyle = paragraph
        view.typingAttributes = [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: paragraph]
        view.setAccessibilityLabel(label)
        if cursor != nil { view.setAccessibilityIdentifier("scope-daily-body") }
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        scroll.documentView = view
        view.delegate = context.coordinator
        view.didCommit = { [weak view, weak coordinator = context.coordinator] in
            if let view { coordinator?.publish(view) }
        }
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let c = context.coordinator
        c.binding = $text
        guard let view = scroll.documentView as? Editor, !view.replacing, !view.hasMarkedText(), !c.lastModel.utf8.elementsEqual(text.utf8) else { return }
        c.lastModel = text
        guard !view.string.utf8.elementsEqual(text.utf8) else { return }
        let caret = min(view.selectedRange().location, (text as NSString).length)
        view.string = text
        view.setSelectedRange(NSRange(location: caret, length: 0))
    }
}
#else
private struct ReaderEscapeKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

private extension EnvironmentValues {
    var readerEscape: (() -> Void)? {
        get { self[ReaderEscapeKey.self] }
        set { self[ReaderEscapeKey.self] = newValue }
    }
}

@MainActor private func readerEscapeCommand(_ action: Selector) -> UIKeyCommand {
    let key = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: action)
    key.wantsPriorityOverSystemBehavior = true
    return key
}

private struct ScopeNativeEditor: UIViewRepresentable {
    @Environment(\.readerEscape) private var readerEscape
    let composition: ScopeComposition
    @Binding var text: String
    let label: String
    let codeInput: Bool
    let autofocus: Bool
    let cursor: LogCursor?

    final class Editor: UITextView {
        var readerEscape: (() -> Void)?
        override var keyCommands: [UIKeyCommand]? {
            guard markedTextRange == nil, readerEscape != nil else { return super.keyCommands }
            return [readerEscapeCommand(#selector(leaveReader(_:)))] + (super.keyCommands ?? [])
        }
        @objc private func leaveReader(_ sender: UIKeyCommand) {
            guard markedTextRange == nil, isFirstResponder else { return }
            readerEscape?()
        }
        var initialFocus = false
        weak var cursor: LogCursor?
        var didCommit: (() -> Void)?
        // An explicit save/day switch commits the visible candidate. UIKit
        // may discard just that range on unmark after a delete + caret move.
        // Keep system-initiated cancellation outside this path.
        func commitForAction() {
            guard let range = markedTextRange else { didCommit?(); return }
            let start = offset(from: beginningOfDocument, to: range.start)
            let length = offset(from: range.start, to: range.end)
            let marked = NSRange(location: start, length: length)
            guard start >= 0, length > 0, NSMaxRange(marked) <= textStorage.length else {
                unmarkText()
                return
            }
            // textStorage.string can be a live proxy. Extract both values
            // before unmarking rather than retaining that proxy.
            let source = textStorage.string as NSString
            let candidate = source.substring(with: marked)
            let withoutCandidate = source.replacingCharacters(in: marked, with: "")
            let caret = selectedRange
            replacing = true
            super.unmarkText()
            if textStorage.string.utf16.elementsEqual(withoutCandidate.utf16) {
                textStorage.insert(NSAttributedString(string: candidate, attributes: typingAttributes), at: start)
                if NSMaxRange(caret) <= textStorage.length { selectedRange = caret }
            }
            replacing = false
            didCommit?()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard initialFocus, window != nil else { return }
            initialFocus = false
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil else { return }
                let saved = self.cursor?.range
                self.becomeFirstResponder()
                if self.cursor != nil {
                    let range = saved ?? NSRange(location:self.textStorage.length,length:0)
                    if NSMaxRange(range) <= self.textStorage.length {
                        self.selectedRange = range
                        self.scrollRangeToVisible(range)
                    }
                }
            }
        }
        weak var composition: ScopeComposition?
        var fieldName = ""
        private(set) var replacing = false

        override func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
            // Candidate replacement may report a temporary deletion and unmark.
            replacing = true
            let start = markedTextRange.map { offset(from: beginningOfDocument, to: $0.start) }
            super.setMarkedText(markedText, selectedRange: selectedRange)
            // UIKit can commit an inline replacement and move the caret to
            // the end of the document. Only correct that specific jump.
            if markedTextRange == nil, let start, start >= 0, let markedText,
               selectedRange.length == 0, selectedRange.location == markedText.utf16.count,
               self.selectedRange == NSRange(location: textStorage.length, length: 0) {
                let range = NSRange(location: start, length: markedText.utf16.count)
                if NSMaxRange(range) < textStorage.length,
                   (textStorage.string as NSString).substring(with: range) == markedText {
                    self.selectedRange = NSRange(location: NSMaxRange(range), length: 0)
                }
            }
            replacing = false
            didCommit?()
        }
        override func unmarkText() {
            super.unmarkText()
            if !replacing { didCommit?() }
        }
    }
    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var binding: Binding<String>
        var lastModel: String
        init(_ binding: Binding<String>) {
            self.binding = binding
            self.lastModel = binding.wrappedValue
        }
        func textViewDidChange(_ view: UITextView) {
            guard let view = view as? Editor, !view.replacing else { return }
            let marked = view.markedTextRange != nil
            view.composition?.track(view, marked: marked)
            guard !marked, let value = view.text, !value.utf8.elementsEqual(lastModel.utf8) else { return }
            lastModel = value
            binding.wrappedValue = value
        }
        func textViewDidChangeSelection(_ view: UITextView) {
            if let view = view as? Editor, view.markedTextRange == nil, view.window != nil {
                view.cursor?.range = view.selectedRange
            }
        }
        func textViewDidEndEditing(_ view: UITextView) { textViewDidChange(view) }
    }
    func makeCoordinator() -> Coordinator { Coordinator($text) }
    func makeUIView(context: Context) -> Editor {
        let view = Editor()
        view.composition = composition
        view.fieldName = label
        view.initialFocus = autofocus
        view.cursor = cursor
        view.isOpaque = false
        view.backgroundColor = .clear
        view.textColor = .white
        view.tintColor = .white
        view.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 17, weight: .light))
        view.adjustsFontForContentSizeCategory = true
        if cursor != nil { view.accessibilityIdentifier = "scope-daily-body" }
        if codeInput || cursor != nil {
            view.smartInsertDeleteType = .no
            view.autocorrectionType = .no
            view.autocapitalizationType = .none
            view.smartQuotesType = .no
            view.smartDashesType = .no
        }
        view.accessibilityLabel = label
        view.text = text
        view.delegate = context.coordinator
        view.didCommit = { [weak view, weak coordinator = context.coordinator] in
            if let view { coordinator?.textViewDidChange(view) }
        }
        return view
    }
    func updateUIView(_ view: Editor, context: Context) {
        view.readerEscape = readerEscape
        let c = context.coordinator
        c.binding = $text
        guard !view.replacing, view.markedTextRange == nil, !c.lastModel.utf8.elementsEqual(text.utf8) else { return }
        c.lastModel = text
        guard !view.text.utf8.elementsEqual(text.utf8) else { return }
        let caret = min(view.selectedRange.location, (text as NSString).length)
        view.text = text
        view.selectedRange = NSRange(location: caret, length: 0)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Editor, context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        return CGSize(width: width, height: height)
    }
}
#endif
private extension MemoCategory {
    var scopeName: String { self == .question ? "疑問" : rawValue }
    static let ordered: [Self] = [.idea, .question, .issue, .insight]
}
private enum ScopeLabels {
    static let builtIn = MemoCategory.ordered.map(\.scopeName)
    static func custom(_ raw: String) -> [String] {
        (try? JSONDecoder().decode([String].self, from: Data(raw.utf8))) ?? []
    }
    static func encoded(_ names: [String]) -> String {
        (try? JSONEncoder().encode(names)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
}
private extension MemoFields {
    var displayCategory: String? { customCategory ?? category?.scopeName }
    var openableSource: URL? {
        guard let sourceURL, let parts = URLComponents(url: sourceURL, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil else { return nil }
        return parts.url
    }
}
private func copyText(_ value: String) {
    #if os(macOS)
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(value, forType: .string)
    #else
    UIPasteboard.general.string = value
    #endif
}

private struct MarkdownFile: FileDocument {
    static let markdown = UTType(filenameExtension:"md") ?? .plainText
    static let readableContentTypes: [UTType] = [markdown, .plainText]
    var text: String
    init(_ text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, let s = String(data: data, encoding: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
        text = s
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}

/// Reveal the stack from the top without compressing its text as the height changes.
private struct HomeReveal: Layout {
    var fraction: CGFloat
    var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let size = content.sizeThatFits(.init(width: proposal.width, height: nil))
        return CGSize(width: size.width, height: size.height * min(max(fraction, 0), 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: .init(width: bounds.width, height: nil))
    }
}

struct ScopeWorkspace: View {
    @State private var dev = DevData()
    @State private var receipts = ScopeReceipts()
    @State private var importingReport = false
    @State private var readingReports = false
    @State private var importSnapshot: DevData?
    @State private var managementReview: ManagementReview?
    @State private var managementNotice: String?
    @Environment(\.scenePhase) private var workspaceScene
    @State private var unsafeManagement = true
    private static let managementBlocked = Notification.Name("Scope.managementBlocked")
    private func stopManagement() {
        unsafeManagement = true
        recordsSheet = nil
        projects = []
        projectID = nil
        planIssue = ManagementStore.Issue.pending.localizedDescription
        #if os(macOS)
        if notebook.listening { notebook.stopReceiving() }
        #endif
    }
    private func openReport() {
        receipts.begin()
        importSnapshot = dev
        importingReport = true
    }
    private func registerReport(_ draft:ReportDraft) throws {
        guard importSnapshot?.managementStamp == dev.managementStamp else { throw DevArchive.Issue.stale }
        if let key = draft.project {
            guard library?.plans.contains(where:{ $0.identity == key }) == true,
                  importSnapshot?.cases[key] == dev.cases[key] else { throw DevArchive.Issue.stale }
        }
        try persistDev { try $0.accept(draft) }
        receipts.didSave(.report)
    }
    private struct ActionRoute: Identifiable {
        let id = UUID()
        let stage: StudyStage?
        let target: DevData.StudyTarget?
        let scheduled: String?
        let day: String
        let archive: DevData
        let library: ProjectLibrary
        let choices: [ProjectOverview]
    }
    @State private var actionEditor: ActionRoute?
    @State private var running: String?
    var devFile: URL? { notebook.dataFolder?.appendingPathComponent("scope-dev-v1.json") }
    func persistDev(_ update: (inout DevData) throws -> Void) throws {
        guard !unsafeManagement else { throw ManagementStore.Issue.pending }
        guard let devFile else { throw DevArchive.Issue.unavailable }
        let previous = dev
        do { dev = try DevArchive.commit(at:devFile,from:dev,update) }
        catch DevArchive.Issue.stale {
            dev = try DevArchive.read(devFile)
            throw DevArchive.Issue.stale
        }
        if previous != dev {
            NotificationCenter.default.post(name:DevArchive.changed,object:devFile)
        }
    }
    @StateObject private var composition = ScopeComposition()
    @Environment(\.accessibilityReduceMotion) private var reduced
    @EnvironmentObject var notebook: Notebook
    @Binding var section: Area
    let lock: () -> Void
    @AppStorage("Scope.projectLibrary.v1") private var planData = Data()
    @State private var planSheet: PlanRoute?
    @State private var planIssue: String?
    @State private var didLaunch = false
    @AppStorage("Scope.tools.v1") private var toolsData = Data()
    @AppStorage("Scope.home.memosExpanded") private var memosExpanded = true
    @AppStorage("Scope.home.logsExpanded") private var logsExpanded = true
    @State private var utility: ArchiveUtility?
    @State private var toolMessage = ""
    @State private var projects: [ProjectOverview] = []
    @State private var projectID: String?
    @State private var linking: Post?
    @State private var taskTarget: UUID?
    @State private var actionSheet: NextActionRoute?
    @State private var todayKey = Self.dateKey(Date())
    @State private var logTarget: String?
    @State private var journalRows: [JournalRow] = []
    @State private var expandedLog: String?
    @State private var journalNotice: String?
    @State private var logSession: LogSession?
    @Environment(\.dynamicTypeSize) private var textSize
    @AccessibilityFocusState private var readingTitle: Bool
    @State private var previewLog = false
    @State private var logCursor = LogCursor()
    @State private var exportName = "Scope.md"
    @State private var selected: UUID?
    @State private var scrollTarget: UUID?
    @State private var composing = false
    @State private var editing: Post?
    @State private var pendingDelete: Post?
    private enum RecordsSheet: String, Identifiable {
        case wifi, history
        var id: String { rawValue }
    }
    @State private var recordsSheet: RecordsSheet?
    @AppStorage("Scope.customCategories.v1") private var customCategories = "[]"
    @State private var category: String?
    @State private var search = ""
    @State private var project = ""
    @State private var codeOnly = false
    @State private var sameRef: MemoFields?
    @State private var date = Date()
    @State private var saved: [String:DayLog] = [:]
    @State private var drafts: [String:DayLog] = [:]
    private var history: [String:DayLog] { saved.merging(drafts) { _, draft in draft } }
    @State private var day = DayLog()
    @State private var loadedDay = ""
    @State private var draftBase: String?
    @State private var dayWindow: WindowDraft<DayDraft>?
    @State private var draftSelection: [String: UUID] = [:]
    @State private var lastDraftDay = DayLog()
    @State private var dayDraftIssue = ""
    @State private var comparison: LogComparison?
    @State private var activity: DayActivity?
    @State private var logOriginal = DayLog()
    private var cleanedDay: DayLog { day.preservingEntries(from: logOriginal) }
    private var needsReview: Bool {
        logChanged && cleanedDay.hasContent && DayDraft(cleanedDay, base: draftBase).needsReview(saved[key])
    }
    @State private var expandedItem: UUID?
    @State private var extraSummary = false
    @FocusState private var findingLog: Bool
    @AppStorage("Scope.projectLibrary.v1.proof") private var proofData = Data()
    @State private var query = ""
    @State private var onlyPending = false
    @State private var searchTag: String?
    @State private var typingLog = false
    @State private var tagFilter: String?
    @State private var enteringTag = false
    @State private var newTag = ""
    @State private var removeItem: LogItem?
    @State private var logsReady = false
    @State private var exporting = false
    @State private var document = MarkdownFile("")
    @State private var status = ""
    @State private var showFilters = false
    @FocusState private var searching: Bool
    private var logChanged: Bool { cleanedDay != (saved[key] ?? DayLog()) }
    private var logState: String {
        if !logsReady { return "" }
        if composition.pending { return "変換中" }
        if needsReview { return "競合あり" }
        if logChanged {
            if typingLog { return "入力中" }
            return drafts[key] == cleanedDay ? "下書き保存済み" : "未保存"
        }
        return saved[key] == nil ? "未記入" : "保存済み"
    }
    private var key: String { Self.dateKey(date) }
    static func dateKey(_ value: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: value)
    }
    private var notes: [Post] { notebook.posts.reversed().filter { $0.parentID == nil } }
    private var filtered: [Post] {
        notes.filter { p in
            (search.isEmpty || [p.memo?.title ?? "", p.text, p.memo?.code ?? "", p.memo?.reference ?? "", p.memo?.sourceURL?.absoluteString ?? "", p.memo?.displayCategory ?? ""].contains { $0.localizedCaseInsensitiveContains(search) }) &&
            (category == nil || p.memo?.displayCategory == category) &&
            (project.isEmpty || projectKey(p.memo?.project ?? "") == projectKey(project)) &&
            (!codeOnly || !(p.memo?.code ?? "").isEmpty || p.memo?.openableSource != nil) &&
            (sameRef == nil || (p.memo?.project == sameRef?.project && p.memo?.reference == sameRef?.reference && p.memo?.line == sameRef?.line && p.memo?.sourceURL == sameRef?.sourceURL))
        }
    }
    private func explicitTitle(_ post: Post) -> String? {
        guard let title = post.memo?.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
        return title
    }
    private func firstBodyLine(_ post: Post) -> String {
        post.text.split(whereSeparator: { $0.isNewline })
            .lazy.map { $0.trimmingCharacters(in: .whitespaces) }
            .first(where: { !$0.isEmpty }) ?? ""
    }
    private func name(_ post: Post) -> String {
        if let title = explicitTitle(post) { return title }
        let firstLine = firstBodyLine(post)
        return firstLine.isEmpty ? "無題のメモ" : firstLine
    }
    #if os(macOS)
    private func sidebarMemoRow(_ post: Post) -> some View {
        Button {
            search = ""; category = nil; project = ""; codeOnly = false; sameRef = nil
            selected = post.id; section = .memo; scrollTarget = post.id
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(name(post)).font(.callout).lineLimit(1)
                if explicitTitle(post) != nil {
                    Text(firstBodyLine(post)).font(.caption).foregroundStyle(muted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .foregroundStyle(section == .memo && selected == post.id ? ice : Color.white)
            .overlay(alignment:.leading) {
                if section == .memo && selected == post.id { Rectangle().fill(ice).frame(width:2) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
    }
    #endif
    private var logFile: URL? { notebook.dataFolder?.appendingPathComponent("scope-days-v1.json") }
    private func loadLogs() {
        guard let f = logFile else { return }
        do {
            if FileManager.default.fileExists(atPath: f.path) { saved = try JSONDecoder().decode([String:DayLog].self, from: Data(contentsOf: f)) }
            let prefix = "Scope.day."
            drafts = [:]
            for name in UserDefaults.standard.dictionaryRepresentation().keys where name.hasPrefix(prefix) {
                let dateKey = String(name.dropFirst(prefix.count).prefix(10))
                guard dateKey.count == 10, drafts[dateKey] == nil,
                      let draft = WindowDraft<DayDraft>(prefix + dateKey).value?.value,
                      draft.hasContent, draft != saved[dateKey] else { continue }
                drafts[dateKey] = draft
            }
            logsReady = true; openDay(); refreshJournal()
        } catch { logsReady = false; status = "ログを読み込めません。保存ファイルを確認してください。" }
    }
    private func openDay(selecting copy: UUID? = nil) {
        toolMessage = ""
        let window = WindowDraft<DayDraft>("Scope.day." + key, selecting: copy)
        dayWindow = window
        draftSelection[key] = window.selected
        do {
            let current = try LogJournal.reopened(saved:saved[key], draft:window.value)
            day = current.value
            draftBase = current.base
            drafts[key] = day.hasContent && day != saved[key] ? day : nil
        } catch {
            logsReady = false
            status = "ログの保存版を確認できませんでした。"
            return
        }
        logOriginal = day
        lastDraftDay = cleanedDay
        expandedItem = nil
        previewLog = false
        logCursor = LogCursor()
        extraSummary = false
        loadedDay = key; status = ""
    }
    private enum LogPosition: Equatable {
        case top, journal, project, row(String), reader
        var anchor: String? {
            switch self {
            case .top: return "today-log"
            case .journal: return "journal-header"
            case .project: return "project-log"
            case .row(let id): return id
            case .reader: return nil
            }
        }
    }

    private struct LogSession {
        let position: LogPosition
        let origin: Area
        let project: String?
    }

    // A date switch is a transaction: commit marked text, checkpoint the
    // current draft, then bind to the new date. Never fall through on failure.
    private func checkpointLog() -> Bool {
        composition.finish()
        return !composition.pending && persistDraft()
    }
    @discardableResult private func selectDate(_ target: Date) -> Bool {
        guard checkpointLog() else { return false }
        let reload = logSession == nil || Self.dateKey(target) != loadedDay || (try? dayWindow?.hasChanged()) == true
        date = target
        if reload {
            let expected = drafts[key]
            openDay(selecting: draftSelection[key])
            if logSession == nil, expected != drafts[key] {
                // A primary or alternative changed in another window. Do not
                // open a different version under the row that was just tapped.
                refreshJournal()
                status = "別のウインドウで下書きが変わりました。更新した一覧から選び直してください。"
                return false
            }
            if let session = logSession, case .row = session.position {
                logSession = LogSession(position:.journal, origin:session.origin, project:session.project)
                expandedLog = nil
                logTarget = "log-editor"
            }
        }
        return logsReady && key == loadedDay
    }

    private func openDate(_ string: String) {
        guard closeLog(returnToOrigin:false) else { return }
        let rows = journalRows.filter { $0.hit.date == string }
        if rows.count > 1 {
            utility = .day(string)
            return
        }
        if let row = rows.first { openHit(row.hit); return }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        if let target = format.date(from: string) { beginLog(target, position: .top) }
    }

    private func beginLog(_ target: Date, position: LogPosition, item: UUID? = nil, tag: String? = nil) {
        guard logsReady, selectDate(target) else { return }
        if let item, !day.items.contains(where: { $0.id == item }) {
            status = "この下書きに指定した記録がありません。保存版を確認してください。"
            return
        }
        let origin = logSession?.origin ?? section
        let project = logSession?.project ?? projectID
        if position != .project && position != .reader { projectID = nil; section = .development }
        logSession = LogSession(position: position, origin: origin, project: project)
        if case .row(let id) = position { expandedLog = id }
        else { expandedLog = nil }
        expandedItem = item
        if let tag { expandedItem = day.startProjectLog(tag, original:logOriginal) }
        previewLog = false
        extraSummary = false
        logCursor = LogCursor()
        tagFilter = nil
        toolMessage = ""
        status = ""
        logTarget = "log-editor"
    }

    @discardableResult private func closeLog(returnToOrigin: Bool = true) -> Bool {
        guard let session = logSession else { return true }
        guard checkpointLog() else { return false }
        logSession = nil
        if day != cleanedDay { day = cleanedDay }
        expandedItem = nil
        previewLog = false
        if returnToOrigin && session.position != .reader {
            projectID = session.project
            section = session.origin == .log ? .development : session.origin
            logTarget = session.position.anchor
        } else { logTarget = nil }
        refreshJournal()
        return true
    }

    @discardableResult private func persistDraft(afterSave: Bool = false) -> Bool {
        guard logsReady, loadedDay == key, var window = dayWindow else { return false }
        let value = cleanedDay
        guard afterSave || value != lastDraftDay || !dayDraftIssue.isEmpty else { return true }
        let next = value.hasContent && value != saved[key] ? DayDraft(value, base: draftBase) : nil
        do {
            try window.write(next)
            dayDraftIssue = ""
            dayWindow = window
            draftSelection[key] = window.selected
            lastDraftDay = value
            drafts[key] = next?.value
            if value == saved[key] { draftBase = try? value.digest() }
            return true
        } catch {
            let reason = (error as? DraftRecovery.Issue)?.localizedDescription ?? "下書きを保存できません。"
            dayDraftIssue = (afterSave ? "ログは保存済みです。" : "") + reason + " 画面を閉じずに再試行してください。"
            return false
        }
    }

    private func saveDay() {
        composition.finish()
        guard !composition.pending, let url = logFile, logsReady, loadedDay == key, cleanedDay.hasContent else { return }
        let draft = DayDraft(cleanedDay, base: draftBase)
        do {
            switch try DayArchive.commit(draft, date: key, at: url) {
            case .review(let other):
                saved[key] = other
                comparison = LogComparison(date: key, stored: other, draft: draft)
            case .saved(let days):
                let previous = saved[key]?.items ?? []
                if let changed = days[key]?.items.last(where: { !previous.contains($0) }) { remember(changed.tag) }
                saved = days
                day = days[key]!
                logOriginal = day
                draftBase = try day.digest()
                if persistDraft(afterSave: true) {
                    toolMessage = ""; status = "ログを保存しました。"
                    closeLog()
                }
                NotificationCenter.default.post(name: DayArchive.received, object: url)
            }
        } catch { status = "保存できません。下書きを残しました。保存版を確認してください。" }
    }

    private func combine(_ review: LogComparison) {
        guard key == review.date, cleanedDay == review.draft.value, let url = logFile,
              let latest = try? DayArchive.read(url)[key] else {
            comparison = nil; status = "記録が変わりました。もう一度確認してください。"; return
        }
        guard latest == review.stored else {
            saved[key] = latest
            comparison = LogComparison(date: key, stored: latest, draft: DayDraft(cleanedDay, base: draftBase))
            return
        }
        day = review.draft.retainingBoth(with: latest)
        logOriginal = day
        draftBase = try? latest.digest()
        saved[key] = latest
        expandedItem = nil
        persistDraft()
        comparison = nil
        toolMessage = "両方の内容を編集欄に反映しました。確認後に保存してください。"
    }
    private func go(_ area:Area) {
        if area == .log { showGeneralLog(); return }
        guard closeLog(returnToOrigin: false) else { return }
        projectID = nil
        expandedLog = nil
        section = area
    }
    private var backAction: (() -> Void)? {
        if logSession != nil { return { closeLog() } }
        if expandedLog != nil { return { expandedLog = nil } }
        if projectID != nil && section != .home { return { section = .home } }
        if projectID != nil || section == .log { return { go(.development) } }
        return nil
    }
    @ViewBuilder private var workspaceTools: some View {
        Button("報告を取り込む",action:openReport)
        Button("登録した報告") { readingReports = true }
        Button("今日のログを書く") { go(.log) }.keyboardShortcut("3",modifiers:.command).disabled(!logsReady)
        if logSession != nil || expandedLog != nil || section == .development {
            Button("ログを検索") { beginLogSearch() }
        } else if section != .memo && section != .log {
            Button("メモを検索") { go(.memo); searching = true }.keyboardShortcut("f",modifiers:.command)
        }
        Button("ゴミ箱") { utility = .trash }
        Button("並べ替え・アーカイブ") { utility = .order }
        Button("Wi-Fi同期") { recordsSheet = .wifi }.disabled(!notebook.ready || unsafeManagement)
        Button("管理データと復元",action:openManagement)
            .disabled(!notebook.ready || unsafeManagement)
        Button("以前の記録・同期") { recordsSheet = .history }.disabled(!notebook.ready || unsafeManagement)
        Button("ロック") { lock() }
        Link("旧起動ロゴの出典・ライセンス", destination: URL(string: "https://commons.wikimedia.org/wiki/File:SCP_Foundation_(emblem).svg")!)
    }
    private var todayRows:[TodayItem] {
        Today.items(day:todayKey,queue:homeQueue,info:[:],activities:dev.activities,scoped:dev.info,carryOverdue:true)
    }
    private func saveTask(_ plan:ProjectPlan, _ oldID:String?, _ extras:[UUID:TaskInfo]) throws {
        guard todayKey == Self.dateKey(Date()) else { throw LibraryIssue.stale }
        try storePlan(plan,replacing:oldID,launch:library?.launchID == plan.id, extras:extras,stay:true)
    }
    @ViewBuilder private func workspacePage(_ compact:Bool) -> some View {
        switch section {
        case .home where currentProject == nil:
            DevHome(compact:compact,day:todayKey,items:homeItems,started:running ?? dev.activeTodo,
                    start:beginTodo,toggle:toggleTodo,memo:{ composing = true },tasks:{ go(.tasks) },
                    order:{ utility = .taskOrder },log:{ go(.log) },canOrder:homeQueue.count > 1,
                    routineStatus:dev.personal?.routineStatus(on:todayKey),
                    editStage:{ openAction($0,scopedID:$1) },addTask:{ openAction(nil) })
        case .tasks:
            TaskBoard(day:todayKey,projects:homeQueue,info:dev.info,activities:dev.activities,
                      toggle:{ toggleStep($0,step:$1,stay:true) },save:saveTask,order:{ utility = .taskOrder },open:choose,
                      personal:dev.personal ?? PersonalTasks(),savePersonal:savePersonal,editStage:{ openAction($0,scopedID:$1) },
                      studyItems:homeItems)
        case .learn:
            LearningPage(entries:dev.learning ?? [],save:{ entry in
                try persistDev { try $0.addLearning(entry) }
            },report:openReport,tasks:{ go(.tasks) },addToday:addLearningToday,
                deleted:dev.deletedLearning ?? [],change:{ operation in
                    try persistDev { try $0.changeLearning(operation) }
                },day:todayKey,openingAllowed:library.map { dev.shouldOfferFirstLesson(on:todayKey,in:$0) } ?? false,
                routineStatus:dev.personal?.routineStatus(on:todayKey),
                plannedLesson:homeItems.first { $0.info.stage == .theory && !$0.done && !$0.isAdditionalStudy },
                firstLessonIsToday:library.map {
                    dev.hasTodaysFirstLesson(StudyStage.theory.initial,unit:LearningPlan.firstUnit,on:todayKey,in:$0)
                } ?? false)
        case .home,.development,.log: dashboard.buttonStyle(ScopeButton())
        case .memo: VStack(spacing:0) { archiveContent }.buttonStyle(ScopeButton())
        }
    }
    @ViewBuilder private var archiveContent: some View {
        #if os(macOS)
        HStack(spacing:12) {
            searchBox.frame(maxWidth:450)
                .onChange(of:search) { query in
                    if !query.isEmpty && section != .memo {
                        project = ""; sameRef = nil; category = nil; codeOnly = false
                        section = .memo
                    }
                }
            Spacer()
            Menu("日付別ログ") { logHistory }.fixedSize()
        }.padding(.horizontal,16).padding(.top,10)
        #endif
        #if os(iOS)
        ScrollViewReader { proxy in
            List {
                memoList
                if !status.isEmpty { Text(status).font(.callout).foregroundStyle(muted).scopeMemoListRow() }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(ground)
            .animation(reduced ? nil : ScopeMotion.disclosure, value: selected)
            .transition(ScopeMotion.panel(reduced: reduced))
            .task(id: scrollTarget) {
                guard let id = scrollTarget else { return }
                await Task.yield()
                proxy.scrollTo(id, anchor: .top)
                scrollTarget = nil
            }
        }
        #else
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    memoList
                    if !status.isEmpty { Text(status).font(.callout).foregroundStyle(muted) }
                }.padding(16).frame(maxWidth:1120,alignment:.leading).frame(maxWidth:.infinity)
            }
            .task(id:scrollTarget) {
                guard let id = scrollTarget else { return }
                await Task.yield()
                guard !Task.isCancelled else { return }
                withAnimation(reduced ? nil : ScopeMotion.screen) { proxy.scrollTo(id,anchor:.top) }
                scrollTarget = nil
            }
        }
        #endif
    }
    private var workspaceSurface: some View {
        WorkspaceFrame(selected: section == .log || (section == .home && projectID != nil) ? .development : section,
                       route: section, receipt:receipts.visible, back:backAction, go:go, memo:{ composing = true },
                       readingLog: showingReader) { compact in
            workspacePage(compact)
                .transition(ScopeMotion.panel(reduced: reduced, distance: 5))
        } tools: { workspaceTools }
        #if os(iOS)
        // Keep the original dashboard and its scroll offset alive under the reader.
        .opacity(showingReader ? 0 : 1)
        .disabled(showingReader)
        .allowsHitTesting(!showingReader)
        .accessibilityHidden(showingReader)
        .overlay { if showingReader { logReader } }
        #endif
        .task(id: receipts.visible?.id) {
            guard let receipt = receipts.visible else { return }
            if #available(macOS 14, iOS 17, *) {
                AccessibilityNotification.Announcement(receipt.message).post()
            }
            do { try await Task.sleep(nanoseconds: 2_400_000_000) } catch { return }
            receipts.expire(receipt.id)
        }
        .tint(ice)
        #if os(macOS)
        .focusedSceneValue(\.scopeRecords, ScopeRecordActions(writeLog: {
            if let item = currentProject { showLog(item,entry:nil) }
            else { showGeneralLog() }
        },canWrite:logsReady))
        #endif
        .sheet(item: $utility) { tool in utilityView(tool) }
        .sheet(item:$actionEditor) { route in
            actionEditorView(route)
        }
        .sheet(item:$managementReview) { review in
            ManagementPage(review:review) { action in
                try manage(action, expected:review.snapshot)
            }
        }
        .alert("Scope", isPresented:Binding(get:{ managementNotice != nil },set:{ if !$0 { managementNotice = nil } })) {
            Button("閉じる") {}
        } message: { Text(managementNotice ?? "") }
        .onChange(of:workspaceScene) { phase in
            if phase == .active { refreshTodoDay() }
        }
        .sheet(isPresented:$importingReport,onDismiss:{
            importSnapshot = nil
            receipts.didDismiss(.report)
        }) {
            ReportPage(projects:activeProjects,save:registerReport)
        }
        .sheet(isPresented:$readingReports) {
            ReportArchive(reports:dev.reports ?? [],projects:projects)
        }
        .onReceive(NotificationCenter.default.publisher(for: Self.managementBlocked)) { notice in
            guard let file = notice.object as? URL, file == devFile else { return }
            stopManagement()
        }
        .onReceive(NotificationCenter.default.publisher(for: DevArchive.changed)) { notice in
            guard let file = notice.object as? URL, file == devFile else { return }
            do {
                let latest = try DevArchive.read(file)
                if dev != latest { dev = latest; running = nil; refreshProjects() }
            } catch { stopManagement(); planIssue = error.localizedDescription }
        }
        .onChange(of: planData) { _ in refreshProjects(); refreshJournal() }
        .onChange(of: saved) { _ in refreshProjects(); refreshJournal() }
        .onChange(of: drafts) { _ in refreshJournal() }
        .alert("開発ログ", isPresented: Binding(get: { journalNotice != nil }, set: { if !$0 { journalNotice = nil } })) {
            Button("閉じる") {}
        } message: { Text(journalNotice ?? "") }
    }

    var body: some View {
        workspaceSurface
        .sheet(item: $planSheet) { route in
            PlanEditor(route: route, fields:dev.info[route.plan.identity] ?? [:]) { plan, launch in
                guard route.snapshot == planData, route.day == Self.dateKey(Date()) else { throw LibraryIssue.stale }
                if let plan {
                    try storePlan(plan, replacing: route.original, launch: launch)
                } else {
                    guard let id = route.original, let expected = route.removalSnapshot else { throw LibraryIssue.stale }
                    try manage(.delete(id),expected:expected)
                }
            }
        }
        .sheet(item: $actionSheet) { route in
            NextActionEditor(route: route) { title in
                guard route.snapshot == planData, route.opened == Self.dateKey(Date()) else { throw LibraryIssue.stale }
                guard ReportDraft.blockedOwner(title) == nil else { throw ReportDraft.Issue.ownership }
                var plan = route.plan
                guard plan.editNext(route.step, title: title) else { throw LibraryIssue.stale }
                try storePlan(plan, replacing: route.projectID, launch: library?.launchID == plan.id, consuming:route.proposed)
                if route.stayOnHome { projectID = nil }
            }
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in
            refreshTodoDay()
        }
        .alert("計画を保存できません", isPresented: Binding(get: { planIssue != nil }, set: { if !$0 { planIssue = nil } })) {
            Button("閉じる") { }
        } message: { Text(planIssue ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: Notebook.worked)) { event in
            if let project = event.object as? String { remember(project) }
        }
        .task(id: day) {
            typingLog = logChanged
            try? await Task.sleep(nanoseconds: 550_000_000)
            if !Task.isCancelled { typingLog = false }
        }
        .onChange(of: notebook.posts) { _ in refreshProjects() }
        .onAppear { refreshProjects() }
        #if os(macOS)
        .font(.system(size: 15, weight: .light))
        #endif
        .task(id: notebook.ready) { if notebook.ready { startWorkspace() } }
        .alert("保存のお知らせ", isPresented: Binding(get: { notebook.problem != nil }, set: { if !$0 { notebook.problem = nil } })) {
            Button("閉じる") {}
            if !notebook.ready { Button("再試行") { Task { await notebook.open() } } }
        } message: { Text(notebook.problem ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: DayArchive.received)) { notice in
            guard let url = notice.object as? URL, url == logFile, let updated = try? DayArchive.read(url) else { return }
            let editing = logSession != nil || composition.pending || (logChanged && day.hasContent)
            let changed = saved[key] != updated[key]
            saved = updated
            if changed && !editing { openDay(selecting:draftSelection[key]); refreshJournal() }
            if changed && editing { status = "新しい保存版があります。下書きと比較してください。" }
        }
        .onChange(of: date) { _ in if loadedDay != key { openDay(selecting:draftSelection[key]) } }
        .onChange(of: day) { value in
            guard loadedDay == key else { return }
            if value.recordable != saved[key] { status = "" }
            persistDraft()
        }
        .onChange(of: section) { destination in
            if destination != .development && !(destination == .home && currentProject != nil) {
                closeLog(returnToOrigin:false)
            }
        }
        .sheet(item: $activity) { snapshot in
            DayActivityView(activity: snapshot) { selected in
                guard loadedDay == key, key == snapshot.date, snapshot == activitySnapshot() else {
                    activity = nil
                    toolMessage = "記録が変わりました。取り込み内容をもう一度確認してください。"
                    return
                }
                let count = snapshot.append(selected, to: &day)
                toolMessage = String(count) + "件を下書きに追加しました。確認してログを保存してください。"
                persistDraft()
                activity = nil
            }
        }
        .sheet(item: $comparison) { item in
            LogComparisonView(item: item) { combine(item) }
        }
        .onChange(of: composing) { showing in
            if showing { receipts.begin() }
        }
        .sheet(isPresented: $composing, onDismiss: { receipts.didDismiss(.memo) }) {
            ScopeComposer(project: currentProject) { receipts.didSave(.memo) }
                .environmentObject(notebook)
        }
        .sheet(item: $linking) { post in
            ScopeMemoEdit(post: post, suggestedProject: currentProject?.name).environmentObject(notebook)
        }
        .sheet(item: $editing) { post in ScopeMemoEdit(post: post).environmentObject(notebook) }
        .alert("ゴミ箱に移動しますか？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { post in
            Button("キャンセル", role: .cancel) {}
            Button("削除する", role: .destructive) {
                Task {
                    if let error = await notebook.deleteMemo(post) { status = error }
                    else { if selected == post.id { selected = nil }; status = "ゴミ箱に移動しました。" }
                }
            }
        } message: { _ in
            Text("この端末の「… → ゴミ箱」から復元できます。同期済みの別の端末には残ります。")
        }
        .sheet(item: $recordsSheet) { route in
            VStack {
                if route == .history { HStack { Spacer(); Button("閉じる") { recordsSheet = nil } }.padding(8) }
                if unsafeManagement {
                    Text(ManagementStore.Issue.pending.localizedDescription)
                } else {
                    Home(showingSync: route == .wifi).environmentObject(notebook)
                }
            }
                #if os(macOS)
                .frame(minWidth: 580, minHeight: 500)
                #endif
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: MarkdownFile.markdown, defaultFilename: exportName) { result in
            if case .failure = result { journalNotice = "書き出しを完了できませんでした。" }
        }
        .fontWeight(.light)
    }
    private var codeToggle: some View { Button("コード付きのみ") { codeOnly.toggle() }.buttonStyle(ScopeButton(primary: codeOnly)) }
    private var searchBox: some View {
        HStack {
            #if os(macOS)
            Button {
                searching = true
            } label: { Image(systemName:"magnifyingglass") }
                .buttonStyle(ScopePressStyle()).keyboardShortcut("f",modifiers:.command)
                .accessibilityLabel("メモを検索")
                .help("検索（⌘F）")
            #else
            Image(systemName:"magnifyingglass")
            #endif
            TextField("メモ・コードを検索", text: $search).focused($searching)
            if !search.isEmpty {
                Button { search = ""; searching = true } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(ScopePressStyle()).accessibilityLabel("検索をクリア")
            }
        }.scopeField()
    }
    private var projectControl: some View {
        Menu(project.isEmpty ? "すべてのプロジェクト" : project) {
            Button("すべてのプロジェクト") { project = "" }
            ForEach(projects) { item in Button(item.name) { project = item.name } }
        }
    }
    private var filterLabels: [String] {
        let base = ScopeLabels.builtIn + ScopeLabels.custom(customCategories)
        let received = Set(notes.compactMap { $0.memo?.customCategory }).subtracting(base)
        return base + received.sorted()
    }
    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button("すべて") { withAnimation(reduced ? nil : ScopeMotion.press) { category = nil } }.buttonStyle(ScopeButton(primary: category == nil))
                ForEach(filterLabels, id: \.self) { label in
                    Button(label) { withAnimation(reduced ? nil : ScopeMotion.press) { category = label } }.buttonStyle(ScopeButton(primary: category == label))
                }
            }
        }
    }
    @ViewBuilder private var memoList: some View {
        #if os(macOS)
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("LOCAL ARCHIVE").font(.caption).foregroundStyle(muted)
                Text("メモ一覧").font(boardTitle)
                Text("件名を選んで本文とコードを表示").font(.callout).foregroundStyle(muted)
            }
            Spacer()
            VStack(alignment: .leading) { Text("表示中").font(.caption); Text(String(format: "%02d", filtered.count) + " 件").font(.title.monospacedDigit()) }
        }.padding(20).background(panel).overlay(Rectangle().strokeBorder(rule)).overlay(alignment: .leading) { Rectangle().fill(.white).frame(width: 3) }
        ViewThatFits(in: .horizontal) { HStack { filterBar; Spacer(); projectControl; codeToggle }; VStack(alignment: .leading) { filterBar; HStack { projectControl; codeToggle } } }
        HStack { Text("番号"); Text("件名"); Spacer(); Text("分類・操作") }.font(.caption).foregroundStyle(muted).padding(8).background(panel)
        #else
        VStack(alignment: .leading, spacing: 12) {
            HStack { searchBox; Button(showFilters ? "絞り込み −" : "絞り込み ＋") { withAnimation(reduced ? nil : ScopeMotion.detail) { showFilters.toggle() } } }
            if showFilters {
                HStack { projectControl; codeToggle }
                    .transition(ScopeMotion.panel(reduced: reduced, distance: 5))
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LOCAL ARCHIVE").font(.caption2).foregroundStyle(muted)
                    Text("メモ一覧").font(.title3.weight(.light)).accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("表示中").font(.caption2).foregroundStyle(muted)
                    Text(String(format: "%02d", filtered.count) + " 件").font(.body.monospacedDigit())
                }.accessibilityElement(children: .combine)
            }
            .padding(.vertical, 8).padding(.horizontal, 14)
            .background(panel).overlay(Rectangle().strokeBorder(rule))
            .overlay(alignment: .leading) { Rectangle().fill(.white).frame(width: 3) }
            filterBar
        }.scopeMemoListRow()
        #endif
        if sameRef != nil {
            Button("同じ参照の絞り込みを解除") { sameRef = nil }.scopeMemoListRow()
        }
        #if os(macOS)
        Divider()
        #endif
        if filtered.isEmpty {
            Text(notes.isEmpty ? "「＋ メモを書く」で最初のメモを作成できます。" : "一致するメモはありません。")
                .foregroundStyle(muted).scopeMemoListRow()
        }
        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, p in
            let header = Button {
                ScopeMotion.feedback()
                #if os(iOS)
                // The selected detail is an independent list row; don't resize the swipeable header.
                selected = selected == p.id ? nil : p.id
                #else
                withAnimation(reduced ? nil : ScopeMotion.disclosure) {
                    selected = selected == p.id ? nil : p.id
                }
                #endif
            } label: {
                    HStack {
                        #if os(macOS)
                        Text(String(format: "%02d", index + 1)).font(.caption).foregroundStyle(muted)
                        #endif
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name(p)).lineLimit(2).font(.body.weight(.light))
                            if let project = p.memo?.project, !project.isEmpty { Text(displayProject(project)).font(.caption).foregroundStyle(muted) }
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            HStack(spacing: 4) {
                                Text(selected == p.id ? "閉じる" : "開く")
                                Image(systemName: "chevron.down").font(.caption2)
                                    .rotationEffect(.degrees(selected == p.id ? 180 : 0))
                            }.font(.callout).foregroundStyle(ice).fixedSize(horizontal: true, vertical: false)
                            if let category = p.memo?.displayCategory, !category.isEmpty {
                                Text(category).font(.caption).foregroundStyle(muted)
                            }
                        }
                    }.padding(8).frame(minHeight: 52).background(ground)
                    .contentShape(Rectangle())
                }.buttonStyle(ScopePressStyle())
                .accessibilityValue(selected == p.id ? "展開中" : "閉じています")
            #if os(iOS)
            header.id(p.id).scopeMemoListRow()
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    if p.kind == .note {
                        Button { pendingDelete = p } label: { Label("削除", systemImage: "trash") }
                            .tint(.red)
                            .disabled(notebook.busy)
                            .accessibilityIdentifier("scope-swipe-delete")
                    }
                }
            if selected == p.id {
                memoDetails(p).scopeMemoListRow()
                    .transition(reduced ? .identity : .opacity.combined(with: .offset(y: -6)))
            }
            #else
            VStack(alignment: .leading, spacing: 10) {
                header
                if selected == p.id {
                    memoDetails(p).transition(reduced ? .identity : .opacity.combined(with:.offset(y:-6)))
                }
            }.id(p.id).scopeMemoListRow()
            Divider()
            #endif
        }
    }
    private func memoDetails(_ post: Post) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            noteText(post)
            if post.kind == .note { linkedRows(post) }
            referencePane(post)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(ground)
    }
    private func noteText(_ p: Post) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MEMO").font(.caption).foregroundStyle(muted)
                Spacer()
                if p.kind == .note {
                    memoTools(p)
                    Button { editing = p } label: { Label("編集", systemImage: "pencil") }
                }
            }
            if p.kind == .note {
                proofLabel(SyncProof.memo(p.id), SyncProof.revision(p.memoHistory?.last))
            }
            Text(p.text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Button("Markdownをコピー") {
                        let ref = (p.memo?.reference ?? "") + (p.memo?.line.map { ":\($0)" } ?? "")
                        let source = p.memo?.sourceURL.map { "\n\n" + $0.absoluteString } ?? ""
                        copyText(p.text + (ref.isEmpty ? "" : "\n\n" + ref) + source + (p.memo?.code.map { "\n\n```\n" + $0 + "\n```" } ?? ""))
                    }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    @ViewBuilder private func referencePane(_ p: Post) -> some View {
        if let m = p.memo, !(m.reference ?? "").isEmpty || m.openableSource != nil || !(m.code ?? "").isEmpty {
            let path = m.reference ?? ""
            VStack(alignment: .leading, spacing: 0) {
                HStack { Text(path.isEmpty ? "参照コード" : path).fixedSize(horizontal: false, vertical: true); Spacer(); if let line = m.line { Text("L\(line)").foregroundStyle(.black).padding(3).background(.white, in: RoundedRectangle(cornerRadius: 4)) } }
                    .font(.caption).padding(8)
                Divider()
                if let code = m.code {
                    ForEach(Array(code.components(separatedBy: "\n").enumerated()), id: \.offset) { offset, value in
                        HStack(alignment: .top, spacing: 8) { Text(String(offset + 1)).foregroundStyle(muted); Divider(); Text(value).textSelection(.enabled) }
                            .font(.callout).padding(5).frame(maxWidth: .infinity, alignment: .leading)
                            .background(m.line == offset + 1 ? Color.white.opacity(0.13) : .clear)
                    }
                }
                Divider()
                if let source = m.openableSource {
                    Link(destination: source) { Label("元のページを開く", systemImage: "arrow.up.right.square") }
                        .padding(.horizontal, 8).padding(.top, 8)
                }
                ViewThatFits(in: .horizontal) {
                    HStack { refButtons(m, path) }
                    VStack(alignment: .leading) { refButtons(m, path) }
                }.padding(7)
            }.background(ground, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(rule))
        } else if let code = p.memo?.code, !code.isEmpty {
            Text(code).font(.callout).textSelection(.enabled)
        } else { Text("ファイル参照は未登録です。").font(.caption).foregroundStyle(muted) }
    }
    @ViewBuilder private func refButtons(_ m: MemoFields, _ path: String) -> some View {
        if !path.isEmpty || m.openableSource != nil {
            Button("同じ参照の記録") { sameRef = m }
            Button("参照をコピー") { copyText(m.sourceURL?.absoluteString ?? (path + (m.line.map { ":\($0)" } ?? ""))) }
        }
    }
    private var availableTags: [String] {
        let used = Set((history.values.flatMap(\.tags) + day.tags + projects.map(\.name)).map(displayProject))
        let base = LogItem.presets.map(displayProject).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return base + used.subtracting(base).sorted()
    }

    private var historyKeys: [String] {
        let records = history
        return records.keys.filter { dateKey in
            guard let tagFilter else { return true }
            return records[dateKey]?.tags.contains(where: { projectKey($0) == projectKey(tagFilter) }) == true
        }.sorted(by: >)
    }

    @ViewBuilder private var logHistory: some View {
        let records = history
        Text("保存済みのログはWi-Fiで手動同期できます。").font(.caption).foregroundStyle(muted)
        if records.isEmpty && logsReady { Text("ログはまだありません。").font(.caption) }
        if records.values.contains(where: { !$0.items.isEmpty }) || tagFilter != nil {
            Menu {
                Button("すべてのタグ") { tagFilter = nil }
                ForEach(availableTags, id: \.self) { tag in
                    Button(tag) { tagFilter = tag }
                }
            } label: {
                Label(tagFilter ?? "すべてのタグ", systemImage: "line.3.horizontal.decrease.circle")
                    .font(.callout)
            }.menuStyle(.button)
            if historyKeys.isEmpty { Text("該当する記録はありません。").font(.caption) }
        }
        ForEach(historyKeys, id: \.self) { dateKey in
            Button {
                if let tagFilter, let hit = LogHit.search([dateKey:records[dateKey] ?? DayLog()],tag:tagFilter,library:library ?? ProjectLibrary()).first {
                    openHit(hit)
                } else { openDate(dateKey) }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(dateKey).font(.callout.monospacedDigit())
                    if drafts[dateKey] != nil {
                        Text("下書き").font(.caption).foregroundStyle(muted)
                    }
                    if let record = records[dateKey] {
                        if !record.tags.isEmpty {
                            Text(record.tags.map(displayProject).joined(separator: " · ")).font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        let preview = record.items.last(where: { !$0.preview.isEmpty && (tagFilter == nil || projectKey($0.tag) == projectKey(tagFilter ?? "")) })?.preview
                            ?? [record.text, record.goal, record.next].compactMap { $0 }
                                .first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                        if let preview {
                            Text(preview.trimmingCharacters(in: .whitespacesAndNewlines))
                                .lineLimit(1).font(.caption).foregroundStyle(muted)
                        }
                    }
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(logSession != nil && key == dateKey ? panel : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle())
        }
    }

    private struct JournalRow: Identifiable {
        let hit: LogHit
        let title: String
        var id: String { hit.id }

        init(_ hit: LogHit, source: String) {
            self.hit = hit
            // Summaries can consist solely of a goal, references or a next step.
            let fallback = hit.body.isEmpty ? hit.next : hit.body
            let hasText = source.contains { !$0.isWhitespace }
            let heading = LogJournal.title(hasText ? source : hit.next.isEmpty ? fallback : hit.next)
            title = heading.isEmpty ? "無題のログ" : heading
        }
    }

    // Keep the list stable while editing: emptying a body momentarily must not
    // remove its row (or force parsing every other day on each keystroke).
    private func refreshJournal() {
        guard logSession == nil else { return }
        let records = history
        journalRows = LogJournal.rows(records, library: library ?? ProjectLibrary()).compactMap { hit in
            hit.source(in: records).map { JournalRow(hit, source: $0) }
        }
        if let expandedLog, !journalRows.contains(where: { $0.id == expandedLog }) {
            self.expandedLog = nil
            journalNotice = "このログは一覧から削除されました。"
        }
    }

    private func addItem(_ tag: String) {
        composition.finish()
        guard !composition.pending else { return }
        let move = expandedItem == nil && saved[key]?.hasSummary != true && day.hasSummary
        expandedItem = day.addJournalItem(tag: tag, movingSummary: move)
        logCursor = LogCursor()
        previewLog = false
        logTarget = "log-editor"
    }

    private func chooseEntry(_ id: UUID?) {
        guard checkpointLog() else { return }
        expandedItem = id
        previewLog = false
        logCursor = LogCursor()
        logTarget = "log-editor"
    }

    private func shiftDate(_ offset: Int) {
        if let target = Calendar.current.date(byAdding: .day, value: offset, to: date) { selectDate(target) }
    }

    private func beginLogSearch() {
        guard logSession == nil || checkpointLog() else { return }
        searchTag = tagFilter; onlyPending = false; query = ""; utility = .lookup
    }

    private func logSearchButton(_ identifier: String, shortcut: Bool = true) -> some View {
        Button { beginLogSearch() } label: {
            Image(systemName:"magnifyingglass").frame(width:44,height:44).contentShape(Rectangle())
        }.accessibilityLabel("ログを検索").accessibilityIdentifier(identifier)
            .foregroundStyle(ice).buttonStyle(ScopePressStyle())
            .keyboardShortcut(shortcut ? KeyboardShortcut("f",modifiers:.command) : nil)
    }

    private var logDate: some View {
        HStack(spacing: 0) {
            Button { shiftDate(-1) } label: {
                Image(systemName:"chevron.left").frame(width:44,height:44).contentShape(Rectangle())
            }.accessibilityLabel("前日").accessibilityIdentifier("log-previous-day")
            ScopeDateField(title: "日付", selection: Binding(get: { date }, set: { selectDate($0) }))
                .accessibilityIdentifier("log-editor-date")
            Button { shiftDate(1) } label: {
                Image(systemName:"chevron.right").frame(width:44,height:44).contentShape(Rectangle())
            }.accessibilityLabel("翌日").accessibilityIdentifier("log-next-day")
            Spacer(minLength:0)
            #if os(macOS)
            logSearchButton("log-editor-search")
            #endif
            if key != Self.dateKey(Date()) {
                Button { selectDate(Date()) } label: { Text("今日").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("今日のログ")
            }
        }.buttonStyle(ScopePressStyle()).foregroundStyle(ice)
    }

    // Pin bindings to a date AND a UUID. A delayed end-edit notification from
    // TextKit must never be written into a different day's untagged body.
    private func logBinding(next: Bool = false) -> Binding<String> {
        let stamp = key, id = expandedItem
        return Binding(get: {
            guard loadedDay == stamp else { return "" }
            if let id {
                guard let item = day.items.first(where: { $0.id == id }) else { return "" }
                return next ? item.next : item.text
            }
            return next ? day.next ?? "" : day.text
        }, set: { value in
            guard loadedDay == stamp, id == expandedItem, logSession != nil else { return }
            if let id {
                guard let i = day.items.firstIndex(where: { $0.id == id }) else { return }
                if next { day.items[i].next = value } else { day.items[i].text = value }
            } else if next { day.next = value } else { day.text = value }
        })
    }

    private var editorActions: some View {
        HStack(spacing: 12) {
            Button { closeLog() } label: {
                Text("閉じる").frame(minWidth:44,minHeight:44).contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle()).accessibilityIdentifier("log-close")
                .accessibilityHint("編集した内容を下書きに残します")
                #if os(iOS)
                .keyboardShortcut("w", modifiers: .command)
                #else
                .keyboardShortcut(.cancelAction)
                #endif
            Spacer(minLength: 0)
            Button {
                composition.finish()
                guard !composition.pending else { return }
                previewLog.toggle()
                logTarget = "log-editor"
            } label: {
                Text(previewLog ? "原文を編集" : "プレビュー").frame(minHeight:44).contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle()).accessibilityIdentifier("log-preview")
            Button(needsReview ? "比較" : "保存") { saveDay() }
                .buttonStyle(ScopeButton(primary:true))
                .keyboardShortcut("s", modifiers:.command)
                .disabled(!logsReady || (!composition.pending && !cleanedDay.hasContent) || loadedDay != key)
                .accessibilityLabel(needsReview ? "比較して保存" : "ログを保存")
                .accessibilityIdentifier("log-save")
        }.foregroundStyle(ice).font(.callout)
    }

    @ViewBuilder private var editorMessages: some View {
        if let dayWindow {
            DraftSwitcher(window: dayWindow) { id in
                if checkpointLog() { openDay(selecting: id) }
            }.id(dayWindow.key)
        }
        if !dayDraftIssue.isEmpty {
            Text(dayDraftIssue).font(.callout).foregroundStyle(ice)
            Button("下書きの更新を再試行") { _ = checkpointLog() }
        }
        if let id = expandedItem,
           day.items.first(where: { $0.id == id })?.preview.isEmpty == true,
           logOriginal.items.contains(where: { $0.id == id }) {
            Text("空欄のままなら元の記録を残します。取り除くには「タグ・詳細」を開いてください。")
                .font(.callout).foregroundStyle(ice)
        }
        if !logChanged, SyncProof.read(proofData).conflicts.contains(SyncProof.day(key)) {
            Text("両端末に異なる保存版があります。内容を確認してください。").font(.callout).foregroundStyle(ice)
        }
        if needsReview {
            Text("保存版と下書きが異なります。保存前に両方の内容を確認してください。").font(.callout).foregroundStyle(ice)
        }
        if !toolMessage.isEmpty { Text(toolMessage).font(.callout).foregroundStyle(ice) }
        if !status.isEmpty { Text(status).font(.callout).foregroundStyle(ice) }
    }

    private var editorExtras: some View {
        VStack(alignment:.leading, spacing:10) {
            TextField("次の一手（任意）", text:logBinding(next:true),axis:.vertical)
                .scopeField().accessibilityLabel("次の一手")
            TextField("この日のゴール",text:Binding(get:{ day.goal ?? "" },set:{ day.goal = $0 }),axis:.vertical).scopeField()
            TextField("関連メモ・コミット",text:$day.refs,axis:.vertical).scopeField()
            HStack(spacing:4) {
                Menu {
                    ForEach(availableTags, id: \.self) { tag in
                        Button(tag) { addItem(tag) }
                    }
                    Divider()
                    Button("新しいタグを作成") { newTag = ""; enteringTag = true }
                } label: {
                    Label(expandedItem == nil && saved[key]?.hasSummary != true ? "タグを付ける" : "タグ付きで追加",
                          systemImage:"tag")
                }.accessibilityLabel("タグ付きログを追加")
                Spacer(minLength:0)
                logMenu
            }
            if let id = expandedItem, let item = day.items.first(where: { $0.id == id }) {
                HStack {
                    Menu("タグを変更") {
                        ForEach(availableTags, id: \.self) { tag in
                            Button(tag) {
                                if let i = day.items.firstIndex(where: { $0.id == id }) { day.items[i].tag = tag }
                            }
                        }
                    }
                    Spacer()
                    Button { removeItem = item } label: { Image(systemName:"trash").frame(minHeight:44) }
                        .accessibilityLabel("この項目を取り除く")
                }
            }
            activityButton.buttonStyle(ScopePressStyle()).foregroundStyle(ice).frame(minHeight:44)
            if !composition.pending, !logChanged, let record = saved[key] {
                Text(SyncProof.read(proofData).label(SyncProof.day(key),try? record.digest())).font(.callout).foregroundStyle(muted)
            }
        }
        .alert("新しいタグ",isPresented:$enteringTag) {
            TextField("タグ名",text:$newTag)
            Button("キャンセル",role:.cancel) {}
            Button("追加") {
                let name = newTag.trimmingCharacters(in:.whitespacesAndNewlines)
                addItem(availableTags.first { $0.localizedCaseInsensitiveCompare(name) == .orderedSame } ?? name)
            }.disabled(newTag.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }
        .alert("この項目を取り除きますか？", isPresented:Binding(
            get:{ removeItem != nil },set:{ if !$0 { removeItem = nil } }
        ), presenting:removeItem) { item in
            Button("キャンセル",role:.cancel) {}
            Button("取り除く",role:.destructive) {
                day.items.removeAll { $0.id == item.id }
                expandedItem = nil
                previewLog = false
                logCursor = LogCursor()
            }
        } message: { item in Text(item.tag + " の選択した項目を編集中のログから取り除きます。") }
    }

    private var logEditor: some View {
        let binding = logBinding()
        let id = key + (expandedItem?.uuidString ?? "summary")
        #if os(macOS)
        let height: CGFloat = 294
        #else
        let height: CGFloat = 182
        #endif
        return VStack(alignment:.leading, spacing:6) {
            editorActions
            logDate
            if !day.items.isEmpty {
                Menu {
                    Button("1日のまとめ") { chooseEntry(nil) }
                    ForEach(day.items) { row in
                        Button(displayProject(row.tag) + "　" + String(row.preview.prefix(24))) { chooseEntry(row.id) }
                    }
                } label: {
                    Text(day.items.first(where: { $0.id == expandedItem }).map { displayProject($0.tag) } ?? "1日のまとめ")
                        .lineLimit(1)
                }.accessibilityLabel("この日の記録を選択").frame(minHeight:44)
            }
            if previewLog {
                if binding.wrappedValue.isEmpty { Text("本文はまだありません。").foregroundStyle(muted) }
                else { LogMarkdownView(source: binding.wrappedValue).padding(.vertical,8) }
            } else {
                ScopeEditor(composition:composition,placeholder:"ログ本文",text:binding,height:height,
                            autofocus:true, cursor:logCursor)
                    .id(id).accessibilityIdentifier("scope-daily-body")
            }
            HStack(spacing:8) {
                Button {
                    composition.finish()
                    withAnimation(reduced ? nil : ScopeMotion.disclosure) { extraSummary.toggle() }
                } label: {
                    Label("タグ・詳細",systemImage:extraSummary ? "chevron.up" : "chevron.down")
                        .frame(minHeight:44).contentShape(Rectangle())
                }.buttonStyle(ScopePressStyle()).foregroundStyle(ice).accessibilityIdentifier("log-more")
                    .accessibilityValue(extraSummary ? "展開中" : "折りたたみ中")
                Spacer(minLength:0)
                Text(logState).foregroundStyle(muted)
                #if os(iOS)
                if logSession?.position == .reader || logSession?.position == .project {
                    logSearchButton("log-editor-search")
                }
                #endif
            }.font(.callout)
            editorMessages
            if extraSummary { editorExtras.transition(ScopeMotion.item(reduced:reduced)) }
        }.frame(maxWidth:.infinity,alignment:.leading)
            .id("log-editor").transition(ScopeMotion.item(reduced:reduced))
    }

    private func toggleLog(_ hit: LogHit) {
        #if os(iOS)
        openHit(hit)
        #else
        guard closeLog(returnToOrigin: false) else { return }
        guard hit.source(in:history) != nil else { return }
        withAnimation(reduced ? nil : ScopeMotion.disclosure) {
            expandedLog = expandedLog == hit.id ? nil : hit.id
        }
        #endif
    }

    private func editLog(_ hit: LogHit) {
        guard expandedLog == hit.id, logSession == nil, hit.source(in: history) != nil else { return }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let target = f.date(from:hit.date), Self.dateKey(target) == hit.date else { return }
        #if os(iOS)
        let position = LogPosition.reader
        #else
        let position: LogPosition = currentProject == nil ? .row(hit.id) : .project
        #endif
        beginLog(target,position:position,item:hit.itemID)
        if logSession == nil && !status.isEmpty { journalNotice = status }
    }

    private func journalRow(_ row: JournalRow) -> some View {
        let hit = row.hit
        #if os(macOS)
        let open = expandedLog == row.id
        #else
        // The list behind the overlay must not resize while reading.
        let open = false
        #endif
        return VStack(alignment:.leading,spacing:0) {
            Button { toggleLog(hit) } label: {
                HStack(spacing:10) {
                    VStack(alignment:.leading,spacing:5) {
                        let metadata = textSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment:.leading, spacing:3))
                            : AnyLayout(HStackLayout(spacing:10))
                        metadata {
                            Text(verbatim:hit.date).layoutPriority(1)
                            Text(verbatim:hit.tag).foregroundStyle(ice).lineLimit(1)
                            if drafts[hit.date] != nil { Text("下書き").foregroundStyle(ice) }
                        }.font(.footnote.weight(.light)).foregroundStyle(muted)
                        if !open {
                            Text(verbatim:row.title).font(boardBody)
                                .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                        }
                    }
                    Spacer(minLength:0)
                    #if os(macOS)
                    Image(systemName:"chevron.down").font(.callout.weight(.light)).foregroundStyle(ice)
                        .rotationEffect(.degrees(open ? 180 : 0)).accessibilityHidden(true)
                    #endif
                }.multilineTextAlignment(.leading)
                    .padding(.vertical,13).frame(maxWidth:.infinity,minHeight:48,alignment:.leading)
                    .contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle())
                .accessibilityIdentifier("log-row-" + row.id)
                #if os(macOS)
                .accessibilityValue(open ? "展開中" : "折りたたみ中")
                .accessibilityHint(open ? "このログを閉じます" : "ログ全文と操作を表示します")
                #else
                .accessibilityHint("ログの全文を開きます")
                #endif
            #if os(macOS)
            if logSession?.position == .row(row.id) { logEditor }
            else if open, let source = hit.source(in: history) {
                journalDetail(hit,source:source).transition(ScopeMotion.item(reduced:reduced))
            }
            #endif
            Divider()
        }.id(row.id)
    }

    @ViewBuilder private func journalSourceActions(_ hit: LogHit) -> some View {
        Button {
            guard expandedLog == hit.id, let source = hit.source(in: history) else { return }
            copyText(source)
        } label: {
            Label("原文コピー", systemImage:"doc.on.doc").frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.accessibilityIdentifier("log-copy")
        Button {
            guard expandedLog == hit.id, let source = hit.source(in: history) else { return }
            exportName = hit.date + ".md"
            document = MarkdownFile(source)
            exporting = true
        } label: {
            Label("書き出し", systemImage:"square.and.arrow.up").frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.accessibilityLabel("Markdownで書き出し").accessibilityIdentifier("log-export")
    }

    @ViewBuilder private func journalDocument(_ hit: LogHit, source: String) -> some View {
        if hit.itemID == nil, let goal = history[hit.date]?.goal, !goal.isEmpty {
            Text(verbatim:"ゴール　" + goal).font(.callout.weight(.light)).foregroundStyle(muted)
        }
        if !source.isEmpty { LogMarkdownView(source:source) }
        if !hit.next.isEmpty { Text(verbatim:"次の一手　" + hit.next).font(.body.weight(.light)).foregroundStyle(ice) }
        if hit.itemID == nil, let refs = history[hit.date]?.refs, !refs.isEmpty {
            Text(verbatim:"関連　" + refs).font(.callout.weight(.light)).foregroundStyle(muted)
        }
    }

    #if os(macOS)
    private var showingReader: Bool { false }

    private func journalDetail(_ hit:LogHit, source:String) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:16) {
                Button { editLog(hit) } label: { Text("編集").frame(minWidth:44,minHeight:44).contentShape(Rectangle()) }
                    .accessibilityIdentifier("log-edit")
                journalSourceActions(hit).labelStyle(.titleOnly)
                logSearchButton("log-reader-search")
            }.font(.callout.weight(.light)).foregroundStyle(ice).buttonStyle(ScopePressStyle())
            journalDocument(hit, source:source)
            Button { toggleLog(hit); logTarget = currentProject == nil ? hit.id : "project-log" } label: {
                Label("閉じる",systemImage:"chevron.up").frame(minHeight:44).contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle()).foregroundStyle(ice).accessibilityIdentifier("log-collapse")
                .keyboardShortcut(.cancelAction)
        }.padding(.bottom,10)
    }
    #else
    private var showingReader: Bool {
        logSession?.position == .reader || (expandedLog != nil && logSession == nil)
    }

    private func readerHeader(_ row: JournalRow) -> some View {
        HStack(spacing:4) {
            Button { expandedLog = nil } label: {
                HStack(spacing:3) {
                    Image(systemName:"chevron.left")
                    if !textSize.isAccessibilitySize { Text("戻る") }
                }.frame(minWidth:44,minHeight:44).contentShape(Rectangle())
            }.accessibilityLabel("戻る").accessibilityIdentifier("log-reader-back")
                .keyboardShortcut("[", modifiers: .command)
            VStack(alignment:.leading,spacing:2) {
                Text(verbatim:row.hit.date).font(.caption.weight(.light)).foregroundStyle(muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(verbatim:row.title).lineLimit(1).foregroundStyle(DevStyle.ink)
                    .accessibilityIdentifier("log-reader-title").accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($readingTitle)
            }.padding(.leading,6).frame(maxWidth:.infinity,alignment:.leading)
            logSearchButton("log-reader-search")
            Button { editLog(row.hit) } label: {
                Group {
                    if textSize.isAccessibilitySize { Image(systemName:"square.and.pencil") }
                    else { Text("編集") }
                }.frame(minWidth:44,minHeight:44).contentShape(Rectangle())
            }.accessibilityLabel("編集").accessibilityIdentifier("log-edit")
        }.font(.callout.weight(.light)).buttonStyle(ScopePressStyle()).foregroundStyle(ice)
            .padding(.horizontal,12).padding(.vertical,6)
    }

    private func closeReader() {
        if logSession != nil { closeLog() } else { expandedLog = nil }
    }

    // A read-only page has no text responder. Register Escape only while
    // this reader owns the keyboard, never on the window or another tab.
    private struct ReaderKeyboard: UIViewRepresentable {
        let escape: () -> Void
        final class Receiver: UIView {
            var escape: (() -> Void)?
            override var canBecomeFirstResponder: Bool { true }
            override func didMoveToWindow() {
                super.didMoveToWindow()
                if window != nil { becomeFirstResponder() }
            }
            override var keyCommands: [UIKeyCommand]? {
                [readerEscapeCommand(#selector(leaveReader(_:)))]
            }
            @objc private func leaveReader(_ sender: UIKeyCommand) {
                if isFirstResponder { escape?() }
            }
        }
        func makeUIView(context: Context) -> Receiver { Receiver() }
        func updateUIView(_ view: Receiver, context: Context) { view.escape = escape }
    }

    private var canEscapeReader: Bool {
        showingReader && !composition.pending && utility == nil && !exporting &&
        journalNotice == nil && activity == nil && comparison == nil && !enteringTag && removeItem == nil
    }

    private func escapeReader() {
        if canEscapeReader { closeReader() }
    }

    private var logReader: some View {
        VStack(spacing:0) {
            if logSession?.position == .reader {
                ScrollViewReader { proxy in
                    ScrollView {
                        logEditor.padding(16).frame(maxWidth:760)
                    }.task(id:logTarget) { await revealLog(proxy, inReader:true) }
                }
            } else if let row = journalRows.first(where: { $0.id == expandedLog }),
                      let source = row.hit.source(in: history) {
                readerHeader(row)
                DevStyle.line.frame(height:1)
                ScrollView(.vertical) {
                    VStack(alignment:.leading,spacing:14) {
                        HStack(spacing:4) {
                            Text(verbatim:row.hit.tag + (drafts[row.hit.date] == nil ? "" : " · 下書き"))
                                .font(.footnote.weight(.light)).foregroundStyle(ice)
                            Spacer(minLength:0)
                            journalSourceActions(row.hit).labelStyle(.iconOnly).foregroundStyle(ice)
                                .buttonStyle(ScopePressStyle())
                        }
                        journalDocument(row.hit, source:source)
                    }.frame(maxWidth:760,alignment:.leading)
                        .padding(.horizontal,20).padding(.top,4).padding(.bottom,36)
                        .frame(maxWidth:.infinity)
                }.accessibilityIdentifier("log-reader-scroll")
                    .id(row.id)
                    .task(id:row.id) { readingTitle = true }
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
            .background(ground.ignoresSafeArea())
            .foregroundStyle(DevStyle.ink).buttonStyle(ScopeButton())
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, closeReader)
            .environment(\.readerEscape, canEscapeReader ? escapeReader : nil)
            .background {
                if canEscapeReader && (logSession == nil || previewLog) {
                    ReaderKeyboard(escape: escapeReader)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .transition(ScopeMotion.panel(reduced:reduced))
    }
    #endif

    private var journalList: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:0) {
                Button {
                    if logsExpanded, !closeLog(returnToOrigin:false) { return }
                    toggleHomeSection($logsExpanded)
                } label: {
                    HStack(spacing:10) {
                        Text("開発ログ").font(boardHeading)
                        Image(systemName:logsExpanded ? "minus" : "plus").foregroundStyle(ice).accessibilityHidden(true)
                    }.frame(minHeight:48).contentShape(Rectangle())
                }.buttonStyle(ScopePressStyle()).accessibilityAddTraits(.isHeader)
                    .accessibilityValue(logsExpanded ? "展開中" : "折りたたみ中")
                Spacer(minLength:0)
                #if os(iOS)
                logSearchButton("log-search", shortcut: !showingReader)
                #else
                logSearchButton("log-search", shortcut: logSession == nil && expandedLog == nil)
                #endif
                Button { utility = .calendar } label: {
                    Image(systemName:"calendar").frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("カレンダー").foregroundStyle(ice).buttonStyle(ScopePressStyle())
            }.id("journal-header")
            Divider()
            if logsExpanded {
                Button {
                    beginLog(Date(),position:.journal)
                } label: {
                    Label("ログを書く",systemImage:"square.and.pencil").frame(minHeight:48).contentShape(Rectangle())
                }.buttonStyle(ScopePressStyle()).foregroundStyle(ice).disabled(!logsReady)
                    .accessibilityIdentifier("log-write")
                if logSession?.position == .journal { logEditor }
                if journalRows.isEmpty && logSession == nil {
                    Text("保存したログがここに並びます。").foregroundStyle(muted).padding(.vertical,12)
                }
                VStack(alignment:.leading,spacing:0) {
                    ForEach(journalRows) { row in journalRow(row) }
                }
            }
        }
    }

}

private extension View {
    @ViewBuilder func scopeMemoListRow() -> some View {
        #if os(iOS)
        self.listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
            .listRowBackground(ground)
            .listRowSeparatorTint(rule)
        #else
        self
        #endif
    }
}

private struct ScopeMemoEdit: View {
    @StateObject private var composition = ScopeComposition()
    @EnvironmentObject private var notebook: Notebook
    @Environment(\.dismiss) private var dismiss
    @AppStorage("Scope.customCategories.v1") private var customCategories = "[]"
    let post: Post

    private struct Inputs: Equatable {
        var title: String
        var body: String
        var category: String
        var project: String
        var reference: String
        var line: String
        var link: String
        var code: String

        init(_ post: Post) {
            title = post.memo?.title ?? ""
            body = post.text
            category = post.memo?.displayCategory ?? ""
            project = post.memo?.project ?? ""
            reference = post.memo?.reference ?? ""
            line = post.memo?.line.map(String.init) ?? ""
            link = post.memo?.sourceURL?.absoluteString ?? ""
            code = post.memo?.code ?? ""
        }
    }

    private let original: Inputs
    @State private var inputs: Inputs
    @State private var issue: String?
    @State private var saving = false
    @State private var confirmDiscard = false
    @State private var confirmDelete = false

    init(post: Post, suggestedProject: String? = nil) {
        self.post = post
        let start = Inputs(post)
        original = start
        var initial = start
        if let suggestedProject { initial.project = suggestedProject }
        _inputs = State(initialValue: initial)
    }

    private var changed: Bool { inputs != original }
    private var labels: [String] {
        let local = ScopeLabels.builtIn + ScopeLabels.custom(customCategories)
        let available = notebook.posts.filter { $0.kind == .note }.compactMap { $0.memo?.customCategory }
        return local + Set(available + [original.category]).subtracting(local + [""]).sorted()
    }

    private func delete() {
        saving = true
        Task {
            defer { saving = false }
            issue = await notebook.deleteMemo(post)
            if issue == nil { dismiss() }
        }
    }

    private func save() {
        composition.finish()
        guard !inputs.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        func optional(_ text: String) -> String? {
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return clean.isEmpty ? nil : clean
        }
        var fields = post.memo ?? MemoFields()
        if inputs.category != original.category {
            fields.category = MemoCategory.ordered.first { $0.scopeName == inputs.category }
            fields.customCategory = fields.category == nil ? optional(inputs.category) : nil
        }
        if inputs.project != original.project { fields.project = optional(inputs.project) }
        if inputs.reference != original.reference { fields.reference = optional(inputs.reference) }
        if inputs.line != original.line {
            if let line = optional(inputs.line) {
                guard let number = Int(line), number > 0 else {
                    issue = "対象行は1以上の整数で入力してください。"
                    return
                }
                fields.line = number
            } else { fields.line = nil }
        }
        if inputs.link != original.link {
            if let link = optional(inputs.link) {
                guard let url = MemoFields.validatedSourceURL(link), url.scheme?.lowercased() == "https" else {
                    issue = "参照リンクには https:// から始まるURLを入力してください。"
                    return
                }
                fields.sourceURL = url
            } else { fields.sourceURL = nil }
        }
        if inputs.code != original.code { fields.code = optional(inputs.code) == nil ? nil : inputs.code }
        issue = nil
        saving = true
        Task {
            defer { saving = false }
            issue = await notebook.editMemo(post, body: inputs.body, title: inputs.title, fields: fields)
            if issue == nil { dismiss() }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("メモを編集").font(.body.weight(.light))
                    Spacer()
                    Button("キャンセル") { composition.finish(); if changed { confirmDiscard = true } else { dismiss() } }
                        .disabled(saving)
                    Button("メモを保存", action: save).buttonStyle(ScopeButton(primary: true))
                        .disabled(saving || (!composition.pending && (!changed || inputs.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)))
                        .accessibilityIdentifier("scope-edit-save")
                }
                if let issue { Text(issue).font(.callout).foregroundStyle(muted) }
            }.padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if original.project != inputs.project && !inputs.project.isEmpty {
                        Label("保存すると「" + inputs.project + "」に関連付けます。", systemImage: "folder")
                    }
                    TextField("タイトル（任意）", text: $inputs.title).scopeField()
                        .accessibilityIdentifier("scope-edit-title")
                    ScopeEditor(composition: composition, placeholder: "メモ本文", text: $inputs.body, height: 190)
                        .accessibilityIdentifier("scope-edit-body")
                    Menu("分類　" + (inputs.category.isEmpty ? "未選択" : inputs.category)) {
                        Button("未選択") { inputs.category = "" }
                        ForEach(labels, id: \.self) { label in
                            Button(label) { inputs.category = label }
                        }
                    }.accessibilityIdentifier("scope-edit-category")
                    DisclosureGroup("プロジェクト・コード参照") {
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("プロジェクト（任意）", text: $inputs.project).scopeField()
                            TextField("ファイル名・パス（任意）", text: $inputs.reference).scopeField()
                            TextField("対象行（任意）", text: $inputs.line).scopeField()
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                            TextField("参照リンク（HTTPS）", text: $inputs.link).scopeField()
                                #if os(iOS)
                                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                                #endif
                            ScopeEditor(composition: composition, placeholder: "コード片（任意）", text: $inputs.code, height: 132, codeInput: true)
                        }.padding(.top, 10)
                    }.accessibilityIdentifier("scope-edit-reference")
                    Divider().padding(.top, 8)
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("メモを削除", systemImage: "trash")
                    }.buttonStyle(ScopePressStyle())
                        .foregroundStyle(Color(red: 0.98, green: 0.51, blue: 0.53))
                        .frame(minHeight: 44, alignment: .leading)
                        .disabled(notebook.busy)
                        .accessibilityIdentifier("scope-edit-delete")
                }.padding(16).frame(maxWidth: 640, alignment: .leading)
            }.disabled(saving)
        }
        .frame(maxWidth: .infinity)
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 520)
        #endif
        .background(ground).buttonStyle(ScopeButton())
        .interactiveDismissDisabled(changed || saving)
        .alert("ゴミ箱に移動しますか？", isPresented: $confirmDelete) {
            Button("キャンセル", role: .cancel) {}
            Button("削除する", role: .destructive, action: delete)
        } message: {
            Text(changed ? "未保存の変更も破棄します。同期済みの別の端末には残ります。" : "この端末の「… → ゴミ箱」から復元できます。同期済みの別の端末には残ります。")
        }
        .confirmationDialog("変更を破棄しますか？", isPresented: $confirmDiscard) {
            Button("破棄", role: .destructive) { dismiss() }
            Button("編集を続ける", role: .cancel) {}
        }
    }
}

private struct DraftSwitcher<Value: DraftContents>: View {
    let window: WindowDraft<Value>
    let select: (UUID?) -> Void
    @State private var versions: [WindowDraft<Value>.Version] = []
    @State private var unreadable = false

    private func refresh() {
        do { versions = try window.versions(); unreadable = false }
        catch { unreadable = true }
    }

    var body: some View {
        let changed = versions.first { $0.id == window.selected }?.value != window.value
        let others = versions.filter { $0.id != window.selected || changed }
        VStack(alignment: .leading, spacing: 6) {
            if unreadable {
                Text("下書きを読み込めません。元の下書きは上書きしていません。")
                    .padding(.top, 10)
            } else if changed || !others.isEmpty {
                Text(changed ? "別のウインドウで下書きが変わりました。入力を続けると別の下書きに残します。"
                             : "別のウインドウで編集した下書きもこの端末に残っています。")
                    .padding(.top, 10)
                if !others.isEmpty {
                    Menu("別の下書きを開く") {
                        ForEach(others) { version in
                            Button(String(version.value.preview.prefix(40))) { select(version.id) }
                        }
                    }
                    .accessibilityIdentifier("scope-draft-switch")
                }
            }
        }
        .font(.callout).foregroundStyle(DevStyle.accent)
        .onAppear(perform: refresh)
        .onChange(of: window.key) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for: WindowDraft<Value>.changed)) { notification in
            if notification.object as? String == window.key { refresh() }
        }
    }
}

struct ScopeComposer: View {
    let onSaved: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @StateObject private var composition = ScopeComposition()
    let suggestedProject: String?
    @State private var typingMemo = false
    @State private var autoFilled = false
    @EnvironmentObject var notebook: Notebook
    @Environment(\.dismiss) var dismiss
    @State private var text: String
    @State private var title: String
    @State private var memoWindow: WindowDraft<MemoDraft>
    @State private var memoDraftIssue = ""
    @State private var category: String
    @State private var project: String
    @State private var ref: String
    @State private var line: String
    @State private var code: String
    @State private var choose = false
    @State private var busy = false
    @State private var issue = ""
    @AppStorage("Scope.customCategories.v1") private var customCategories = "[]"
    @State private var sourceURL: String
    @State private var newCategory = ""
    @State private var categoryError = ""
    @State private var importingCode = false
    @State private var fetchingDiff = false
    init(project: ProjectOverview?, onSaved: @escaping () -> Void) {
        self.onSaved = onSaved
        suggestedProject = project?.name
        let window = WindowDraft<MemoDraft>(MemoDraftScope.prefix(for: project))
        _memoWindow = State(initialValue: window)
        let value = window.value ?? MemoDraft()
        _text = State(initialValue: value.body)
        _title = State(initialValue: value.title)
        _category = State(initialValue: value.category)
        _project = State(initialValue: value.project)
        _ref = State(initialValue: value.ref)
        _line = State(initialValue: value.line)
        _code = State(initialValue: value.code)
        _sourceURL = State(initialValue: value.sourceURL)
    }

    private var memoValue: MemoDraft? {
        let value = MemoDraft(body: text, title: title, category: category, project: project,
                              ref: ref, line: line, code: code, sourceURL: sourceURL)
        if autoFilled, value == MemoDraft(project: suggestedProject ?? "") { return nil }
        return value == MemoDraft() ? nil : value
    }

    @discardableResult private func persistMemo() -> Bool {
        do { try memoWindow.write(memoValue); memoDraftIssue = ""; return true }
        catch {
            let reason = (error as? DraftRecovery.Issue)?.localizedDescription ?? "下書きを保存できません。"
            memoDraftIssue = reason + " 画面を閉じずに再試行してください。"
            return false
        }
    }

    private func showDraft(_ id: UUID?) {
        composition.finish()
        guard persistMemo() else { return }
        let window = WindowDraft<MemoDraft>(memoWindow.key, selecting: id)
        guard let value = window.value else { issue = "下書きが変わりました。もう一度確認してください。"; return }
        memoWindow = window
        autoFilled = false
        text = value.body; title = value.title; category = value.category; project = value.project
        ref = value.ref; line = value.line; code = value.code; sourceURL = value.sourceURL
        issue = ""
    }

    private var githubDiffAPI: URL? {
        guard let url = MemoFields.validatedSourceURL(sourceURL), url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "github.com", url.port == nil else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 4,
              parts[0].range(of: "^[a-zA-Z0-9-]+$", options: .regularExpression) != nil,
              parts[1].range(of: "^[a-zA-Z0-9_.-]+$", options: .regularExpression) != nil,
              parts[1] != ".", parts[1] != ".." else { return nil }
        let path: String
        if parts[2] == "pull", parts[3].range(of: "^[1-9][0-9]*$", options: .regularExpression) != nil {
            path = "pulls/" + parts[3]
        } else if parts[2] == "commit", parts[3].range(of: "^[0-9a-fA-F]{7,40}$", options: .regularExpression) != nil {
            path = "commits/" + parts[3]
        } else { return nil }
        return URL(string: "https://api.github.com/repos/\(parts[0])/\(parts[1])/\(path)")
    }
    @MainActor private func fetchGitHubDiff() async {
        guard let url = githubDiffAPI, !fetchingDiff, code.isEmpty else { return }
        fetchingDiff = true
        defer { fetchingDiff = false }
        do {
            var request = URLRequest(url: url, timeoutInterval: 12)
            request.setValue("application/vnd.github.diff", forHTTPHeaderField: "Accept")
            let config = URLSessionConfiguration.ephemeral
            config.httpShouldSetCookies = false
            config.urlCredentialStorage = nil
            let session = URLSession(configuration: config)
            defer { session.invalidateAndCancel() }
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url?.host?.lowercased() == "api.github.com" else {
                issue = "公開の差分を取得できません。非公開のPRやコミットはリンクを保存し、必要なコードを貼り付けてください。"; return
            }
            var buffer = Data()
            for try await byte in bytes {
                guard buffer.count < 65_536 else { issue = "差分が64 KBを超えます。必要な箇所を貼り付けてください。"; return }
                buffer.append(byte)
            }
            guard let value = String(data: buffer, encoding: .utf8), !value.isEmpty, code.isEmpty else { return }
            code = value
            if ref.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { ref = url.pathComponents.last.map { "GitHub: " + $0 } ?? "GitHub" }
            issue = ""
        } catch { issue = "GitHubの差分を取得できません。リンクや入力内容は残っています。" }
    }

    private func addCategory() {
        let name = newCategory.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty && name.count <= 24 else { categoryError = "1〜24文字で入力してください。"; return }
        let custom = ScopeLabels.custom(customCategories)
        guard !(ScopeLabels.builtIn + custom + ["すべて", "未選択"]).contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            categoryError = "その分類はすでにあります。"; return
        }
        customCategories = ScopeLabels.encoded(custom + [name])
        category = name; newCategory = ""; categoryError = ""; choose = false
    }

    private func readCode(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let isNotebook = url.pathExtension.lowercased() == "ipynb"
            let limit = isNotebook ? 2_097_152 : 65_536
            let data = try file.read(upToCount: limit + 1) ?? Data()
            guard data.count <= limit else {
                issue = isNotebook ? "2 MB以下のノートブックを選んでください。" : "64 KB以下のコードファイルを選んでください。"; return
            }
            let value: String
            if isNotebook {
                do {
                    value = try NotebookCodeImport.code(from: data)
                    guard value.utf8.count <= 65_536 else { issue = "コードの合計が64 KBを超えます。"; return }
                }
                catch { issue = "ノートブックのコードを読み込めません。コードセルがあり、合計64 KB以下の .ipynb を選んでください。"; return }
            } else {
                guard let plain = String(data: data, encoding: .utf8), !plain.contains("\0") else {
                    issue = "UTF-8のコードファイルを選んでください。"; return
                }
                value = plain
            }
            guard code.isEmpty else { return }
            code = value
            if ref.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { ref = url.lastPathComponent }
            issue = ""
        } catch { issue = "ファイルを読み込めませんでした。入力中の内容は残っています。" }
    }

    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("新規メモ").font(.body.weight(.light))
                    Spacer()
                    Button("閉じる", action: {
                        guard !busy else { return }
                        composition.finish()
                        if !composition.pending && persistMemo() { dismiss() }
                    }).disabled(busy)
                }
                DraftSwitcher(window: memoWindow, select: showDraft).disabled(busy)
            }
            if !project.isEmpty { Label(project, systemImage: "folder").font(.callout).foregroundStyle(muted) }
            TextField("タイトル（任意）", text: $title).scopeField().accessibilityIdentifier("scope-memo-title")
            ScopeEditor(composition: composition, placeholder: "メモを入力", text: $text, height: 185, autofocus: true).accessibilityIdentifier("scope-memo-editor")
            HStack {
            Button("分類　" + (category.isEmpty ? "未選択" : category)) { choose = true }
            Spacer()
            Button("メモを保存", action: {
                guard !busy else { return }
                composition.finish()
                guard !composition.pending else { return }
                let body = text
                guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                let c = MemoCategory.ordered.first(where: { $0.scopeName == category })
                let custom = ScopeLabels.custom(customCategories).first(where: { $0 == category })
                let cleanLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
                let number = Int(cleanLine)
                guard cleanLine.isEmpty || (number ?? 0) > 0 else { issue = "対象行は1以上の整数で入力してください。"; return }
                var fields = MemoFields(); fields.category = c; fields.customCategory = custom
                let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                fields.title = cleanTitle.isEmpty ? nil : cleanTitle
                fields.project = project; fields.reference = ref; fields.line = number; fields.code = code.isEmpty ? nil : code
                let cleanURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
                fields.sourceURL = MemoFields.validatedSourceURL(cleanURL)
                guard cleanURL.isEmpty || fields.openableSource != nil else { issue = "参照リンクには https:// から始まるURLを入力してください。"; return }
                guard persistMemo() else { return }
                let submitted = memoValue
                issue = ""
                busy = true
                Task {
                    if await notebook.saveMemo(id: UUID(), body: body, fields: fields, attachment: nil) {
                        if memoValue == submitted && !composition.pending {
                            text = ""; title = ""; category = ""; project = ""; ref = ""; line = ""; code = ""; sourceURL = ""
                            if persistMemo() { onSaved(); dismiss() }
                            else { memoDraftIssue = "メモは保存済みです。" + memoDraftIssue }
                        } else if persistMemo() {
                            issue = "メモを保存しました。保存中の追記は下書きに残しました。"
                        }
                    } else { issue = "保存できませんでした。下書きを残しました。" }
                    busy = false
                }
            })
            .disabled(busy || (composition.label != "メモを入力" && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            .buttonStyle(ScopeButton(primary: true))
            }
            Divider()
            if !memoDraftIssue.isEmpty {
                Text(memoDraftIssue).font(.callout).foregroundStyle(ice)
                Button("下書きの更新を再試行") { composition.finish(); persistMemo() }
            } else if composition.pending || !text.isEmpty || !title.isEmpty || !code.isEmpty {
                Text(busy ? "保存中…" : composition.pending ? "変換中" : typingMemo ? "入力中" : "下書き保存済み · この端末のみ")
                    .font(.caption).foregroundStyle(muted)
                    .contentTransition(reduced ? .identity : .opacity)
                    .animation(ScopeMotion.Phase.press.animation(reduced: reduced), value: busy)
                    .task(id:[title,text,code,project,category,line,ref,sourceURL]) {
                        typingMemo = true
                        try? await Task.sleep(nanoseconds:550_000_000)
                        if !Task.isCancelled { typingMemo = false }
                    }
            }
            DisclosureGroup("テンプレートを使う") {
            Menu("テンプレートを挿入") {
                ForEach(["試したこと\n\n結果\n","再現手順\n\n期待する動作\n","疑問\n\n調べること\n"], id: \.self) { t in Button(String(t.prefix(while: { $0 != "\n" }))) { text += (text.isEmpty ? "" : "\n\n") + t } }
            }
            }
            Divider()
            DisclosureGroup("プロジェクト・コード参照") {
            TextField("プロジェクト（任意）", text: $project).scopeField()
            TextField("ファイルのパス（任意）", text: $ref).scopeField()
            TextField("対象行（任意）", text: $line).scopeField()
            TextField("GitHub・Google Colab・Dev Pathのリンク", text: $sourceURL).scopeField()
                #if os(iOS)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                #endif
            ScopeEditor(composition: composition, placeholder: "コード片（任意）", text: $code, height: 116, codeInput: true)
            if githubDiffAPI != nil {
                Button(fetchingDiff ? "取得中…" : "GitHubの公開差分を取得") { Task { await fetchGitHubDiff() } }
                    .disabled(fetchingDiff || !code.isEmpty)
            }
            Button("コードファイル・Colabノートブックを読み込む") { importingCode = true }.disabled(!code.isEmpty || fetchingDiff)
            if !code.isEmpty { Text("別ファイルを読み込むには、先にコード欄を空にしてください。").font(.caption).foregroundStyle(muted) }
            }
            if !issue.isEmpty { Text(issue) }
        }.padding(22).frame(maxWidth: 600, alignment: .leading) }.background(ground).buttonStyle(ScopeButton()) .onAppear {
            if [text,title,category,ref,line,code,sourceURL].allSatisfy({ $0.isEmpty }), project.isEmpty {
                project = suggestedProject ?? ""
                autoFilled = suggestedProject != nil
            }
        }
        .onChange(of: memoValue) { _ in persistMemo() }
        .interactiveDismissDisabled(busy || !memoDraftIssue.isEmpty)
        .onDisappear {
            composition.finish()
            if !persistMemo() { notebook.problem = memoDraftIssue }
        }
        .fileImporter(isPresented: $importingCode, allowedContentTypes: [.plainText, .sourceCode, UTType(filenameExtension: "ipynb") ?? .json, UTType(filenameExtension: "patch") ?? .plainText, UTType(filenameExtension: "diff") ?? .plainText], onCompletion: readCode)
        .sheet(isPresented: $choose) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("分類").font(.body.weight(.light))
                    HStack {
                        TextField("新しい分類名", text: $newCategory).scopeField().onSubmit(addCategory)
                        Button("追加") { addCategory() }.disabled(newCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if !categoryError.isEmpty { Text(categoryError).foregroundStyle(muted) }
                    ForEach(["未選択"] + ScopeLabels.builtIn + ScopeLabels.custom(customCategories), id: \.self) { name in
                        Button { category = name == "未選択" ? "" : name; choose = false } label: { Text(name).frame(maxWidth: .infinity, minHeight: 40) }
                            .accessibilityIdentifier("scope-category-" + name)
                    }
                }.padding(22)
            }.background(ground).buttonStyle(ScopeButton()).presentationDetents([.medium, .large])
            #if os(macOS)
            .frame(minWidth: 360, minHeight: 420)
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 460)
        #endif
    }
}

private let ice = DevStyle.accent

private extension ScopeWorkspace {
    #if os(macOS)
    var boardTitle: Font { .system(size: 30, weight: .light) }
    var boardHeading: Font { .system(size: 20, weight: .light) }
    var boardBody: Font { .system(size: 16, weight: .light) }
    var boardCaption: Font { .system(size: 13, weight: .light) }
    var boardAction: Font { .system(size: 23, weight: .light) }
    #else
    var boardTitle: Font { .title2.weight(.light) }
    var boardHeading: Font { .title3.weight(.light) }
    var boardBody: Font { .body.weight(.light) }
    var boardCaption: Font { .caption.weight(.light) }
    var boardAction: Font { .title3.weight(.light) }
    #endif

    var currentProject: ProjectOverview? { projects.first { $0.id == projectID } }
    func refreshProjects() {
        guard !unsafeManagement, let library, library.managementStamp == dev.managementStamp else {
            projects = []
            projectID = nil
            return
        }
        projects = ProjectOverview.collect(posts: notebook.posts, days: saved, library: library)
        if let id = projectID, currentProject == nil {
            projectID = projects.first { $0.id == projectKey(id) }?.id
        }
    }
    func choose(_ item: ProjectOverview) {
        guard closeLog(returnToOrigin:false) else { return }
        expandedLog = nil
        if projectID != item.id { ScopeMotion.feedback() }
        projectID = item.id
        section = .home
    }
    func railRow(_ title: String, _ icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 22)
                Text(title).lineSpacing(2).lineLimit(2)
                Spacer(minLength: 0)
            }
            .font(.system(size: 15, weight: .light))
            .padding(.horizontal, 12).frame(minHeight: 42)
            .foregroundStyle(active ? ice : Color.white)
            .background(active ? Color(white: 0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay(alignment: .leading) { if active { Rectangle().fill(.white).frame(width: 3) } }
            .contentShape(Rectangle())
        }.buttonStyle(ScopePressStyle())
    }
    func showMemo(_ post: Post) {
        guard closeLog(returnToOrigin:false) else { return }
        expandedLog = nil
        search = ""; category = nil; codeOnly = false; sameRef = nil; project = ""
        selected = post.id; scrollTarget = post.id; section = .memo
    }
    func showGeneralLog() {
        beginLog(Date(), position: .top)
    }
    func showLog(_ item: ProjectOverview, entry: ProjectOverview.Entry?) {
        if let entry {
            openHit(entry.hit)
        } else {
            beginLog(Date(), position: .project, tag: item.name)
        }
    }
    @MainActor func revealLog(_ proxy: ScrollViewProxy, inReader: Bool = false) async {
        guard let id = logTarget, inReader == (logSession?.position == .reader) else { return }
        await Task.yield()
        guard !Task.isCancelled, id == logTarget, inReader == (logSession?.position == .reader) else { return }
        proxy.scrollTo(id, anchor: .top)
        logTarget = nil
    }
    func stamp(_ date: String) -> String {
        String(date.suffix(5)).replacingOccurrences(of: "-", with: ".")
    }
    @ViewBuilder var dashboard: some View {
        GeometryReader { bounds in
            let wide = bounds.size.width >= 660
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: wide ? 24 : 17) {
                    if let item = currentProject {
                        projectHeader(item).id("project-log")
                        if logSession?.position == .project { logEditor }
                        #if os(macOS)
                        if let row = journalRows.first(where: { $0.id == expandedLog }),
                           let source = row.hit.source(in: history) {
                            Text(row.hit.date + "　" + row.title).font(boardBody)
                            journalDetail(row.hit, source:source).id(row.id)
                        }
                        #endif
                        if let plan = item.plan {
                            CasePanel(name:item.name,details:dev.cases[plan.identity],revisions:dev.caseHistory?[plan.identity] ?? []) { old, updated in
                                guard library?.plan(plan.id) == plan else { throw DevArchive.Issue.stale }
                                try persistDev { try $0.updateCase(plan.identity,from:old,to:updated) }
                            }
                        }
                        actionPanel(item)
                        if let key = item.plan?.identity {
                            caseReports(key)
                        }
                        if let goal = item.plan?.goal, !goal.isEmpty {
                            Label(goal, systemImage: "scope").foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
                        }
                        projectMeta(item)
                        if let plan = item.plan, !plan.steps.isEmpty {
                            stepList(plan)
                        }
                        if wide {
                            HStack(alignment: .top, spacing: 24) {
                                memoColumn(item)
                                Divider()
                                logColumn(item)
                            }
                        } else {
                            memoColumn(item)
                            logColumn(item)
                        }
                    } else {
                        HStack {
                            Text("開発").font(.largeTitle.weight(.light)).accessibilityAddTraits(.isHeader)
                            Spacer()
                            Button { editPlan(nil) } label: {
                                Label("プロジェクト", systemImage: "plus")
                            }.accessibilityLabel("プロジェクトを作成")
                            .disabled(!notebook.ready)
                        }
                        if notebook.ready {
                            Button(action:openManagement) {
                                Label("管理データと復元",systemImage:"clock.arrow.circlepath")
                                    .frame(minHeight:44)
                            }.buttonStyle(ScopePressStyle()).foregroundStyle(ice)
                                .accessibilityIdentifier("manage-projects")
                            Button { showGeneralLog() } label: {
                                Label("今日のログを書く", systemImage: "square.and.pencil")
                            }
                            .buttonStyle(ScopeButton(primary: true))
                            .disabled(!logsReady)
                            .accessibilityHint("プロジェクトを指定せず、今日の記録を開きます")
                            .accessibilityIdentifier("scope-general-log").id("today-log")
                            if logSession?.position == .top { logEditor }
                        }
                        ViewThatFits {
                            HStack(spacing:22) { reportButtons }
                            VStack(alignment:.leading) { reportButtons }
                        }.buttonStyle(ScopePressStyle()).foregroundStyle(ice)
                        if !activeProjects.isEmpty {
                            if todayProject != nil {
                                todayPanel(wide: wide)
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                HStack {
                                    Text("プロジェクト").font(boardHeading)
                                    Spacer()
                                    Button("並べ替え") { utility = .order }.buttonStyle(ScopePressStyle()).foregroundStyle(ice)
                                }.padding(.bottom, 10)
                                Divider()
                                ForEach([DevActivity.practice,.agentic,.theory],id:\.self) { kind in
                                    projectGroup(kind)
                                }
                                projectGroup(nil)
                            }
                        } else if !notebook.ready {
                            ProgressView()
                        } else {
                            VStack(alignment: .leading, spacing: 14) {
                                Text("最初のプロジェクト").font(boardHeading)
                                Text("名前だけで始められます。目標や、最初にやることは後から設定できます。")
                                    .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
                                Button("＋ プロジェクトを作成") { editPlan(nil) }.buttonStyle(ScopeButton(primary: true))
                            }.padding(20).frame(maxWidth: .infinity, alignment: .leading).archivePanel()
                        }
                    }
                    if currentProject == nil && notebook.ready {
                        if projects.contains(where: { $0.plan?.status == .archived }) {
                            Button("アーカイブを開く") { utility = .order }
                        }
                        homeRecords
                    }
                    if logSession == nil && !status.isEmpty { Text(status).font(.callout).foregroundStyle(muted) }
                }
                .padding(wide ? 28 : 16)
                .frame(maxWidth: 1060, alignment: .leading).frame(maxWidth: .infinity)
            }
            .task(id:logTarget) { await revealLog(proxy) }
            .task(id:taskTarget) {
                guard let target = taskTarget else { return }
                await Task.yield()
                proxy.scrollTo(target,anchor:.center)
                taskTarget = nil
            }
            }
            .id(projectID)
            .transition(ScopeMotion.panel(reduced: reduced))
        }.animation(reduced ? nil : ScopeMotion.screen, value: projectID)
    }
    func heading(_ label: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(boardCaption).tracking(2).foregroundStyle(muted)
            Text(title).font(boardTitle).accessibilityAddTraits(.isHeader)
        }
    }
    func todayPanel(wide: Bool) -> some View {
        let item = todayProject
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("今日のタスク").font(.callout.weight(.light)).foregroundStyle(muted)
                Spacer()
                Button("順番") { utility = .taskOrder }.buttonStyle(ScopePressStyle()).foregroundStyle(ice)
                    .accessibilityLabel("今日のタスクの順番を変更")
            }
            VStack(alignment: .leading, spacing: 8) {
                if let item, let title = nextAction(item) {
                    Text(title).font(boardTitle).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    Text(item.name).font(.callout).foregroundStyle(muted)
                    HStack(spacing: 12) {
                        Button { completeHomeAction(item) } label: {
                            Label("完了して次へ", systemImage: "checkmark")
                        }.buttonStyle(ScopeButton(primary: true)).accessibilityIdentifier("scope-home-complete")
                        Button { choose(item) } label: {
                            Image(systemName: "arrow.up.right.square").frame(minWidth: 24)
                        }.accessibilityLabel("プロジェクトを開く")
                        Button { editNextAction(item,details:false) } label: {
                            Image(systemName: "pencil").frame(minWidth: 24)
                        }.accessibilityLabel("次の一手を編集")
                    }
                } else {
                    Label("今日のタスクは完了", systemImage: "checkmark.circle").font(boardHeading)
                    if homeQueue.contains(where: { $0.plan?.steps.contains(where: { $0.repeatsDaily == true }) == true }) {
                        Text("毎日のタスクは、明日また先頭から表示されます。").font(.callout).foregroundStyle(muted)
                    }
                }
            }
            .id(item.map { $0.id + (nextAction($0) ?? "") } ?? "all-done")
            .transition(.opacity)
        }
        .animation(reduced ? nil : ScopeMotion.detail, value: item.map { $0.id + (nextAction($0) ?? "") })
        .padding(wide ? 24 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .archivePanel()
    }

    func completeHomeAction(_ project: ProjectOverview) {
        let today = Self.dateKey(Date())
        guard todayKey == today, let current = todayProject, current.id == project.id, current.plan == project.plan else {
            todayKey = today
            return
        }
        if let plan = project.plan, let step = personalNext(project) {
            toggleStep(plan, step: step.id, stay:true)
        } else if let entry = project.pendingEntry(completedActions) {
            markAction(entry.hit, completeOnly: true)
        }
    }
    func projectHeader(_ item:ProjectOverview) -> some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:8) {
                Text(library?.launchID == item.id ? "PROJECT  /  起動時" : "PROJECT")
                    .font(boardCaption).tracking(1.2).foregroundStyle(muted)
                Spacer(minLength:0)
                Button { showLog(item,entry:nil) } label: {
                    Label("ログを書く",systemImage:"plus").fixedSize()
                }.buttonStyle(ScopeButton(primary:true)).disabled(!logsReady)
                Button { editPlan(item) } label: {
                    Image(systemName:"slider.horizontal.3").frame(minWidth:22)
                }.accessibilityLabel("プロジェクト設定")
            }
            Text(item.name).font(boardTitle).lineSpacing(4).lineLimit(2)
                .accessibilityAddTraits(.isHeader).help(item.name)
        }
    }
    @ViewBuilder var reportButtons:some View {
        Button(action: openReport) {
            Label("報告を取り込む",systemImage:"doc.on.clipboard").frame(minHeight:44)
        }
        Button { readingReports = true } label: { Label("登録した報告",systemImage:"clock").frame(minHeight:44) }
    }
    @ViewBuilder func caseReports(_ key:String) -> some View {
        let logs = (dev.reports ?? []).filter { $0.project == key }.reversed().flatMap(\.selected).filter { $0.kind == .development }
        if !logs.isEmpty {
            VStack(alignment:.leading,spacing:10) {
                Text("報告から登録した開発ログ").font(.headline.weight(.light))
                ForEach(logs.prefix(4)) { log in Text(log.value).textSelection(.enabled) }
                Button("すべての報告と原文") { readingReports = true }.foregroundStyle(ice)
            }
        }
    }
    func actionPanel(_ item: ProjectOverview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { editNextAction(item) } label: {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("次の一手").font(.body).foregroundStyle(muted)
                        Text(dev.nextWork(item,day:todayKey,done:completedActions,details:true).title ?? (dailyFinished(item) ? "今日は完了" : "次の一手を設定する"))
                            .font(boardBody).lineSpacing(5).lineLimit(3)
                    }
                    Spacer()
                    Image(systemName: "pencil").font(.title2)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle()).accessibilityLabel("次の一手を編集")
            let work = dev.nextWork(item,day:todayKey,done:completedActions,details:true)
            if let title = work.title, !title.isEmpty,
               [.active,.planned].contains(item.plan?.status ?? .active) {
                Button { addProjectToday(item,work:work,title:title) } label: {
                    Label("今日のタスクに追加",systemImage:"plus.circle").frame(minHeight:44)
                }.buttonStyle(ScopePressStyle()).foregroundStyle(ice)
                    .accessibilityIdentifier("project-today")
            }
            if let plan = item.plan, personalNext(item) == nil, dev.unclassifiedNext(in:plan,on:todayKey) != nil {
                Text("未分類です。段階・条件の編集で活動を選ぶと、ホームに反映されます。")
                    .font(.callout).foregroundStyle(muted)
            }
            if let plan = item.plan, let step = personalNext(item) {
                Button { toggleStep(plan, step: step.id, stay:true) } label: {
                    Label("完了", systemImage: "checkmark.circle")
                }.accessibilityLabel("次の一手を完了")
            }
        }.padding(18).archivePanel()
    }
    func columnTitle(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(boardHeading).accessibilityAddTraits(.isHeader)
            Divider()
        }
    }
    func line(icon: String? = nil, title: String, date: String? = nil, tags: String = "", action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 12) {
                    if let icon { Image(systemName: icon).frame(width: 22) }
                    else if let date { Text(date).font(.callout.monospacedDigit()).foregroundStyle(muted) }
                    VStack(alignment: .leading, spacing: 5) {
                        if !tags.isEmpty {
                            Text(tags).font(.callout).foregroundStyle(ice).lineLimit(2)
                        }
                        Text(title).font(boardBody).lineSpacing(4).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    if icon != nil, let date { Text(date).font(.callout.monospacedDigit()).foregroundStyle(muted) }
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(muted)
                }
                .padding(.vertical, 7).frame(minHeight: 50).contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle())
            Divider()
        }
    }
    func memoColumn(_ item: ProjectOverview) -> some View {
        let unassigned = notes.filter { $0.kind == .note && ProjectOverview.key($0.memo?.project ?? "").isEmpty }
        return VStack(alignment: .leading, spacing: 0) {
            columnTitle("関連メモ")
            if item.memos.isEmpty {
                Text("関連メモはまだありません。").foregroundStyle(muted).padding(.vertical, 12)
            }
            ForEach(item.memos) { post in
                line(icon: "doc.text", title: name(post)) { showMemo(post) }
            }
            if !unassigned.isEmpty {
                Menu {
                    ForEach(unassigned) { post in Button(name(post)) { linking = post } }
                } label: { Label("既存メモを関連付ける", systemImage: "link") }
                .menuStyle(.button).padding(.top, 12)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    func logColumn(_ item: ProjectOverview) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            columnTitle("最近の開発ログ")
            if item.entries.isEmpty {
                Text("このプロジェクトのログはまだありません。").foregroundStyle(muted).padding(.vertical, 12)
            }
            if item.hasRecords || item.plan?.steps.contains(where: { $0.done || $0.dailyDoneDays?.isEmpty == false }) == true {
                Button("このプロジェクトの履歴") { utility = .timeline(item.id) }
                    .buttonStyle(ScopePressStyle()).foregroundStyle(ice).padding(.vertical, 10)
            }
            ForEach(item.entries.prefix(5)) { entry in
                line(title: LogJournal.title(entry.item.preview), date: stamp(entry.date)) { showLog(item, entry: entry) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension View {
    func archivePanel() -> some View {
        background(panel,in:RoundedRectangle(cornerRadius:10,style:.continuous))
    }
}

private struct NextActionRoute: Identifiable {
    let id = UUID()
    let projectID: String
    let snapshot: Data
    let plan: ProjectPlan
    let step: UUID?
    let title: String
    let fromLog: Bool
    let stayOnHome: Bool
    let proposed:String?
    let opened = ScopeWorkspace.dateKey(Date())
}

private struct NextActionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    let route: NextActionRoute
    let commit: (String) throws -> Void
    @State private var title: String
    @State private var issue = ""

    init(route: NextActionRoute, commit: @escaping (String) throws -> Void) {
        self.route = route
        self.commit = commit
        _title = State(initialValue: route.title)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button("キャンセル") { dismiss() }
                Spacer()
                Button("保存") {
                    do { try commit(title); dismiss() }
                    catch { issue = error.localizedDescription }
                }.buttonStyle(ScopeButton(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Text("次の一手を編集").font(.title2.weight(.light))
            Text(route.plan.name).font(.callout).foregroundStyle(muted)
            TextField("次にやること", text: $title, axis: .vertical)
                .focused($focused).scopeField().accessibilityIdentifier("scope-next-action-field")
            if route.fromLog {
                Text("ログは書き換えず、プロジェクトのタスクとして保存します。")
                    .font(.caption).foregroundStyle(muted)
            }
            if !issue.isEmpty { Text(issue).font(.callout).foregroundStyle(.orange) }
            Spacer(minLength: 0)
        }.padding(20).background(ground).foregroundStyle(.white).buttonStyle(ScopeButton())
            .task { await Task.yield(); focused = true }
        #if os(macOS)
            .frame(minWidth: 430, minHeight: 220)
        #endif
    }
}

private struct PlanRoute: Identifiable {
    let id = UUID()
    let original: String?
    let day = ScopeWorkspace.dateKey(Date())
    let snapshot: Data
    let plan: ProjectPlan
    let linked: Bool
    let removable: Bool
    let removalSnapshot: ManagementSnapshot?
    let launch: Bool
}

private extension ScopeWorkspace {
    var library: ProjectLibrary? {
        planData.isEmpty ? ProjectLibrary() : try? JSONDecoder().decode(ProjectLibrary.self, from: planData)
    }
    func startWorkspace() {
        loadLogs()
        if let devFile {
            do {
                try ManagementStore(file:devFile).recoverIfInterrupted()
                dev = try DevArchive.read(devFile)
                let restored = try dev.recoverPlans(planData)
                if planData.isEmpty && !restored.isEmpty { planData = restored }
                if toolsData.isEmpty, let checkpoint = dev.toolsCheckpoint {
                    _ = try JSONDecoder().decode(LocalTools.self,from:checkpoint)
                    toolsData = checkpoint
                }
                unsafeManagement = false
                try prepareActions()
            } catch {
                stopManagement()
                NotificationCenter.default.post(name:Self.managementBlocked,object:devFile)
                planIssue = error.localizedDescription
                return
            }
        }
        // Legacy routine checks remain separate from today's concrete study actions.
        refreshProjects()
        if !didLaunch {
            didLaunch = true
            if let id = library?.launchID, projects.contains(where: { $0.id == id }) {
                projectID = id
                section = .home
            }
        }
    }
    func editNextAction(_ item: ProjectOverview, details:Bool = true) {
        let plan = item.plan ?? ProjectPlan(name: item.name)
        let work = dev.nextWork(item,day:todayKey,done:completedActions,details:details)
        actionSheet = NextActionRoute(projectID:item.id,snapshot:planData,plan:plan,step:work.step?.id,
                                      title:work.title ?? "",fromLog:work.fromLog,stayOnHome:projectID == nil,
                                      proposed:work.proposal)
    }

    func editPlan(_ item: ProjectOverview?, adding memo: Post? = nil) {
        guard let library else {
            planIssue = "この端末のプロジェクト設定を読み込めません。"
            return
        }
        var proposal = item?.plan ?? ProjectPlan(name: item?.name ?? "")
        if let memo {
            if proposal.steps.contains(where: { $0.sourceMemo == memo.id }) {
                planIssue = "このメモはすでにこのプロジェクトのやることにあります。"; return
            }
            proposal.steps.append(.init(title: name(memo), sourceMemo: memo.id))
        }
        planSheet = PlanRoute(original: item?.id, snapshot: planData, plan: proposal,
                              linked: item?.hasRecords == true, removable: item != nil,
                              removalSnapshot: devFile.flatMap { try? ManagementStore(file:$0).snapshot() },
                              launch: item != nil && library.launchID == item?.id)
    }
    func storePlan(_ plan: ProjectPlan, replacing oldID: String?, launch: Bool, extras:[UUID:TaskInfo] = [:], stay:Bool = false, consuming:String? = nil) throws {
        guard var data = library, data.managementStamp == dev.managementStamp else { throw LibraryIssue.stale }
        let records = ProjectOverview.collect(posts:notebook.posts,days:saved,library:data)
        try data.save(plan,replacing:oldID,launch:launch,records:records,today:Self.dateKey(Date()))
        let encoded = try JSONEncoder().encode(data)
        let before = oldID.flatMap { library?.plan($0) }
        try persistDev { archive in
            if let consuming {
                guard archive.cases[plan.identity]?.proposedNext == consuming else { throw DevArchive.Issue.stale }
                archive.cases[plan.identity]?.proposedNext = nil
            }
            archive.planCheckpoint = encoded
            try archive.validate(old:before,new:plan,opened:todayKey,today:Self.dateKey(Date()),library:library)
            if !extras.isEmpty {
                archive.info[before?.identity ?? plan.identity,default:[:]].merge(extras) { _, latest in latest }
            }
            if let active = archive.activeTodo, let actual = data.plan(plan.id),
               actual.steps.contains(where: { actual.identity + "/" + $0.id.uuidString == active && actual.isComplete($0,on:todayKey) }) {
                archive.activeTodo = nil
            }
        }
        planData = encoded
        refreshProjects()
        remember(plan.name)
        if stay { return }
        projectID = plan.id
        section = .home
    }
    func toggleStep(_ plan: ProjectPlan, step: UUID, stay:Bool = false) {
        let today = Self.dateKey(Date())
        guard var current = library?.plan(plan.id), let i = current.steps.firstIndex(where: { $0.id == step }) else { return }
        guard todayKey == today, dev.info[plan.identity]?[step]?.delegated != true else {
            todayKey = today
            planIssue = "日付または担当を確認してください。委任した作業は本人の完了には含みません。"; return
        }
        guard current == plan else {
            planIssue = "内容が更新されました。最新のタスクを確認してください。"; return
        }
        do {
            guard let library else { throw LibraryIssue.stale }
            try dev.checkStudyToggle(plan,step:step,in:library,on:today)
            guard current.toggle(current.steps[i].id, on: today) else { return }
            try storePlan(current, replacing: plan.id, launch: library.launchID == plan.id, stay:stay)
            if running == plan.identity + "/" + step.uuidString { running = nil }
            ScopeMotion.feedback()
        }
        catch { planIssue = error.localizedDescription }
    }
    func stepList(_ plan: ProjectPlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("やること").font(boardHeading)
                Spacer()
                let doneCount = plan.steps.filter { plan.isComplete($0, on: todayKey) }.count
                Text("\(doneCount) / \(plan.steps.count) 完了").scopeNumber(doneCount)
                    .font(.callout.monospacedDigit()).foregroundStyle(muted)
            }.padding(.bottom, 9)
            Divider()
            ForEach(plan.steps) { step in
                let done = plan.isComplete(step, on: todayKey)
                let delegated = dev.info[plan.identity]?[step.id]?.delegated == true
                Button { toggleStep(plan, step: step.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(done ? ice : muted)
                            .contentTransition(reduced ? .identity : .opacity)
                        if let priority = step.priority, priority != .normal {
                            Text(priority.rawValue).font(.caption).foregroundStyle(ice)
                        }
                        Text(step.title).strikethrough(done).foregroundStyle(done ? muted : .white)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if delegated { Text("AIに委任").font(.caption).foregroundStyle(muted) }
                        if plan.repeatsDaily(step) { Text("毎日").font(.caption).foregroundStyle(muted) }
                    }.padding(.vertical, 6).frame(minHeight: 46).contentShape(Rectangle())
                }.animation(reduced ? nil : ScopeMotion.detail,value:done)
                .id(step.id).buttonStyle(ScopePressStyle()).disabled(delegated).accessibilityValue(done ? "完了" : "未完了")
                if let id = step.sourceMemo, let source = notes.first(where: { $0.id == id }) {
                    Button("元のメモを開く") { showMemo(source) }.buttonStyle(ScopePressStyle()).foregroundStyle(ice).padding(.bottom, 8)
                }
                Divider()
            }
        }
    }
}

private struct PlanEditor: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dismiss) private var dismiss
    let route: PlanRoute
    let fields:[UUID:TaskInfo]
    let commit: (ProjectPlan?, Bool) throws -> Void
    @State private var plan: ProjectPlan
    @State private var launch: Bool
    @State private var issue = ""
    @State private var confirmRemove = false
    @FocusState private var focus: UUID?
    init(route: PlanRoute, fields:[UUID:TaskInfo], commit: @escaping (ProjectPlan?, Bool) throws -> Void) {
        self.route = route
        self.fields = fields
        self.commit = commit
        var draft = route.plan
        if draft.steps.isEmpty { draft.steps.append(.init(title: "")) }
        for i in draft.steps.indices where draft.repeatsDaily(draft.steps[i]) {
            draft.steps[i].repeatsDaily = true
        }
        _plan = State(initialValue: draft)
        _launch = State(initialValue: route.launch)
    }
    private func save(removing: Bool = false) {
        do {
            try commit(removing ? nil : plan, launch)
            dismiss()
        } catch { issue = error.localizedDescription }
    }
    private func addStep() {
        let row = ProjectPlan.Step(title: "")
        plan.steps.append(row)
        focus = row.id
    }
    private var steps: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("やること").font(.body.weight(.light))
            Text("未完了の先頭を「次の一手」に表示します。空欄は保存されません。")
                .font(.caption).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
            ForEach($plan.steps) { $step in
                let rowID = step.id
                let daily = plan.repeatsDaily(step)
                let today = ScopeWorkspace.dateKey(Date())
                let done = plan.isComplete(step, on: today)
                HStack(spacing: 6) {
                    Button { plan.toggle(rowID, on: today) } label: {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title3)
                            .contentTransition(reduced ? .identity : .opacity)
                            .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: done)
                            .frame(width: 32, height: 44).contentShape(Rectangle())
                    }.buttonStyle(ScopePressStyle()).disabled(fields[rowID]?.delegated == true).accessibilityLabel(done ? "未完了に戻す" : "完了にする")
                    TextField("次にやること", text: $step.title, axis: .vertical)
                        .focused($focus, equals: step.id).scopeField()
                    if daily { Text("毎日").font(.caption).foregroundStyle(muted) }
                    Menu {
                        if let stage = fields[rowID]?.stage {
                            Text(stage.label + "・完了まで繰越")
                        } else {
                            Toggle("毎日繰り返す", isOn: Binding(get: { plan.repeatsDaily(step) },
                                set: { step.setRepeatsDaily($0, on: ScopeWorkspace.dateKey(Date())) }))
                        }
                        Picker("優先度", selection: Binding(get: { step.priority ?? .normal }, set: { step.priority = $0 })) {
                            ForEach(ProjectPlan.Priority.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Button("上へ移動") { plan.move(step.id, by: -1) }.disabled(step.id == plan.steps.first?.id)
                        Button("下へ移動") { plan.move(step.id, by: 1) }.disabled(step.id == plan.steps.last?.id)
                        Button("取り除く", role: .destructive) { plan.steps.removeAll { $0.id == rowID } }
                    } label: { Image(systemName: "ellipsis.circle").frame(width: 36, height: 44) }
                    .menuStyle(.button).accessibilityLabel("順番を変更・取り除く")
                }
                .transition(ScopeMotion.item(reduced: reduced))
            }
            .animation(ScopeMotion.Phase.row.animation(reduced: reduced), value: plan.steps.map(\.id))
            Button(action: addStep) { Label("項目を追加", systemImage: "plus").frame(minHeight: 40) }
                .buttonStyle(ScopePressStyle()).foregroundStyle(ice)
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("キャンセル") { dismiss() }
                Spacer()
                Button(route.original == nil ? "作成" : "保存") { save() }
                    .keyboardShortcut(.defaultAction).buttonStyle(ScopeButton(primary: true))
                    .disabled(plan.id.isEmpty)
            }.padding(14)
            if !issue.isEmpty { Text(issue).font(.callout).foregroundStyle(.orange).padding(.bottom, 8) }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Text(route.original == nil ? "新規プロジェクト" : "プロジェクト設定").font(.title2.weight(.light))
                    TextField("プロジェクト名", text: $plan.name).scopeField()
                    planningFields
                    TextField("目標（任意）", text: $plan.goal, axis: .vertical).scopeField()
                    Divider()
                    steps
                    Divider()
                    Toggle("一覧の上部に固定", isOn: $plan.pinned)
                    Toggle("起動時にこのプロジェクトを開く", isOn: $launch)
                    Text("計画とリンクは手動で同期されます。起動先はこの端末だけの設定です。")
                        .font(.caption).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
                    if route.removable {
                        Divider()
                        Button("プロジェクトを削除", role: .destructive) {
                            confirmRemove = true
                        }.buttonStyle(ScopePressStyle()).foregroundStyle(.red).frame(minHeight: 44)
                    }
                }.padding(20).frame(maxWidth: 620, alignment: .leading)
            }
        }.background(ground).foregroundStyle(.white).buttonStyle(ScopeButton())
        .toggleStyle(.switch).tint(Color(red: 0.23, green: 0.45, blue: 0.60))
        .interactiveDismissDisabled()
        .alert("「" + route.plan.name + "」を管理から削除しますか？", isPresented: $confirmRemove) {
            Button("キャンセル", role: .cancel) {}
            Button("削除", role: .destructive) { save(removing: true) }
        } message: { Text("この端末の案件とタスクを退避して管理一覧から外します。メモ、日報、添付、報告原文は残ります。開発の「管理データと復元」から戻せます。") }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 670)
        #endif
    }
}

private enum LibraryIssue: LocalizedError {
    case stale
    var errorDescription: String? { "別の操作で計画が変わりました。変更を控え、開き直してください。" }
}
private enum ArchiveUtility: Identifiable {
    case trash, order, taskOrder, calendar, day(String), templates, lookup, timeline(String)
    var id: String { String(describing: self) }
}
private extension PlanEditor {
    func dateOption(_ title: String, _ path: WritableKeyPath<ProjectPlan,String?>) -> some View {
        VStack(alignment: .leading) {
            Toggle(title, isOn: Binding(get: { plan[keyPath:path] != nil }, set: {
                plan[keyPath:path] = $0 ? ScopeWorkspace.dateKey(Date()) : nil
            }))
            if plan[keyPath:path] != nil {
                ScopeDateField(title: title, selection: Binding(get: {
                    let f = DateFormatter()
                    f.locale = Locale(identifier:"en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
                    return plan[keyPath:path].flatMap { f.date(from: $0) } ?? Date()
                }, set: { plan[keyPath:path] = ScopeWorkspace.dateKey($0) }))
            }
        }
    }
    @ViewBuilder var planningFields: some View {
        Picker("状態", selection: Binding(get: { plan.status ?? .active }, set: { plan.status = $0 })) {
            ForEach(ProjectPlan.Status.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.menu)
        DisclosureGroup("日程・関連リンク") {
            VStack(alignment: .leading, spacing: 12) {
                dateOption("開始日", \.startDay)
                dateOption("目標日", \.targetDay)
                Text("関連リンクを1行に1件入力").font(.caption)
                TextField("https://", text: Binding(get: { (plan.links ?? []).joined(separator:"\n") },
                    set: { plan.links = $0.components(separatedBy:"\n") }), axis: .vertical).scopeField()
            }.padding(.top,8)
        }
    }
}

private extension ScopeWorkspace {
    var localTools: LocalTools {
        (try? JSONDecoder().decode(LocalTools.self, from: toolsData)) ?? LocalTools()
    }
    func updateTools(_ action: (inout LocalTools) -> Void) {
        do {
            var data = toolsData.isEmpty ? LocalTools() : try JSONDecoder().decode(LocalTools.self, from: toolsData)
            action(&data)
            let encoded = try JSONEncoder().encode(data)
            try persistDev { $0.toolsCheckpoint = encoded }
            toolsData = encoded
        } catch { planIssue = "端末の設定を更新できませんでした。" }
    }
    var memos: [Post] {
        notes.filter { $0.kind == .note }.sorted { ($0.memo?.created ?? .distantPast) > ($1.memo?.created ?? .distantPast) }
    }
    func projectKey(_ value: String) -> String { library?.resolve(value) ?? ProjectOverview.key(value) }
    func displayProject(_ value: String) -> String {
        let id = projectKey(value)
        return projects.first { $0.id == id }?.name ?? value
    }
    var activeProjects: [ProjectOverview] {
        let ids = localTools.order.map(projectKey)
        let values = projects.filter { $0.plan?.status != .archived }
        if ids.isEmpty { return values }
        return values.sorted {
            let a = $0.plan?.pinned == true, b = $1.plan?.pinned == true
            if a != b { return a }
            return (ids.firstIndex(of:$0.id) ?? Int.max) < (ids.firstIndex(of:$1.id) ?? Int.max)
        }
    }
    var visibleMemos: [Post] {
        let pinned = memos.filter { $0.memo?.pinned == true }
        return pinned.isEmpty ? Array(memos.prefix(5)) : pinned
    }
    func toggleHomeSection(_ expanded: Binding<Bool>) {
        ScopeMotion.feedback()
        expanded.wrappedValue.toggle()
    }

    func homeSection<Content: View>(_ title: String, expanded: Binding<Bool>,
                                    @ViewBuilder content: () -> Content) -> some View {
        let isOpen = expanded.wrappedValue
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                toggleHomeSection(expanded)
            } label: {
                HStack(spacing: 12) {
                    Text(title).font(boardHeading)
                    Spacer(minLength: 0)
                    ZStack {
                        Capsule().frame(width: 15, height: 1.6)
                        Capsule().frame(width: 1.6, height: 15)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .opacity(isOpen ? 0 : 1)
                    }
                    .foregroundStyle(ice).frame(width: 28, height: 28).accessibilityHidden(true)
                }
                .frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(ScopePressStyle())
            .accessibilityLabel(Text(title))
            .accessibilityValue(Text(isOpen ? "展開中" : "折りたたみ中"))
            .accessibilityHint(Text(isOpen ? "折りたたみます" : "展開します"))
            .accessibilityAddTraits(.isHeader)
            Divider()
            HomeReveal(fraction: isOpen ? 1 : 0) {
                VStack(alignment: .leading, spacing: 0, content: content)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .clipped()
            .opacity(isOpen ? 1 : 0)
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
        }
    }

    var homeRecords: some View {
        VStack(alignment: .leading, spacing: 0) {
            let visible = visibleMemos
            let pinned = visible.first?.memo?.pinned == true
            homeSection(pinned ? "ピン留めしたメモ" : "最近のメモ", expanded: $memosExpanded) {
                if visible.isEmpty { Text("「＋ メモを書く」から始められます。").foregroundStyle(muted).padding(.vertical, 12) }
                ForEach(visible) { memo in
                    line(icon: pinned ? "pin.fill" : "doc.text", title: name(memo),
                         date: memo.memo.map { stamp(Self.dateKey($0.created)) }) { showMemo(memo) }
                        .contextMenu { memoActions(memo) }
                }
                Color.clear.frame(height: 14).accessibilityHidden(true)
            }
            journalList
        }
        // Animate the rendered values together, including the second header's position.
        .animation(reduced ? nil : ScopeMotion.disclosure, value: visibleMemos.map(\.id))
        .animation(reduced ? nil : ScopeMotion.disclosure, value: memosExpanded)
        .animation(reduced ? nil : ScopeMotion.disclosure, value: logsExpanded)
    }
    @ViewBuilder func projectGroup(_ kind:DevActivity?) -> some View {
        let list = activeProjects.filter { item in
            item.plan.flatMap { dev.cases[$0.identity]?.activity } == kind
        }
        if !list.isEmpty {
            Text(kind?.rawValue ?? "未分類・以前の記録").font(.callout.weight(.light)).foregroundStyle(ice)
                .padding(.top,22).padding(.bottom,6).accessibilityAddTraits(.isHeader)
            ForEach(list) { item in projectLine(item) }
        }
    }
    func projectLine(_ item: ProjectOverview) -> some View {
        let details = item.plan.flatMap { dev.cases[$0.identity] }
        return VStack(spacing:0) {
            Button(action: { choose(item) }) {
                HStack(spacing:12) {
                    Image(systemName:item.plan?.pinned == true ? "pin.fill" : "folder").foregroundStyle(ice)
                    VStack(alignment:.leading,spacing:6) {
                        Text(item.name).font(.title3.weight(.light)).lineLimit(2)
                        Text([details?.stage, nextAction(item)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator:"　·　"))
                            .font(.callout).foregroundStyle(muted).lineLimit(3)
                        if let pending = details?.decision, !pending.isEmpty {
                            Label(pending,systemImage:"questionmark.circle").font(.callout).foregroundStyle(ice).lineLimit(2)
                        }
                    }
                    Spacer()
                    Text((item.plan?.status ?? .active).rawValue).font(.caption).foregroundStyle(muted)
                    Image(systemName:"chevron.right").font(.caption)
                }.frame(minHeight:56).padding(.vertical,10).contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle())
            let work = dev.nextWork(item,day:todayKey,done:completedActions,details:true)
            if let title = work.title, !title.isEmpty {
                Button { addProjectToday(item,work:work,title:title) } label: {
                    Label("今日のタスクに追加",systemImage:"plus.circle").frame(minHeight:44)
                }.buttonStyle(ScopePressStyle()).foregroundStyle(ice)
                    .accessibilityLabel(item.name + "の次の作業を今日のタスクに追加")
                    .accessibilityIdentifier("project-add-today")
            }
            Divider()
        }
    }
    @ViewBuilder func projectMeta(_ item: ProjectOverview) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text([(item.plan?.status ?? .active).rawValue, item.plan?.startDay.map { "開始 " + $0 },
                  item.plan?.targetDay.map { "目標 " + $0 }].compactMap { $0 }.joined(separator:"　"))
                .font(.callout).foregroundStyle(muted)
            if let plan = item.plan {
                proofLabel(SyncProof.plan(plan.identity),try? plan.digest(),prefix:"計画")
            }
            ForEach(Array((item.plan?.links ?? []).enumerated()),id:\.offset) { _, link in
                if let url = MemoFields.validatedSourceURL(link) {
                    Link(destination:url) { Label(link, systemImage:"link").lineLimit(2) }.foregroundStyle(ice)
                }
            }
        }
    }
    func changeMemo(_ post: Post, change: (inout MemoFields) -> Void) async {
        var fields = post.memo ?? MemoFields()
        change(&fields)
        if let error = await notebook.editMemo(post,body:post.text,title:fields.title ?? "",fields:fields) {
            planIssue = error
        } else if fields.pinned != post.memo?.pinned { ScopeMotion.feedback() }
    }
    @ViewBuilder func memoActions(_ post: Post) -> some View {
        Button(post.memo?.pinned == true ? "ピン留めを解除" : "ピン留め") {
            Task { await changeMemo(post) { $0.pinned = $0.pinned == true ? nil : true } }
        }
        Button("複製") {
            Task {
                if let id = await notebook.duplicateMemo(post.id),
                   let copy = notebook.posts.first(where:{ $0.id == id }) { showMemo(copy) }
            }
        }
        Menu("プロジェクトを移動") {
            Button("未所属") { Task { await changeMemo(post) { $0.project = nil } } }
            ForEach(projects) { dest in
                Button(dest.name) { Task { await changeMemo(post) { $0.project = dest.name } } }
            }
        }
        Menu("やることに追加") {
            ForEach(activeProjects) { dest in Button(dest.name) { editPlan(dest,adding:post) } }
            Button("新しいプロジェクト") { editPlan(nil,adding:post) }
        }
        Menu("メモを関連付ける") {
            ForEach(memos.filter { $0.id != post.id }) { other in
                let pair = [post.id, other.id]
                let linked = localTools.pairs.contains { Set($0) == Set(pair) }
                Button((linked ? "解除　" : "") + name(other)) {
                    updateTools { data in
                        if linked { data.pairs.removeAll { Set($0) == Set(pair) } }
                        else { data.pairs.append(pair) }
                    }
                }
            }
        }.disabled(memos.count < 2)
        Button("ゴミ箱に移動",role:.destructive) { pendingDelete = post }
    }
    func memoTools(_ post: Post) -> some View {
        Menu { memoActions(post) } label: {
            Image(systemName:post.memo?.pinned == true ? "pin.fill" : "ellipsis.circle")
        }.accessibilityLabel("メモの操作").disabled(notebook.busy)
    }
    @ViewBuilder func linkedRows(_ post: Post) -> some View {
        let ids = Set(localTools.pairs.filter { $0.contains(post.id) }.flatMap { $0 })
        ForEach(memos.filter { $0.id != post.id && ids.contains($0.id) }) { linked in
            Button { showMemo(linked) } label: { Label(name(linked),systemImage:"link").lineLimit(2) }
        }
    }
}

private extension ScopeWorkspace {
    func previousActions() -> [(String,String)] {
        var results: [(String,String)] = []
        var seen = Set<String>()
        for dateKey in saved.keys.filter({ $0 < key }).sorted(by: >) {
            guard let log = saved[dateKey] else { continue }
            if let next = log.next, !next.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, seen.insert("").inserted {
                results.append(("",next))
            }
            for entry in log.items.reversed() where !entry.next.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                if seen.insert(projectKey(entry.tag)).inserted { results.append((displayProject(entry.tag),entry.next)) }
            }
        }
        return results
    }
    func appendSummary(_ value:String) {
        day.text += (day.text.isEmpty ? "" : "\n\n") + value
        expandedItem = nil
    }
    func carry(_ tag:String,_ next:String) {
        if tag.isEmpty {
            if !(day.goal ?? "").components(separatedBy:"\n").contains(next) {
                day.goal = [day.goal ?? "",next].filter { !$0.isEmpty }.joined(separator:"\n")
            }
            expandedItem = nil
        } else if let found = day.items.first(where:{ projectKey($0.tag) == projectKey(tag) && $0.text == next }) {
            expandedItem = found.id
        } else {
            let row = LogItem(tag:tag,text:next)
            day.items.append(row)
            expandedItem = row.id
        }
    }
    func activitySnapshot() -> DayActivity {
        DayActivity(date: key, library: library ?? ProjectLibrary(), posts: memos, log: cleanedDay)
    }

    var activityButton: some View {
        Button { activity = activitySnapshot() } label: {
            Label(key == Self.dateKey(Date()) ? "今日の開発" : "この日の開発", systemImage: "list.bullet.rectangle")
        }.disabled(!logsReady || key != loadedDay || library == nil)
    }

    var logMenu: some View {
            Menu {
                Button("ゴール・関連メモを記入") { extraSummary = true; expandedItem = nil; logTarget = "log-editor" }
                Menu("まとめの形式") {
                    ForEach(["指定なし","標準","30秒"],id: \.self) { format in
                        Button(format) { day.template = format; expandedItem = nil; logTarget = "log-editor" }
                    }
                }
                Divider()
                Button("この日に完了したタスクを取り込む") {
                    let count = day.importCompleted(library?.plans ?? [],on:key)
                    toolMessage = count == 0 ? "この日に未取り込みの完了タスクはありません。" : "\(count)件を追記しました。ログを保存してください。"
                }
                Menu("前回の次の一手を引き継ぐ") {
                    let choices = previousActions()
                    if choices.isEmpty { Text("以前の次の一手はありません") }
                    ForEach(choices.indices,id:\.self) { i in
                        let choice = choices[i]
                        Button((choice.0.isEmpty ? "まとめ" : choice.0) + "　" + choice.1) { carry(choice.0,choice.1) }
                    }
                }
                Divider()
                ForEach(localTools.templates) { template in
                    Button("追記　" + template.name) { appendSummary(template.body) }
                }
                Button("テンプレートを作成・編集") { utility = .templates }
                if let record = saved[key] {
                    Divider()
                    Button(logChanged ? "保存版を書き出す" : "Markdownを書き出す") {
                        exportName = key + ".md"
                        document = MarkdownFile("# " + key + "\n\n" + record.markdown); exporting = true
                    }
                }
            } label: { Image(systemName:"ellipsis").frame(minWidth:22) }
            .menuStyle(.button).accessibilityLabel("ログのその他の操作")
            .disabled(!logsReady || key != loadedDay)
    }
    @ViewBuilder func utilityView(_ tool: ArchiveUtility) -> some View {
        VStack(spacing:0) {
            HStack {
                Text(tool.title).font(.body.weight(.light))
                Spacer()
                Button("閉じる") { utility = nil }
            }.padding(14)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    switch tool {
                    case .trash:
                        Text("この端末でビルド18以降に削除したメモ").font(.caption).foregroundStyle(muted)
                        if notebook.trash.isEmpty { Text("ゴミ箱は空です。") }
                        ForEach(notebook.trash) { memo in
                            HStack {
                                Text(name(memo)).lineLimit(3)
                                Spacer()
                                Button("復元") { Task { await notebook.recoverMemo(memo.id) } }.disabled(notebook.busy)
                            }
                            Divider()
                        }
                    case .order: orderContent
                    case .taskOrder: taskOrderContent
                    case .calendar:
                        DayPicker(initial:date, days:history) { selected in
                            utility = nil; tagFilter = nil; openDate(selected)
                        }
                    case .day(let date):
                        ForEach(journalRows.filter { $0.hit.date == date }) { row in
                            Button { openHit(row.hit) } label: {
                                VStack(alignment:.leading,spacing:5) {
                                    Text(verbatim:row.hit.tag).font(boardCaption).foregroundStyle(ice)
                                    Text(verbatim:row.title).font(boardBody)
                                }.frame(maxWidth:.infinity,minHeight:44,alignment:.leading).contentShape(Rectangle())
                            }.buttonStyle(ScopePressStyle())
                        }
                    case .templates:
                        TemplateForm(templates:localTools.templates) { list in
                            updateTools { $0.templates = list }
                        }
                    case .lookup: lookup
                    case .timeline(let id):
                        if let item = projects.first(where: { $0.id == id }) { timeline(item) }
                    }
                }.padding(18).frame(maxWidth:650,alignment:.leading)
            }
        }.background(ground).foregroundStyle(.white).buttonStyle(ScopeButton())
        #if os(macOS)
        .frame(minWidth:520,idealWidth:570,minHeight:520,idealHeight:620)
        #endif
    }
    var taskOrderContent: some View {
        let list = homeQueue
        return VStack(alignment: .leading, spacing: 12) {
            Text("上にあるプロジェクトから、未完了のタスクを1件ずつ表示します。")
                .font(.callout).foregroundStyle(muted)
            ForEach(Array(list.enumerated()), id: \.element.id) { index, project in
                HStack {
                    Text("\(index + 1)").monospacedDigit().foregroundStyle(muted)
                    Text(project.name)
                    Spacer()
                    ForEach([-1, 1], id: \.self) { delta in
                        Button {
                            guard list.indices.contains(index + delta) else { return }
                            var ids = list.map(\.id)
                            ids.swapAt(index, index + delta)
                            updateTools { $0.taskOrder = ids }
                        } label: {
                            Image(systemName: delta < 0 ? "arrow.up" : "arrow.down").frame(minWidth: 24, minHeight: 26)
                        }.disabled(!list.indices.contains(index + delta))
                            .accessibilityLabel(project.name + (delta < 0 ? "を上へ" : "を下へ"))
                    }
                }
                Divider()
            }
            if localTools.taskOrder != nil {
                Button("最初の順番に戻す") { updateTools { $0.taskOrder = nil } }
            }
            Text("順番はこの端末に保存されます。").font(.caption).foregroundStyle(muted)
        }
    }

    func moveProject(_ item: ProjectOverview,_ offset:Int) {
        var list = activeProjects
        guard let i = list.firstIndex(where: { $0.id == item.id }), list.indices.contains(i+offset),
              (item.plan?.pinned == true) == (list[i+offset].plan?.pinned == true) else { return }
        list.swapAt(i,i+offset)
        updateTools { $0.order = list.map(\.id) }
    }
    @ViewBuilder var orderContent: some View {
        Text("この端末の表示順を変更します。上部に固定したものは、固定した範囲で移動できます。").font(.caption).foregroundStyle(muted)
        let list = activeProjects
        ForEach(Array(list.enumerated()),id:\.element.id) { i,item in
            HStack {
                if item.plan?.pinned == true { Image(systemName:"pin.fill").foregroundStyle(ice) }
                Text(item.name)
                Spacer()
                ForEach([-1,1],id:\.self) { delta in
                    Button { moveProject(item,delta) } label: { Image(systemName:delta < 0 ? "arrow.up" : "arrow.down") }
                        .disabled(!list.indices.contains(i+delta) || (list[i+delta].plan?.pinned == true) != (item.plan?.pinned == true))
                        .accessibilityLabel(delta < 0 ? "上へ" : "下へ")
                }
            }
        }
        Button("日付順に戻す") { updateTools { $0.order = [] } }
        Divider()
        Text("アーカイブ").font(.body.weight(.light))
        ForEach(projects.filter { $0.plan?.status == .archived }) { item in
            Button(item.name) { utility = nil; choose(item) }
        }
        Text("アーカイブから戻すには、開いて「設定」で状態を変更してください。").foregroundStyle(muted).font(.caption)
    }
}
private extension ArchiveUtility {
    var title:String {
        switch self {
        case .lookup: return "ログを検索"
        case .calendar: return "ログのカレンダー"
        case .day(let date): return date
        case .order: return "並べ替え・アーカイブ"
        case .taskOrder: return "今日のタスクの順番"
        case .templates: return "ログのテンプレート"
        case .trash: return "ゴミ箱"
        case .timeline: return "プロジェクトの履歴"
        }
    }
}
private struct DayPicker: View {
    @State var initial: Date
    let days: [String:DayLog]
    let select: (String)->Void
    var body: some View {
        LogMonth(selection:$initial,days:days)
        let key = ScopeWorkspace.dateKey(initial)
        Button(days[key] == nil ? key+" に書く" : key+" を開く") { select(key) }
            .buttonStyle(ScopeButton(primary:true))
        Divider()
        Text("記録のある日").font(.body.weight(.light))
        ForEach(days.keys.sorted(by:>),id:\.self) { date in
            Button { select(date) } label: {
                HStack {
                    Text(date).monospacedDigit()
                    Text(String(days[date]?.entryCount ?? 0) + "件").font(.caption).foregroundStyle(ice)
                    Text(days[date]?.tags.joined(separator:" · ") ?? "").lineLimit(1)
                    Spacer()
                    Image(systemName:"chevron.right")
                }.frame(minHeight:44).contentShape(Rectangle())
            }.buttonStyle(ScopePressStyle())
        }
    }
}
private struct TemplateForm: View {
    @StateObject private var composition = ScopeComposition()
    let templates:[LocalTools.Template]
    let save: ([LocalTools.Template])->Void
    @State private var form = LocalTools.Template(name:"",body:"")
    @State private var removing: LocalTools.Template?
    var body: some View {
        Text("この端末に保存します。ログの「1日のまとめ」に追記できます。").foregroundStyle(muted)
        TextField("名前",text:$form.name).scopeField()
        ScopeEditor(composition: composition, placeholder:"例：試したこと・結果・疑問",text:$form.body,height:140)
        HStack {
            Button("新規入力") { form = .init(name:"",body:"") }
            Button("保存") {
                composition.finish()
                guard !form.body.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return }
                var next = templates.filter { $0.id != form.id }
                next.append(form); save(next)
                form = .init(name:"",body:"")
            }.buttonStyle(ScopeButton(primary:true))
                .disabled(form.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (!composition.pending && form.body.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty))
        }
        ForEach(templates) { template in
            HStack {
                Button(template.name) { form = template }
                Spacer()
                Button("削除",role:.destructive) { removing = template }
            }
        }
        .alert("テンプレートを削除しますか？",isPresented:Binding(get:{removing != nil},set:{if !$0 { removing = nil }}),presenting:removing) { item in
            Button("キャンセル",role:.cancel) {}
            Button("削除",role:.destructive) { save(templates.filter { $0.id != item.id }) }
        }
    }
}

private struct LogComparison: Identifiable {
    let id = UUID()
    let date: String
    let stored: DayLog
    let draft: DayDraft
}

private struct LogComparisonView: View {
    let item: LogComparison
    let combine: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("ログの比較").font(.title2.weight(.light))
                Spacer()
                Button("戻る") { dismiss() }
            }
            Text(item.date).font(.callout.monospacedDigit()).foregroundStyle(muted)
            Text("同じ日の保存版と下書きがあります。異なる内容を両方残し、編集してから保存できます。")
                .font(.callout).lineSpacing(3)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("現在の保存版").foregroundStyle(ice)
                    Text(item.stored.markdown).textSelection(.enabled)
                    Divider()
                    Text("この端末の下書き").foregroundStyle(ice)
                    Text(item.draft.value.markdown).textSelection(.enabled)
                }.lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button(action: combine) {
                Text("両方を残して編集").frame(maxWidth: .infinity)
            }.buttonStyle(ScopeButton(primary: true))
        }
        .padding(20).background(ground).foregroundStyle(.white)
        #if os(macOS)
        .frame(minWidth: 500, idealWidth: 560, minHeight: 500, idealHeight: 620)
        #endif
    }
}

private struct DayActivityView: View {
    let activity: DayActivity
    let add: (Set<UUID>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var omitted: Set<UUID> = []
    private var selected: Set<UUID> { activity.available.subtracting(omitted) }

    private func counter(_ title: String, _ value: Int) -> some View {
        HStack {
            Text(title).foregroundStyle(muted)
            Spacer()
            Text("\(value)件").monospacedDigit()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(activity.date).font(.caption).foregroundStyle(muted)
                    Text(activity.date == ScopeWorkspace.dateKey(Date()) ? "今日の開発" : "この日の開発")
                        .font(.title2.weight(.light)).accessibilityAddTraits(.isHeader)
                }
                Spacer()
                Button("閉じる") { dismiss() }
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    counter("完了したタスク", activity.taskCount)
                    counter("追加したメモ", activity.rows.count - activity.taskCount)
                    counter("対象プロジェクト", activity.projects.compactMap { $0 }.count)
                    Divider()
                    if activity.rows.isEmpty {
                        Text("この日に完了したタスクや新しく保存したメモはありません。").foregroundStyle(muted)
                    } else {
                        Text("選んだ項目をタグ別の下書きに追加します。メモはタイトルか本文の先頭行のみ、未所属は「1日のまとめ」の関連メモに入ります。")
                            .font(.callout).foregroundStyle(muted).lineSpacing(3)
                    }
                    ForEach(activity.projects, id: \.self) { project in
                        Text(project ?? "未所属").font(.body.weight(.light)).foregroundStyle(ice).padding(.top, 10)
                        ForEach(activity.rows.filter { $0.project == project }) { row in
                            activityRow(row)
                            Divider()
                        }
                    }
                }.padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { add(selected) } label: {
                Text(activity.available.isEmpty ? (activity.rows.isEmpty ? "取り込む項目がありません" : "すべて取り込み済み") :
                        "\(selected.count)件をログに取り込む").frame(maxWidth: .infinity)
            }.buttonStyle(ScopeButton(primary: true)).disabled(selected.isEmpty)
        }.padding(20).background(ground).foregroundStyle(.white)
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 530, minHeight: 460, idealHeight: 580)
        #endif
    }

    private func activityRow(_ row: DayActivity.Row) -> some View {
        let taken = activity.imported.contains(row.id)
        return Button {
            if !omitted.insert(row.id).inserted { omitted.remove(row.id) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: omitted.contains(row.id) ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(taken ? muted : ice).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.isTask ? "タスク" : "メモ").font(.caption).foregroundStyle(muted)
                    Text(row.title).lineSpacing(3).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                if taken { Text("取り込み済み").font(.caption).foregroundStyle(muted) }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(ScopePressStyle()).disabled(taken)
            .accessibilityValue(taken ? "取り込み済み" : (omitted.contains(row.id) ? "未選択" : "選択中"))
    }
}

private extension ProjectOverview.Entry {
    var hit: LogHit {
        LogHit(date:date,itemID:item.id,tag:item.tag,body:item.text,next:item.next.trimmingCharacters(in:.whitespacesAndNewlines))
    }
}

private extension ScopeWorkspace {
    func proofLabel(_ record:String, _ version:String?, prefix:String = "保存済み") -> some View {
        let label = SyncProof.read(proofData).label(record,version)
        return Text(prefix + " · " + label + (label == "競合あり" ? "　両端末の内容を確認してください" : ""))
            .font(.caption).foregroundStyle(label == "競合あり" ? ice : muted)
    }
    var completedActions: Set<String> { localTools.completedActions ?? [] }
    func remember(_ name:String) {
        let id = projectKey(name)
        guard !id.isEmpty else { return }
        updateTools { $0.recentProject = id; $0.recentDay = Self.dateKey(Date()) }
    }
    var homeQueue: [ProjectOverview] {
        ProjectOverview.homeQueue(in: activeProjects, order: (localTools.taskOrder ?? []).map(projectKey))
    }
    var todayProject: ProjectOverview? {
        todayRows.first { !$0.done }?.project ?? homeQueue.first { $0.pendingEntry(completedActions) != nil }
    }
    func personalNext(_ item:ProjectOverview) -> ProjectPlan.Step? {
        dev.nextWork(item,day:todayKey,done:completedActions,details:false).step
    }
    func nextAction(_ item: ProjectOverview) -> String? {
        dev.nextWork(item,day:todayKey,done:completedActions,details:false).title
    }
    func dailyFinished(_ item: ProjectOverview) -> Bool {
        guard let plan = item.plan else { return false }
        return plan.next(on: todayKey) == nil && plan.steps.contains { plan.repeatsDaily($0) }
    }
    func markAction(_ hit: LogHit, completeOnly: Bool = false) {
        ScopeMotion.feedback()
        updateTools { tools in
            var done = tools.completedActions ?? []
            if !done.insert(hit.token).inserted && !completeOnly { done.remove(hit.token) }
            tools.completedActions = done
        }
        if hit.itemID != nil { remember(hit.tag) }
    }
    func openHit(_ hit: LogHit) {
        guard closeLog(returnToOrigin:false) else { return }
        utility = nil
        guard journalRows.contains(where: { $0.id == hit.id }), hit.source(in:history) != nil else {
            journalNotice = "記録が変わりました。更新した一覧から選び直してください。"
            return
        }
        expandedLog = hit.id
        #if os(macOS)
        if currentProject?.entries.contains(where: { $0.id == hit.id }) == true {
            logTarget = "project-log"
            return
        }
        projectID = nil
        section = .development
        logsExpanded = true
        logTarget = hit.id
        #endif
    }
    @ViewBuilder var lookup: some View {
        let done = completedActions
        let hits = LogHit.search(history,text:query,tag:searchTag,pending:onlyPending,done:done,library:library ?? ProjectLibrary())
        TextField("本文・次の一手・日付",text:$query).scopeField()
            .focused($findingLog)
            #if os(macOS)
            .onAppear { findingLog = true }
            #endif
            .accessibilityIdentifier("scope-log-query")
        Menu {
            Button("すべてのタグ") { searchTag = nil }
            ForEach(availableTags,id:\.self) { tag in Button(tag) { searchTag = tag } }
        } label: {
            Label(searchTag ?? "すべてのタグ",systemImage:"tag")
        }.menuStyle(.button)
        Toggle("未完了の次の一手だけ",isOn:$onlyPending).toggleStyle(.switch)
        Text("ログの完了チェックはこの端末のみ。チェックを外すと未完了に戻せます。")
            .font(.caption).foregroundStyle(muted)
        if hits.isEmpty { Text("該当するログはありません。").foregroundStyle(muted) }
        LazyVStack(alignment:.leading,spacing:12) {
            ForEach(hits) { hit in
                Divider()
                HStack(alignment:.top,spacing:10) {
                    Button { openHit(hit) } label: {
                        VStack(alignment:.leading,spacing:6) {
                            Text(hit.date + "   /   " + hit.tag + (drafts[hit.date] == nil ? "" : " · 下書き"))
                                .font(.callout).foregroundStyle(ice)
                            if !hit.body.isEmpty { Text(hit.body).lineSpacing(3).lineLimit(3) }
                            if !hit.next.isEmpty {
                                Text("次　" + hit.next).strikethrough(done.contains(hit.token)).foregroundStyle(muted)
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(ScopePressStyle())
                    if !hit.next.isEmpty {
                        Button { markAction(hit) } label: {
                            Image(systemName:done.contains(hit.token) ? "checkmark.circle.fill" : "circle")
                                .font(.title2).frame(width:44,height:44).contentShape(Rectangle())
                        }.buttonStyle(ScopePressStyle()).accessibilityLabel(done.contains(hit.token) ? "未完了に戻す" : "次の一手を完了")
                    }
                }
            }
        }
    }
    @ViewBuilder func timeline(_ item:ProjectOverview) -> some View {
        Text(item.name).font(.title2)
        ForEach(item.timeline(dayKey:Self.dateKey),id:\.date) { group in
            Text(group.date.isEmpty ? "日付未記録" : group.date).font(.callout.monospacedDigit()).foregroundStyle(ice)
            ForEach(group.events) { event in
                switch event {
                case .log(let entry):
                    eventRow("開発ログ","chevron.left.forwardslash.chevron.right",LogJournal.title(entry.item.preview)) {
                        utility = nil; showLog(item,entry:entry)
                    }
                case .memo(let post):
                    eventRow("メモ","doc.text",name(post)) { utility = nil; showMemo(post) }
                case .step(let step):
                    eventRow("完了","checkmark.circle",step.title) {
                        utility = nil; choose(item); taskTarget = step.id
                    }
                }
            }
            Divider()
        }
    }
    func eventRow(_ kind:String,_ icon:String,_ text:String,action:@escaping () -> Void) -> some View {
        Button(action:action) {
            HStack(spacing:12) {
                Label(kind,systemImage:icon).font(.caption).foregroundStyle(muted).fixedSize()
                Text(text).lineSpacing(3).lineLimit(3).frame(maxWidth:.infinity,alignment:.leading)
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(muted)
            }.frame(minHeight:44).contentShape(Rectangle())
        }.buttonStyle(ScopePressStyle())
    }
}

private struct LogMonth: View {
    @Binding var selection: Date
    let days: [String:DayLog]
    private let cal = Calendar(identifier:.gregorian)
    var body: some View {
        if let first = cal.dateInterval(of:.month,for:selection)?.start,
           let count = cal.range(of:.day,in:.month,for:first)?.count {
            let offset = cal.component(.weekday,from:first) - 1
            HStack {
                Button { move(-1) } label: { Image(systemName:"chevron.left") }.accessibilityLabel("前月")
                Spacer()
                Text(String(ScopeWorkspace.dateKey(selection).prefix(7))).monospacedDigit()
                Spacer()
                Button("今日") { selection = Date() }
                Button { move(1) } label: { Image(systemName:"chevron.right") }.accessibilityLabel("翌月")
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:0),spacing:1),count:7),spacing:4) {
                ForEach(["日","月","火","水","木","金","土"],id:\.self) { Text($0).font(.caption).foregroundStyle(muted) }
                ForEach(0..<(offset+count),id:\.self) { index in
                    if index < offset { Color.clear.frame(height:44) }
                    else if let date = cal.date(byAdding:.day,value:index-offset,to:first) {
                        cell(date)
                    }
                }
            }
            Text("下段は項目数です。1日のまとめとタグ別の項目を数え、下書きも含みます。").font(.caption).foregroundStyle(muted)
        }
    }
    func cell(_ date:Date) -> some View {
        let key = ScopeWorkspace.dateKey(date)
        let count = days[key]?.entryCount ?? 0
        let selected = cal.isDate(date,inSameDayAs:selection)
        return Button { selection = date } label: {
            VStack(spacing:2) {
                Text(String(cal.component(.day,from:date))).monospacedDigit()
                Text(count > 0 ? "\(count)件" : " ").font(.caption2).foregroundStyle(selected ? Color.black : ice)
            }.frame(maxWidth:.infinity,minHeight:44)
                .foregroundStyle(selected ? Color.black : Color.white)
                .background(selected ? ice : count > 0 ? panel : .clear,in:RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }.buttonStyle(ScopePressStyle()).accessibilityLabel(key + "、\(count)件").accessibilityAddTraits(selected ? .isSelected : [])
    }
    func move(_ delta:Int) {
        if let date = cal.date(byAdding:.month,value:delta,to:selection) { selection = date }
    }
}

// Keep transfers tied to the existing plan or local task. No synthetic project
// ever enters the library and a check mark never creates a learning evaluation.
private extension ScopeWorkspace {
    var homeItems: [TodayItem] {
        guard !unsafeManagement else { return [] }
        return dev.studyRows(on:todayKey,projects:todayRows)
    }
    func prepareActions() throws {
        guard let library, dev.managementStamp == library.managementStamp else { throw DevArchive.Issue.stale }
        // A Build 35 archive can be marked ready while missing its first lesson.
        // Commit only the checked snapshot, under the existing stale-write protection.
        var prepared = dev
        prepared.prepareStudy(library:library)
        if prepared != dev {
            try persistDev { $0 = prepared }
        }
    }
    func openAction(_ stage:StudyStage?,scopedID:String? = nil) {
        guard !unsafeManagement, let library, library.managementStamp == dev.managementStamp else {
            planIssue = ManagementStore.Issue.pending.localizedDescription
            return
        }
        do {
            var target: DevData.StudyTarget?
            var scheduled: String?
            if let stage {
                let completed = dev.studyCompleted(stage,on:todayKey,in:library)
                let reserved = homeItems.first { $0.info.stage == stage && $0.canRecordSuccessor }?.nextStudyID
                if scopedID == nil, completed, reserved == nil {
                    _ = try dev.editTarget(stage,scopedID:nil,in:library)
                    scheduled = try (dev.personal ?? PersonalTasks()).nextStudyDay(after:todayKey)
                } else {
                    target = try dev.editTarget(stage,scopedID:scopedID ?? reserved,in:library)
                    if let date = target?.fields.scheduledDay, date > todayKey { scheduled = date }
                }
            }
            actionEditor = ActionRoute(stage:stage,target:target,scheduled:scheduled,day:todayKey,archive:dev,library:library,choices:homeQueue)
        } catch { planIssue = error.localizedDescription }
    }
    private func validateAction(_ route:ActionRoute) throws {
        try requireToday()
        guard todayKey == route.day, dev == route.archive, library == route.library,
              !unsafeManagement else { throw DevArchive.Issue.stale }
    }
    @ViewBuilder private func actionEditorView(_ route:ActionRoute) -> some View {
        let local = route.archive.personal ?? PersonalTasks()
        if let stage = route.stage {
            let initial = route.target?.step.title
            let suggestions = route.archive.suggestedWork(stage,library:route.library).filter {
                $0 != initial && !route.archive.existingStudyAction($0,in:route.library,stage:stage)
            }
            StudyEditor(stage:stage,original:initial,suggested:suggestions,
                        successor:route.scheduled != nil,scheduled:route.scheduled) { text in
                try validateAction(route)
                try dev.validateStudyName(text,stage:stage,excluding:route.target?.scopedID,in:route.library)
                if let active = route.target, var plan = active.plan {
                    guard plan.editNext(active.step.id,title:text) else { throw TaskDraft.Issue.stale }
                    try saveTask(plan,plan.id,[:])
                } else {
                    try persistDev { archive in
                        try archive.recordStudyInput(stage,input:text,target:route.target?.step.id,in:route.library,today:todayKey)
                    }
                }
                ScopeMotion.feedback()
            }
        } else {
            TaskEditor(project:nil,step:nil,extra:TaskInfo(),choices:route.choices,
                       activities:route.archive.activities,day:route.day,personal:local,saveLocal:{ draft in
                try validateAction(route)
                var copy = local
                try copy.apply(draft,on:route.day)
                try savePersonal(local,copy)
            }) { updated, previous, changes in
                try validateAction(route)
                try saveTask(updated,previous,changes)
            }
        }
    }
    func refreshTodoDay() {
        let actual = Self.dateKey(Date())
        if actual != todayKey { todayKey = actual; running = nil }
    }
    func requireToday() throws {
        guard todayKey == Self.dateKey(Date()) else {
            refreshTodoDay()
            throw LibraryIssue.stale
        }
    }
    func savePersonal(_ old: PersonalTasks, _ new: PersonalTasks) throws {
        try requireToday()
        try persistDev { value in
            guard (value.personal ?? PersonalTasks()) == old, let library else { throw DevArchive.Issue.stale }
            for step in old.plan.steps where old.info[step.id]?.stage != nil {
                if let edited = new.plan.steps.first(where:{ $0.id == step.id }), step.done != edited.done {
                    try value.checkStudyToggle(nil,step:step.id,in:library,on:todayKey)
                }
            }
            value.personal = new
            if let active = value.activeTodo, active.hasPrefix("personal:"),
               !new.items(on:todayKey).contains(where:{ $0.scopedID == active && !$0.done }) {
                value.activeTodo = nil
            }
        }
        if let id = running, id.hasPrefix("personal:"),
           !new.items(on:todayKey).contains(where:{ $0.scopedID == id && !$0.done }) { running = nil }
    }
    func beginTodo(_ item: TodayItem) {
        do {
            try requireToday()
            guard homeItems.contains(where:{ $0.scopedID == item.scopedID && !$0.done }) else { throw LibraryIssue.stale }
            try persistDev { archive in
                archive.activeTodo = item.isRoutine ? nil : item.scopedID
                if item.isRoutine { return }
                var extra = item.info
                extra.continuationDay = extra.continuationDay ?? todayKey
                if item.isPersonal {
                    guard archive.personal?.plan.steps.contains(where:{ $0.id == item.id }) == true else { throw LibraryIssue.stale }
                    archive.personal?.info[item.id] = extra
                } else if let plan = item.project.plan {
                    guard library?.plan(plan.id) == plan else { throw LibraryIssue.stale }
                    archive.info[plan.identity,default:[:]][item.id] = extra
                }
            }
            running = item.scopedID
        } catch { planIssue = error.localizedDescription }
    }
    func toggleTodo(_ item:TodayItem) {
        do {
            try requireToday()
            if item.isPersonal {
                guard let old = dev.personal, homeItems.contains(where:{
                    $0.scopedID == item.scopedID && $0.done == item.done
                }) else { throw LibraryIssue.stale }
                var copy = old
                try copy.toggle(item.id,on:todayKey)
                try savePersonal(old,copy)
                ScopeMotion.feedback()
            } else if let plan = item.project.plan {
                toggleStep(plan,step:item.id,stay:true)
            }
        } catch { planIssue = error.localizedDescription }
    }

    func addLearningToday(_ name:String, _ unit:String?) throws {
        try requireToday()
        guard !unsafeManagement, let library, library.managementStamp == dev.managementStamp else {
            throw DevArchive.Issue.stale
        }
        let seed = ProjectOverview.key(ManagedValues.seeds[0].name)
        let plan = library.plans.first(where:{ $0.keys.contains(seed) })
        try transfer(name,unit:unit,plan:plan,step:nil)
    }
    func addProjectToday(_ item:ProjectOverview, work:DevData.NextWork, title:String) {
        do {
            try requireToday()
            guard let live = projects.first(where:{ $0.id == item.id }), live.plan == item.plan,
                  dev.nextWork(live,day:todayKey,done:completedActions,details:true).title == title
            else { throw LibraryIssue.stale }
            try transfer(title,unit:nil,plan:item.plan,step:work.step)
            go(.home)
        } catch { planIssue = error.localizedDescription }
    }
    func transfer(_ name:String,unit:String?,plan:ProjectPlan?,step:ProjectPlan.Step?) throws {
        guard let library else { throw LibraryIssue.stale }
        let fromProject = plan.flatMap { dev.cases[$0.identity]?.activity }
        let stage:StudyStage? = {
            guard step == nil, fromProject != .agentic else { return nil }
            if unit != nil || fromProject == .theory || plan == nil {
                return dev.suggestedWork(.review,library:library).contains(name) ? .review : .theory
            }
            return fromProject == .practice ? .practice : nil
        }()
        if let stage {
            try persistDev { archive in
                try archive.addStudyAction(stage,input:name,unit:unit,project:plan,in:library,on:todayKey)
            }
            ScopeMotion.feedback()
            return
        }
        let transfer = try dev.toToday(title:name,unit:unit,plan:plan,step:step,on:todayKey)
        if transfer.personal {
            try savePersonal(dev.personal ?? PersonalTasks(),transfer.local)
        } else if let plan {
            guard library.plan(plan.id) == plan else { throw LibraryIssue.stale }
            let proposed = dev.cases[plan.identity]?.proposedNext
            try storePlan(transfer.plan,replacing:plan.id,launch:library.launchID == plan.id,
                          extras:transfer.fields,stay:true,consuming:proposed == name ? proposed : nil)
        }
        ScopeMotion.feedback()
    }

    func openManagement() {
        do {
            guard let file = devFile, !unsafeManagement else { throw DevArchive.Issue.unavailable }
            let store = ManagementStore(file:file)
            let image = try store.snapshot()
            let state = try image.read()
            guard state.dev == dev, state.library == library else { throw LibraryIssue.stale }
            managementReview = ManagementReview(snapshot:image,records:try store.backups(),
                projects:state.library.plans.count,
                tasks:state.library.plans.reduce(0) { $0 + $1.steps.count } + (dev.personal?.managedCount ?? 0),
                learning:dev.learning?.filter { $0.deletedAt == nil }.count ?? 0)
        } catch { planIssue = error.localizedDescription }
    }
    func manage(_ operation:ManagementStore.Operation, expected:ManagementSnapshot) throws {
        guard let file = devFile, !unsafeManagement else { throw DevArchive.Issue.unavailable }
        let previous = try expected.read()
        guard previous.dev == dev, previous.library == library else { throw LibraryIssue.stale }
        let image: ManagementSnapshot
        do { image = try ManagementStore(file:file).apply(operation,expected:expected) }
        catch ManagementStore.Issue.pending {
            stopManagement()
            NotificationCenter.default.post(name:Self.managementBlocked,object:file)
            throw ManagementStore.Issue.pending
        }
        dev = try image.read().dev
        planData = image.plans ?? Data()
        toolsData = image.tools ?? Data()
        try prepareActions()
        running = nil
        projectID = nil
        refreshProjects()
        NotificationCenter.default.post(name:DevArchive.changed,object:file)
        switch operation {
        case .delete:
            section = .development
            managementNotice = "管理一覧から外しました。開発の「管理データと復元」から元に戻せます。"
        case .reset:
            section = .home
            managementNotice = "この端末の管理データを退避し、3案件と初日の学習作業3件を登録しました。"
        case .restore:
            section = .home
            managementNotice = "復元しました。復元直前の状態も保存しています。"
        }
    }
}

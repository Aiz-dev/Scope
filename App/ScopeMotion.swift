import SwiftUI
#if os(iOS)
import UIKit
#endif

// Time only the visible response. Writes, validation and editing remain synchronous
// with the original action. No work depends on an animation completing.
enum ScopeMotion {
    enum Phase: CaseIterable {
        case press, row, detail, disclosure, screen, progress
        var seconds: Double {
            switch self {
            case .press: return 0.13
            case .row: return 0.20
            case .detail: return 0.21
            case .disclosure: return 0.23
            case .screen: return 0.24
            case .progress: return 0.26
            }
        }

        var curve: Animation {
            switch self {
            case .press: return .easeOut(duration: seconds)
            case .progress: return .timingCurve(0.22, 0.72, 0.26, 1, duration: seconds)
            default: return .timingCurve(0.22, 0.55, 0.24, 1, duration: seconds)
            }
        }

        func animation(reduced: Bool) -> Animation? { reduced ? nil : curve }
    }
    static let screen = Phase.screen.curve
    static let detail = Phase.detail.curve
    static let press = Phase.press.curve
    static let disclosure = Phase.disclosure.curve
    static let progress = Phase.progress.curve
    static let row = Phase.row.curve

    @MainActor static func feedback() {
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    static func pressScale(pressed: Bool, enabled: Bool, reduced: Bool) -> CGFloat {
        pressed && enabled && !reduced ? 0.982 : 1
    }
    static func panel(reduced: Bool, distance: CGFloat = 7) -> AnyTransition {
        guard !reduced else { return .identity }
        return .asymmetric(
            insertion: .offset(y: distance).combined(with: .opacity).animation(screen),
            removal: .opacity.animation(press)
        )
    }
    static func item(reduced: Bool) -> AnyTransition {
        reduced ? .identity : .asymmetric(
            insertion: .offset(y: 4).combined(with: .opacity),
            removal: .opacity
        )
    }
}

/// Plain foregrounds, all native Button keyboard / pointer semantics.
struct ScopePressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? (configuration.isPressed ? 0.74 : 1) : 0.58)
            .scaleEffect(ScopeMotion.pressScale(pressed: configuration.isPressed, enabled: enabled, reduced: reduced))
            .animation(ScopeMotion.Phase.press.animation(reduced: reduced), value: configuration.isPressed)
    }
}

private struct NumberResponse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let value: Int
    private var transition: ContentTransition {
        if reduced { return .identity }
        if #available(iOS 17, macOS 14, *) { return .numericText(value: Double(value)) }
        return .opacity
    }
    func body(content: Content) -> some View {
        content.monospacedDigit().contentTransition(transition)
            .animation(ScopeMotion.Phase.progress.animation(reduced: reduced), value: value)
    }
}

extension View {
    func scopeNumber(_ value: Int) -> some View { modifier(NumberResponse(value: value)) }
}

/// Animate a fraction of the current track, never an old window's pixel width.
struct ScopeFill: Shape {
    var fraction: CGFloat
    var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let width = rect.width * min(1, max(0, fraction))
        guard width > 0, rect.height > 0 else { return Path() }
        let box = CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height)
        return Path(roundedRect: box, cornerRadius: min(width, rect.height) / 2)
    }
}

struct ScopeProgressBar: View {
    let done: Int
    let total: Int
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduced
    nonisolated static func ratio(_ done: Int, _ total: Int) -> CGFloat {
        total > 0 ? CGFloat(min(total, max(0, done))) / CGFloat(total) : 0
    }
    var body: some View {
        let amount = Self.ratio(done, total)
        Capsule().fill(DevStyle.track)
            .overlay {
                ScopeFill(fraction: amount).fill(color)
                    .animation(ScopeMotion.Phase.progress.animation(reduced: reduced), value: amount)
            }
            .accessibilityHidden(true)
    }
}

/// A dismissal is not proof of a save. Only present a matching receipt, on return.
/// The previous expiry must never clear a newer receipt.
struct ScopeReceipts {
    enum Kind: Equatable { case memo, report }
    struct Receipt: Identifiable, Equatable {
        let id = UUID()
        let kind: Kind
        var message: String { kind == .memo ? "メモを保存しました" : "報告を登録しました" }
        var compact: String { kind == .memo ? "メモ保存済み" : "報告登録済み" }
    }
    private var pending: Kind?
    private(set) var visible: Receipt?
    mutating func begin() { visible = nil }
    mutating func didSave(_ kind: Kind) { pending = kind }
    mutating func didDismiss(_ kind: Kind) {
        guard pending == kind else { return }
        pending = nil
        visible = Receipt(kind: kind)
    }
    mutating func expire(_ id: UUID) {
        if visible?.id == id { visible = nil }
    }
}

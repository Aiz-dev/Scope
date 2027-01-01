import SwiftUI

/// The host owns the only scroll view. Lay out all the blocks at their final
/// width, so travel through a long log never depends on estimated row heights.
struct LogMarkdownView: View {
    let source: String
    private struct Source: Equatable {
        let text: String
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.text.utf8.elementsEqual(rhs.text.utf8) }
    }
    private struct Document {
        let source: Source
        let blocks: [LogMarkdown.Block]
    }

    @State private var document: Document?
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var indentUnit: CGFloat = 8
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17

    var body: some View {
        let input = Source(text: source)
        VStack(alignment: .leading, spacing: 0) {
            if let document, document.source == input {
                let blocks = document.blocks
                ForEach(blocks.indices, id: \.self) { index in
                    blockView(blocks[index])
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, spacing(before: index, in: blocks))
                }
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Markdownを整形中")
            }
        }
        .frame(maxWidth: 760, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.system(size: bodySize, weight: .light))
        .lineLimit(nil)
        .lineSpacing(5)
        .foregroundStyle(DevStyle.ink)
        .tint(DevStyle.accent)
        .textSelection(.enabled)
        .task(id: input) {
            guard document?.source != input else { return }
            let blocks = await withTaskGroup(of: [LogMarkdown.Block].self) { group in
                group.addTask { LogMarkdown.parse(input.text) }
                return await group.next() ?? []
            }
            guard !Task.isCancelled else { return }
            document = Document(source: input, blocks: blocks)
        }
    }

    private func spacing(before index: Int, in blocks: [LogMarkdown.Block]) -> CGFloat {
        guard index > 0 else { return 0 }
        if case .heading = blocks[index] { return 24 }
        if case .heading = blocks[index - 1] { return 9 }
        if case .item = blocks[index], case .item = blocks[index - 1] { return 6 }
        return 14
    }

    // Carry the meaning of emphasis and inline code with colour and
    // underlining. Never change the Markdown source, link targets or parser.
    private func inline(_ text: AttributedString) -> Text {
        var result = text
        for run in text.runs {
            guard var intent = run.inlinePresentationIntent else { continue }
            if intent.contains(.stronglyEmphasized) || intent.contains(.emphasized) {
                result[run.range].foregroundColor = DevStyle.accent
                if intent.contains(.stronglyEmphasized) { result[run.range].underlineStyle = .single }
            }
            if intent.contains(.code) {
                result[run.range].foregroundColor = DevStyle.accent
                result[run.range].backgroundColor = DevStyle.panel
            }
            intent.subtract([.stronglyEmphasized, .emphasized, .code])
            result[run.range].inlinePresentationIntent = intent.isEmpty ? nil : intent
        }
        return Text(result)
    }

    @ViewBuilder private func blockView(_ block: LogMarkdown.Block) -> some View {
        switch block {
        case let .heading(level, text):
            inline(text)
                .font(.system(size: bodySize * (level == 1 ? 1.42 : level == 2 ? 1.22 : 1.07), weight: .light))
                .foregroundStyle(level > 2 ? DevStyle.accent : DevStyle.ink)
                .textSelection(.disabled)
                .accessibilityAddTraits(.isHeader)
        case let .paragraph(text):
            inline(text)
        case let .quote(text):
            inline(text)
                .foregroundStyle(DevStyle.accent)
                .padding(.leading, 13)
                .overlay(alignment: .leading) { Rectangle().fill(DevStyle.bar).frame(width: 2) }
        case .rule:
            Divider()
        case let .item(indent, marker, text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                markerView(marker)
                    .foregroundStyle(DevStyle.accent)
                    .frame(minWidth: 15, alignment: .center)
                inline(text)
            }
            .padding(.leading, min(44, CGFloat(indent) * indentUnit))
        case let .code(language, text):
            VStack(alignment: .leading, spacing: 6) {
                if let language {
                    Text(verbatim: language)
                        .font(.caption.weight(.light))
                        .foregroundStyle(DevStyle.accent)
                }
                Text(verbatim: text)
                    .font(.system(size: bodySize * 0.93, weight: .light))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(DevStyle.side, in: RoundedRectangle(cornerRadius: 6))
        case let .table(alignments, rows):
            table(alignments: alignments, rows: rows)
        }
    }

    @ViewBuilder private func markerView(_ marker: LogMarkdown.Marker) -> some View {
        switch marker {
        case .bullet:
            Text("•").accessibilityHidden(true)
        case let .number(number):
            Text(verbatim: number).monospacedDigit()
        case let .check(done):
            Image(systemName: done ? "checkmark.square" : "square")
                .accessibilityLabel(done ? "完了" : "未完了")
        }
    }

    @ViewBuilder private func table(alignments: [LogMarkdown.Column], rows: [[AttributedString]]) -> some View {
        if LogMarkdown.stackedTable(columns: alignments.count, width: Double(width), fontSize: Double(bodySize)) {
            VStack(alignment: .leading, spacing: 10) {
                if rows.count == 1 {
                    ForEach(alignments.indices, id: \.self) { column in
                        inline(rows[0][column]).textSelection(.disabled)
                            .foregroundStyle(DevStyle.accent).accessibilityAddTraits(.isHeader)
                    }
                }
                ForEach(1..<rows.count, id: \.self) { row in
                    if row > 1 { Divider().padding(.vertical, 3) }
                    ForEach(alignments.indices, id: \.self) { column in
                        let vertical = width < bodySize * 14
                        let layout = vertical ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                        layout {
                            inline(rows[0][column])
                                .font(.subheadline.weight(.light))
                                .foregroundStyle(DevStyle.accent)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: vertical ? nil : min(width * 0.26, bodySize * 5), alignment: .leading)
                                .accessibilityAddTraits(.isHeader)
                            inline(rows[row][column])
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(rows.indices, id: \.self) { row in
                    if row > 0 { Divider().opacity(row == 1 ? 1 : 0.55) }
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        ForEach(alignments.indices, id: \.self) { column in
                            let alignment = alignments[column]
                            inline(rows[row][column])
                                .textSelection(.disabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: alignment == .center ? .center :
                                        alignment == .trailing ? .trailing : .leading)
                                .accessibilityAddTraits(row == 0 ? .isHeader : [])
                        }
                    }
                    .foregroundStyle(row == 0 ? DevStyle.accent : DevStyle.ink)
                }
            }
            .font(.system(size: bodySize * 0.95, weight: .light))
        }
    }
}

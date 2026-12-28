import SwiftUI

/// Placed inside the log's vertical scroll view, only while reading or previewing.
struct LogMarkdownView: View {
    let source: String
    @State private var renderedSource: String?
    @State private var blocks: [LogMarkdown.Block] = []
    @ScaledMetric(relativeTo: .body) private var indentUnit: CGFloat = 8
    #if os(macOS)
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 16
    #else
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17
    #endif

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if renderedSource == source {
                ForEach(blocks.indices, id: \.self) { index in
                    blockView(blocks[index])
                        .padding(.top, spacing(before: index))
                }
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Markdownを整形中")
            }
        }
        .frame(maxWidth: 760, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.system(size: bodySize, weight: .regular))
        .lineLimit(nil)
        .lineSpacing(4)
        .foregroundStyle(DevStyle.ink)
        .tint(DevStyle.accent)
        .textSelection(.enabled)
        .task(id: source) {
            guard renderedSource != source else { return }
            let parsed = await withTaskGroup(of: [LogMarkdown.Block].self) { group in
                group.addTask { [source] in LogMarkdown.parse(source) }
                return await group.next() ?? []
            }
            guard !Task.isCancelled else { return }
            blocks = parsed
            renderedSource = source
        }
    }

    private func spacing(before index: Int) -> CGFloat {
        guard index > 0 else { return 0 }
        if case .heading = blocks[index] { return 20 }
        if case .heading = blocks[index - 1] { return 8 }
        if case .item = blocks[index], case .item = blocks[index - 1] { return 5 }
        return 13
    }

    @ViewBuilder private func blockView(_ block: LogMarkdown.Block) -> some View {
        switch block {
        case let .heading(level, text):
            Text(text)
                .font(.system(size: bodySize * (level == 1 ? 1.45 : level == 2 ? 1.23 : 1.05),
                              weight: level > 2 ? .regular : .light))
                .foregroundStyle(level > 2 ? DevStyle.accent : DevStyle.ink)
                .textSelection(.disabled)
                .accessibilityAddTraits(.isHeader)
        case let .paragraph(text):
            Text(text)
        case let .quote(text):
            Text(text)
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
                Text(text)
            }
            .padding(.leading, min(60, CGFloat(indent) * indentUnit))
        case let .code(language, text):
            VStack(alignment: .leading, spacing: 6) {
                if let language {
                    Text(verbatim: language)
                        .font(.caption.monospaced())
                        .foregroundStyle(DevStyle.accent)
                        .padding(.horizontal, 12)
                }
                ScrollView(.horizontal) {
                    Text(verbatim: text)
                        .font(.system(size: bodySize * 0.9, design: .monospaced))
                        .lineSpacing(3)
                        .fixedSize()
                        .padding(.horizontal, 12)
                }
                .accessibilityHint("長いコードは横にスクロールできます")
            }
            .padding(.vertical, 10)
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

    private func table(alignments: [LogMarkdown.Column], rows: [[AttributedString]]) -> some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 7) {
                ForEach(rows.indices, id: \.self) { row in
                    GridRow {
                        ForEach(alignments.indices, id: \.self) { column in
                            let alignment = alignments[column]
                            Text(rows[row][column])
                                .textSelection(.disabled)
                                .gridColumnAlignment(alignment == .center ? .center : alignment == .trailing ? .trailing : .leading)
                                .accessibilityAddTraits(row == 0 ? .isHeader : [])
                        }
                    }
                    .foregroundStyle(row == 0 ? DevStyle.accent : DevStyle.ink)
                    if row < rows.count - 1 {
                        Divider().gridCellUnsizedAxes(.horizontal).opacity(row == 0 ? 1 : 0.55)
                    }
                }
            }
            .font(.system(size: bodySize * 0.92))
            .padding(.vertical, 6)
        }
        .accessibilityHint("幅の広い表は横にスクロールできます")
    }
}

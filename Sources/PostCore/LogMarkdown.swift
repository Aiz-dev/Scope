import Foundation

enum LogMarkdown {
    enum Marker: Equatable, Sendable {
        case bullet, number(String), check(Bool)
    }

    enum Column: Equatable, Sendable {
        case leading, center, trailing
    }

    enum Block: Equatable, Sendable {
        case heading(level: Int, AttributedString)
        case paragraph(AttributedString)
        case item(indent: Int, Marker, AttributedString)
        case quote(AttributedString)
        case rule
        case code(language: String?, text: String)
        case table(alignments: [Column], rows: [[AttributedString]])
    }

    // Each column needs room for a short label plus the inter-column gap.
    // If this would squeeze the text, repeat the header alongside each value.
    static func stackedTable(columns: Int, width: Double, fontSize: Double) -> Bool {
        columns > 1 && width < Double(columns) * (fontSize * 8 + 16)
    }

    // Inspect raw lines only until a heading is found. Do not build the
    // document tree (or mistake an example in a fenced block for a heading).
    static func firstTitle(_ source: String) -> String {
        var remaining = source[...]
        if remaining.first == "\u{feff}" { remaining = remaining.dropFirst() }
        var fence: Substring?
        var fallback = ""
        var codeFallback = ""
        while !remaining.isEmpty {
            let raw = remaining.prefix { !$0.isNewline }
            remaining = remaining[raw.endIndex...].dropFirst()
            let line = raw.drop(while: \.isWhitespace)
            guard let first = line.first else { continue }
            if let opening = fence {
                if closesFence(line, opening: opening) {
                    fence = nil
                } else if codeFallback.isEmpty {
                    codeFallback = String(line.prefix(64))
                }
                continue
            }
            let run = line.prefix { $0 == first }
            let rest = line[run.endIndex...]
            if opensFence(run, rest: rest) {
                fence = run
            } else if first == "#", run.count <= 6, rest.isEmpty {
                continue
            } else if isHeading(run, rest: rest) {
                let title = shortLine(rest, heading: true)
                if !title.isEmpty { return title }
            } else if fallback.isEmpty && !isRule(run, rest: rest) {
                fallback = shortLine(line, heading: false)
            }
        }
        return fallback.isEmpty ? codeFallback : fallback
    }

    private static func shortLine(_ raw: Substring, heading: Bool) -> String {
        var line = raw.drop(while: \.isWhitespace).prefix(512)
        if heading {
            while line.last?.isWhitespace == true { line = line.dropLast() }
            var stripped = line
            while stripped.last == "#" { stripped = stripped.dropLast() }
            if stripped.isEmpty || stripped.last?.isWhitespace == true { line = stripped }
        }
        let plain = String(inline(String(line)).characters).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(plain.prefix(64))
    }

    private static func isRule(_ run: Substring, rest: Substring) -> Bool {
        guard let first = run.first else { return false }
        return "-*_".contains(first) && run.count >= 3 && rest.allSatisfy(\.isWhitespace)
    }

    private static func isHeading(_ run: Substring, rest: Substring) -> Bool {
        guard run.first == "#", run.count <= 6, let next = rest.first else { return false }
        return next.isWhitespace || !next.isASCII
    }

    private static func opensFence(_ run: Substring, rest: Substring) -> Bool {
        (run.first == "`" || run.first == "~") && run.count >= 3 &&
            (run.first != "`" || !rest.contains("`"))
    }

    private static func closesFence(_ line: Substring, opening: Substring) -> Bool {
        line.starts(with: opening) && line.drop(while: { $0 == opening.first }).allSatisfy(\.isWhitespace)
    }

    // Display only. Editing, copying and persistence always use the original source.
    static func parse(_ source: String) -> [Block] {
        // A byte-order mark belongs to the file, never to a Markdown fence.
        let content = source.first == "\u{feff}" ? source.dropFirst() : source[...]
        let lines = content.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        var blocks: [Block] = []
        var paragraph: [Substring] = []
        func endParagraph() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(inline(paragraph.joined(separator: "\n"))))
                paragraph.removeAll(keepingCapacity: true)
            }
        }

        var index = 0
        while index < lines.count {
            if Task.isCancelled { return [] }
            let raw = lines[index]
            let line = raw.drop(while: \.isWhitespace)
            index += 1
            guard let first = line.first else {
                endParagraph()
                continue
            }
            let run = line.prefix(while: { $0 == first })
            let rest = line.dropFirst(run.count)
            if opensFence(run, rest: rest) {
                endParagraph()
                let language = rest.split(whereSeparator: \.isWhitespace).first.map(String.init)
                let start = index
                while index < lines.count {
                    let closing = lines[index].drop(while: \.isWhitespace)
                    if closesFence(closing, opening: run) { break }
                    index += 1
                }
                blocks.append(.code(language: language, text: lines[start..<index].joined(separator: "\n")))
                if index < lines.count { index += 1 }
            } else if isHeading(run, rest: rest) {
                endParagraph()
                blocks.append(.heading(level: run.count, inline(String(rest.drop(while: \.isWhitespace)))))
            } else if first == ">" {
                endParagraph()
                var quote = [rest.drop(while: \.isWhitespace)]
                while index < lines.count {
                    let following = lines[index].drop(while: \.isWhitespace)
                    guard following.first == ">" else { break }
                    quote.append(following.dropFirst().drop(while: \.isWhitespace))
                    index += 1
                }
                blocks.append(.quote(inline(quote.joined(separator: "\n"))))
            } else if isRule(run, rest: rest) {
                endParagraph()
                blocks.append(.rule)
            } else if let (marker, content) = listItem(line) {
                endParagraph()
                let indent = raw[..<line.startIndex].reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
                blocks.append(.item(indent: indent, marker, inline(String(content))))
            } else if index < lines.count, line.contains("|"), let columns = tableColumns(lines[index]),
                      cells(line).count == columns.count {
                endParagraph()
                var rows = [cells(line).map(inline)]
                index += 1
                while index < lines.count, lines[index].contains("|") {
                    let row = cells(lines[index])
                    guard row.count == columns.count else { break }
                    rows.append(row.map(inline))
                    index += 1
                }
                blocks.append(.table(alignments: columns, rows: rows))
            } else {
                paragraph.append(raw)
            }
        }
        endParagraph()
        return blocks
    }

    private static func listItem(_ line: Substring) -> (Marker, Substring)? {
        guard let first = line.first else { return nil }
        var marker = Marker.bullet
        var rest = line.dropFirst()
        if !"-+*".contains(first) {
            let digits = line.prefix(while: { $0.isASCII && $0.isNumber })
            guard !digits.isEmpty, digits.count <= 9, let separator = line.dropFirst(digits.count).first,
                  separator == "." || separator == ")" else { return nil }
            marker = .number(String(digits) + String(separator))
            rest = line.dropFirst(digits.count + 1)
        }
        guard rest.first?.isWhitespace == true else { return nil }
        rest = rest.drop(while: \.isWhitespace)
        let prefix = rest.prefix(3)
        if (prefix == "[ ]" || prefix == "[x]" || prefix == "[X]"),
           rest.dropFirst(3).first?.isWhitespace != false {
            marker = .check(prefix != "[ ]")
            rest = rest.dropFirst(3).drop(while: \.isWhitespace)
        }
        return (marker, rest)
    }

    private static func cells(_ line: Substring) -> [String] {
        var fields: [String] = []
        var field = ""
        var escaped = false
        var inCode = false
        for character in line {
            if character == "|" && !escaped && !inCode {
                fields.append(field.trimmingCharacters(in: .whitespaces))
                field = ""
            } else {
                if character == "`" && !escaped { inCode.toggle() }
                field.append(character)
            }
            escaped = character == "\\" && !escaped
        }
        fields.append(field.trimmingCharacters(in: .whitespaces))
        if fields.first == "" { fields.removeFirst() }
        if fields.last == "" { fields.removeLast() }
        return fields
    }

    private static func tableColumns(_ line: Substring) -> [Column]? {
        guard line.contains("|") else { return nil }
        var columns: [Column] = []
        for cell in cells(line) {
            let leading = cell.first == ":"
            let trailing = cell.last == ":"
            let rule = cell.dropFirst(leading ? 1 : 0).dropLast(trailing ? 1 : 0)
            guard !rule.isEmpty, rule.allSatisfy({ $0 == "-" }) else { return nil }
            columns.append(trailing ? (leading ? .center : .trailing) : .leading)
        }
        return columns.isEmpty ? nil : columns
    }

    private static func inline(_ source: String) -> AttributedString {
        guard source.contains(where: { "*_`[<~\\&".contains($0) }),
              var text = try? AttributedString(markdown: source, options: .init(
                  interpretedSyntax: .inlineOnlyPreservingWhitespace
              )) else { return AttributedString(source) }

        // No attachments, HTML interpretation, local files or custom URL schemes.
        text.imageURL = nil
        for run in text.runs {
            if run.inlinePresentationIntent?.contains(.inlineHTML) == true {
                text[run.range].inlinePresentationIntent = nil
            }
            if let url = run.link, !["https", "http"].contains(url.scheme?.lowercased() ?? "") || url.host?.isEmpty != false {
                text[run.range].link = nil
            }
        }
        return text
    }
}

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

    // Display only. Editing, copying and persistence always use the original source.
    static func parse(_ source: String) -> [Block] {
        let lines = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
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
            if (first == "`" || first == "~"), run.count >= 3, first != "`" || !rest.contains("`") {
                endParagraph()
                let language = rest.split(whereSeparator: \.isWhitespace).first.map(String.init)
                let start = index
                while index < lines.count {
                    let closing = lines[index].drop(while: \.isWhitespace)
                    if closing.starts(with: run), closing.drop(while: { $0 == first }).allSatisfy(\.isWhitespace) { break }
                    index += 1
                }
                blocks.append(.code(language: language, text: lines[start..<index].joined(separator: "\n")))
                if index < lines.count { index += 1 }
            } else if first == "#", run.count <= 6, let next = rest.first, next.isWhitespace || !next.isASCII {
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
            } else if "-*_".contains(first), run.count >= 3, rest.allSatisfy(\.isWhitespace) {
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

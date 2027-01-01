import Foundation

// String equality folds canonically equivalent spellings. Log source and the
// JSON digests used for sync must agree even for a combining mark or a CRLF.
private func identical(_ left: String?, _ right: String?) -> Bool {
    switch (left,right) {
    case (nil,nil): return true
    case let (a?, b?): return a.utf8.elementsEqual(b.utf8)
    default: return false
    }
}

extension DayLog {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.text.utf8.elementsEqual(rhs.text.utf8) && lhs.refs.utf8.elementsEqual(rhs.refs.utf8) &&
        identical(lhs.next, rhs.next) && identical(lhs.goal, rhs.goal) &&
        lhs.template == rhs.template && lhs.tagged == rhs.tagged && lhs.ancestors == rhs.ancestors
    }

    // An existing tagged entry can become empty momentarily during a
    // select-all replacement. Only explicit removal takes its UUID out of
    // the edit buffer. Unfilled new rows never cross the v1 wire boundary.
    func preservingEntries(from original: DayLog) -> DayLog {
        var snapshot = self
        snapshot.items = items.compactMap { item in
            if !item.preview.isEmpty { return item }
            return original.items.first { $0.id == item.id && !$0.preview.isEmpty }
        }
        return snapshot
    }

    mutating func startProjectLog(_ name: String, original: DayLog) -> UUID? {
        if let empty = items.first(where: { candidate in
            candidate.tag == name && candidate.preview.isEmpty &&
                !original.items.contains(where: { $0.id == candidate.id })
        }) { return empty.id }
        return addJournalItem(tag:name, movingSummary:false)
    }

    // The v1 format allows a single untagged body and named entries per day.
    // Never turn a saved summary into a new entry behind the user's back.
    mutating func addJournalItem(tag: String, movingSummary: Bool) -> UUID? {
        let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var item = LogItem(tag: name)
        if movingSummary {
            item.text = text
            item.next = next ?? ""
            text = ""
            next = nil
        }
        items.append(item)
        return item.id
    }
}

extension LogItem {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.importedStepID == rhs.importedStepID && lhs.tag.utf8.elementsEqual(rhs.tag.utf8)
            && lhs.text.utf8.elementsEqual(rhs.text.utf8) && lhs.next.utf8.elementsEqual(rhs.next.utf8)
    }
}

extension LogHit {
    // Search includes goals and references. Export only the selected source.
    func source(in days: [String: DayLog]) -> String? {
        guard let day = days[date] else { return nil }
        guard let itemID else { return day.hasSummary ? day.text : nil }
        return day.items.first { $0.id == itemID }?.text
    }
}

enum LogJournal {
    static func reopened(saved: DayLog?, draft: DayDraft?) throws -> DayDraft {
        if let draft, draft.value.hasContent, draft.value != saved { return draft }
        return DayDraft(saved ?? DayLog(), base: try saved?.digest())
    }

    static func title(_ source: String) -> String {
        LogMarkdown.firstTitle(source)
    }

    // Two-line excerpt retained for callers outside the journal list.
    static func excerpt(_ source: String) -> String {
        let lines = source.prefix(240).split(whereSeparator: \.isNewline)
        return lines.lazy.compactMap { line -> String? in
            var text = line.drop(while: \.isWhitespace)
            let hashes = text.prefix(while: { $0 == "#" }).count
            if (1...6).contains(hashes), let first = text.dropFirst(hashes).first,
               first.isWhitespace || !first.isASCII {
                text = text.dropFirst(hashes).drop(while: \.isWhitespace)
            }
            return text.isEmpty ? nil : String(text)
        }.prefix(2).joined(separator: "\n")
    }

    static func rows(_ days: [String: DayLog], library: ProjectLibrary) -> [LogHit] {
        LogHit.search(days, library: library)
    }
}

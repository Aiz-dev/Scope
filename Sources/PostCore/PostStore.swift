import Foundation
import CryptoKit

public enum PostKind: String, Codable { case draft, question, note }
public enum SyncState: String, Codable { case localOnly, imported, delivered }
public enum AnswerState: Codable, Equatable {
    case idle, requested, failed
    case answered(String)
}

struct AnswerNotes: Codable, Equatable {
    let conclusion: String
    let reason: String
    let example: String
    let fileName: String
    let digest: String
    let firstLine: Int
    let lastLine: Int
    let linesRead: Int

    func matches(_ data: Data) -> Bool {
        digest == Self.hash(data)
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

enum MemoCategory: String, CaseIterable, Codable { case question = "質問", idea = "アイデア", issue = "不具合", insight = "気づき" }

public struct MemoFields: Codable, Equatable {
    var project: String?
    var reference: String?
    var line: Int?
    var code: String?
    var category: MemoCategory?
    var customCategory: String?
    var sourceURL: URL?
    var attachmentName: String?
    var created = Date()
    var title: String? = nil
    var pinned: Bool?

    /// Treat source links as web URLs, never as local paths or URL schemes that launch other apps.
    static func validatedSourceURL(_ input: String) -> URL? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil else { return nil }
        return components.url
    }
}

/// Reads code source from a Colab/Jupyter notebook without executing cells or importing outputs.
enum NotebookCodeImport {
    enum ImportError: Error, Equatable {
        case invalidNotebook, noCode, tooLarge
    }

    static let maximumNotebookBytes = 8 * 1024 * 1024
    static let maximumCodeBytes = 128 * 1024

    private struct Notebook: Decodable {
        let cells: [Cell]
    }

    private struct Cell: Decodable {
        let code: String?

        private enum CodingKeys: String, CodingKey { case cellType = "cell_type", source }

        init(from decoder: Decoder) throws {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            guard try fields.decode(String.self, forKey: .cellType) == "code" else {
                code = nil
                return
            }
            if let source = try? fields.decode(String.self, forKey: .source) {
                code = source
            } else {
                // Notebook arrays preserve their own newlines; adding a newline per fragment breaks code.
                code = try fields.decode([String].self, forKey: .source).joined()
            }
        }
    }

    static func code(from data: Data) throws -> String {
        guard data.count <= maximumNotebookBytes else { throw ImportError.tooLarge }
        guard let notebook = try? JSONDecoder().decode(Notebook.self, from: data) else {
            throw ImportError.invalidNotebook
        }
        var pieces: [String] = []
        var bytes = 0
        for cell in notebook.cells {
            guard let source = cell.code,
                  !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            bytes += source.utf8.count + (pieces.isEmpty ? 0 : 2)
            guard bytes <= maximumCodeBytes else { throw ImportError.tooLarge }
            pieces.append(source)
        }
        guard !pieces.isEmpty else { throw ImportError.noCode }
        return pieces.joined(separator: "\n\n")
    }
}

public struct Post: Codable, Identifiable, Equatable {
    public let id: UUID
    public fileprivate(set) var kind: PostKind
    public fileprivate(set) var text: String
    var memo: MemoFields?
    var attachmentID: UUID?
    var readAt: Date?
    var parentID: UUID?
    var notes: AnswerNotes?
    var localSourcePath: String?
    var sourceMemoID: UUID? = nil
    var memoHistory: [UUID]? = nil
    var deletedLocally: Bool? = nil
    var trashPayload: Data?
    public fileprivate(set) var sync: SyncState
    public fileprivate(set) var answer: AnswerState
}

/// Data that may travel between paired devices. Never includes attachments,
/// machine-only paths from answers, delivery state or the question queue.
struct SharedMemo: Codable, Equatable {
    let id: UUID
    let text: String
    var fields: MemoFields?
    var history: [UUID]? = nil

    var revision: UUID? { history?.last }
    func follows(_ other: UUID?) -> Bool {
        guard let other else { return revision != nil }
        return history?.dropLast().contains(other) == true
    }
}

struct MemoStamp: Codable {
    let id: UUID
    let revision: UUID?
}

public enum StoreError: Error { case unknownPost, invalidTransition, conflictingID }

/// One owner per file. The containing directory must already exist.
public actor PostStore {
    var dayURL: URL { file.deletingLastPathComponent().appendingPathComponent("scope-days-v1.json") }
    private let file: URL
    public private(set) var posts: [Post]
    private var localDeletions: [UUID: Post]

    nonisolated let projectKey: String?
    nonisolated var managementFile: URL {
        file.deletingLastPathComponent().appendingPathComponent("scope-dev-v1.json")
    }
    public init(file: URL, projectKey: String? = nil) throws {
        self.projectKey = projectKey
        self.file = file
        do {
            let saved = try JSONDecoder().decode([Post].self, from: Data(contentsOf: file))
            posts = saved.filter { $0.deletedLocally != true }
            localDeletions = Dictionary(saved.filter { $0.deletedLocally == true }.map { ($0.id, $0) },
                                        uniquingKeysWith: { first, _ in first })
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            posts = []
            localDeletions = [:]
        }
    }

    private func save(_ updated: [Post], deleting deletion: Post? = nil, restoring id: UUID? = nil) throws {
        var nextDeletions = localDeletions
        if let id { nextDeletions[id] = nil }
        if let deletion { nextDeletions[deletion.id] = deletion }
        try JSONEncoder().encode(updated + Array(nextDeletions.values)).write(to: file, options: .atomic)
        posts = updated
        localDeletions = nextDeletions
    }

    func deleteMemo(id: UUID, expected: UUID?) throws {
        if localDeletions[id] != nil { return }
        let i = try index(of: id)
        guard posts[i].kind == .note, posts[i].parentID == nil else { throw StoreError.invalidTransition }
        guard posts[i].memoHistory?.last == expected else { throw StoreError.conflictingID }
        var updated = posts
        let payload = try JSONEncoder().encode(updated.remove(at: i))
        // Keep the local deletion marker and its restorable snapshot in one atomic write.
        var marker = Post(id: id, kind: .note, text: "", deletedLocally: true, sync: .localOnly, answer: .idle)
        marker.trashPayload = payload
        try save(updated, deleting: marker)
    }

    var trash: [Post] {
        localDeletions.values.compactMap { marker -> Post? in
            guard let data = marker.trashPayload,
                  let value = try? JSONDecoder().decode(Post.self, from: data),
                  value.id == marker.id, value.kind == .note, value.deletedLocally != true else { return nil }
            return value
        }.sorted { ($0.memo?.created ?? .distantPast) > ($1.memo?.created ?? .distantPast) }
    }

    func restore(_ id: UUID) throws {
        guard let post = trash.first(where: { $0.id == id }), !posts.contains(where: { $0.id == id }) else {
            throw StoreError.unknownPost
        }
        try save(posts + [post], restoring: id)
    }

    func duplicate(_ id: UUID) throws -> UUID {
        let source = posts[try index(of: id)]
        guard source.kind == .note, source.parentID == nil else { throw StoreError.invalidTransition }
        var fields = source.memo ?? MemoFields()
        fields.created = Date()
        fields.title = (fields.title ?? String(source.text.prefix(36))) + " のコピー"
        fields.pinned = nil
        let copy = UUID()
        try saveMemo(id: copy, body: source.text, fields: fields, attachmentID: source.attachmentID)
        return copy
    }

    @discardableResult
    public func create(_ kind: PostKind, text: String, requestingAnswer: Bool = false, parentID: UUID? = nil) throws -> UUID {
        guard !requestingAnswer || kind == .question else { throw StoreError.invalidTransition }
        if let parentID {
            guard kind == .question, let root = posts.first(where: { $0.id == parentID }),
                  root.parentID == nil, case .answered = root.answer else { throw StoreError.invalidTransition }
        }
        let post = Post(id: UUID(), kind: kind, text: text, parentID: parentID, sync: .localOnly, answer: requestingAnswer ? .requested : .idle)
        try save(posts + [post])
        return post.id
    }

    func saveMemo(id: UUID, body: String, fields: MemoFields, attachmentID: UUID?) throws {
        guard localDeletions[id] == nil else { throw StoreError.conflictingID }
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StoreError.invalidTransition }
        var updated = posts
        if let i = updated.firstIndex(where: { $0.id == id }) {
            if updated[i].kind == .note, updated[i].text == body, updated[i].memo == fields { return }
            guard updated[i].kind == .draft, updated[i].sync == .localOnly else { throw StoreError.conflictingID }
            updated[i].kind = .note
            updated[i].text = body
            updated[i].memo = fields
            updated[i].attachmentID = attachmentID
        } else {
            updated.append(Post(id: id, kind: .note, text: body, memo: fields, attachmentID: attachmentID, sync: .localOnly, answer: .idle))
        }
        try save(updated)
    }

    func editMemo(id: UUID, body: String, title: String?, fields edited: MemoFields? = nil, expected: UUID?) throws {
        let i = try index(of: id)
        guard posts[i].kind == .note, posts[i].parentID == nil,
              !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StoreError.invalidTransition }
        guard posts[i].memoHistory?.last == expected else { throw StoreError.conflictingID }
        let clean = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let newTitle = clean?.isEmpty == false ? clean : nil
        let original = posts[i].memo
        var fields = original ?? MemoFields()
        fields.title = newTitle
        if let edited {
            // Copy only editable properties. Local attachments and creation date are not part of an edit.
            if edited.line != original?.line, let line = edited.line, line < 1 {
                throw StoreError.invalidTransition
            }
            if edited.sourceURL != original?.sourceURL, let url = edited.sourceURL,
               (MemoFields.validatedSourceURL(url.absoluteString) == nil || url.scheme?.lowercased() != "https") {
                throw StoreError.invalidTransition
            }
            fields.pinned = edited.pinned
            fields.category = edited.category
            fields.customCategory = edited.customCategory
            fields.project = edited.project
            fields.sourceURL = edited.sourceURL
            fields.reference = edited.reference
            fields.line = edited.line
            fields.code = edited.code
        }
        if posts[i].text == body, (original == fields || (original == nil && edited == nil && newTitle == nil)) { return }
        var updated = posts
        updated[i].memo = fields
        updated[i].text = body
        updated[i].memoHistory = Array(((updated[i].memoHistory ?? []) + [UUID()]).suffix(128))
        try save(updated)
    }

    func sharedMemos() -> [SharedMemo] {
        posts.compactMap { post in
            guard post.kind == .note, post.parentID == nil, post.answer == .idle else { return nil }
            var fields = post.memo
            fields?.attachmentName = nil
            return SharedMemo(id: post.id, text: post.text, fields: fields, history: post.memoHistory)
        }
    }

    @discardableResult
    func receiveSharedMemo(_ incoming: SharedMemo) throws -> Bool {
        guard localDeletions[incoming.id] == nil else { return false }
        guard !incoming.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw StoreError.invalidTransition
        }
        let history = incoming.history ?? []
        guard history.count <= 128, Set(history).count == history.count else { throw StoreError.invalidTransition }
        var fields = incoming.fields
        fields?.attachmentName = nil
        if let url = fields?.sourceURL {
            fields?.sourceURL = MemoFields.validatedSourceURL(url.absoluteString)
        }
        if let i = posts.firstIndex(where: { $0.id == incoming.id }) {
            let current = posts[i]
            guard current.kind == .note, current.parentID == nil else { throw StoreError.conflictingID }
            let tip = current.memoHistory?.last
            if tip == incoming.revision { return false }
            guard incoming.follows(tip) else {
                if let previous = incoming.revision, current.memoHistory?.contains(previous) == true { return false }
                if incoming.revision == nil { return false }
                throw StoreError.conflictingID
            }
            var updated = posts
            // Local attachments never leave the device or get erased by an edit.
            if let attachmentName = current.memo?.attachmentName { fields?.attachmentName = attachmentName }
            updated[i].text = incoming.text
            updated[i].memo = fields
            updated[i].memoHistory = incoming.history
            try save(updated)
            return true
        }
        let post = Post(id: incoming.id, kind: .note, text: incoming.text, memo: fields, memoHistory: incoming.history, sync: .localOnly, answer: .idle)
        try save(posts + [post])
        return true
    }

    func markRead(_ id: UUID) throws {
        var updated = posts
        var changed = false
        for i in updated.indices where (updated[i].id == id || updated[i].parentID == id) && updated[i].readAt == nil {
            if case .answered = updated[i].answer { updated[i].readAt = Date(); changed = true }
        }
        if changed { try save(updated) }
    }

    private func index(of id: UUID) throws -> Int {
        guard let i = posts.firstIndex(where: { $0.id == id }) else { throw StoreError.unknownPost }
        return i
    }

    public func requestAnswer(for id: UUID) throws {
        let i = try index(of: id)
        guard posts[i].kind != .draft else { throw StoreError.invalidTransition }
        if posts[i].kind == .note {
            // Keep synced memo identities stable. An explicit request is a separate post.
            if posts.contains(where: { $0.kind == .question && $0.sourceMemoID == id }) { return }
            let source = posts[i]
            let question = Post(id: UUID(), kind: .question, text: source.text, memo: source.memo,
                                sourceMemoID: id, sync: .localOnly, answer: .requested)
            try save(posts + [question])
            return
        }
        var updated = posts
        updated[i].kind = .question
        switch updated[i].answer {
        case .requested, .answered: return
        case .idle, .failed: updated[i].answer = .requested
        }
        try save(updated)
    }

    func pendingRequests() -> [Post] {
        posts.filter { $0.kind == .question && $0.answer == .requested && $0.sync == .localOnly }
    }

    func confirmReceipt(_ id: UUID) throws {
        let i = try index(of: id)
        guard posts[i].kind == .question, posts[i].answer == .requested,
              posts[i].sync != .imported else { throw StoreError.invalidTransition }
        guard posts[i].sync != .delivered else { return }
        var updated = posts
        updated[i].sync = .delivered
        try save(updated)
    }

    func saveAnswer(_ text: String, for id: UUID, on side: SyncState, notes: AnswerNotes? = nil, localSourcePath: String? = nil) throws {
        let i = try index(of: id)
        guard posts[i].kind == .question, posts[i].sync == side,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StoreError.invalidTransition }
        if posts[i].answer == .answered(text) { return }
        guard posts[i].answer == .requested else { throw StoreError.invalidTransition }
        var updated = posts
        updated[i].answer = .answered(text)
        updated[i].notes = notes
        updated[i].localSourcePath = side != .delivered ? localSourcePath : nil
        try save(updated)
    }

    /// A local input sample carries only the author's request, never a worker result.
    public func importSample(id: UUID, kind: PostKind, text: String, requested: Bool, parentID: UUID? = nil, memo: MemoFields? = nil) throws {
        if let parentID {
            guard id != parentID, let root = posts.first(where: { $0.id == parentID }),
                  root.sync == .imported, root.parentID == nil, case .answered = root.answer else { throw StoreError.invalidTransition }
        }
        guard kind == .question || !requested else { throw StoreError.invalidTransition }
        var updated = posts
        if let i = updated.firstIndex(where: { $0.id == id }) {
            guard updated[i].kind == kind, updated[i].text == text, updated[i].parentID == parentID, updated[i].sync == .imported else { throw StoreError.conflictingID }
            updated[i].sync = .imported
            if requested && updated[i].answer == .idle { updated[i].answer = .requested }
            guard updated != posts else { return }
        } else {
            updated.append(Post(id: id, kind: kind, text: text, memo: memo, parentID: parentID, sync: .imported,
                                answer: requested ? .requested : .idle))
        }
        try save(updated)
    }

    /// The synchronous local responder runs serially, without an actor suspension point.
    @discardableResult
    public func processNext(using respond: @Sendable (Post) throws -> String) throws -> UUID? {
        guard let i = posts.firstIndex(where: { $0.kind == .question && $0.answer == .requested })
        else { return nil }
        var updated = posts
        do {
            updated[i].answer = .answered(try respond(posts[i]))
        } catch {
            updated[i].answer = .failed
            try save(updated)
            throw error
        }
        try save(updated)
        return updated[i].id
    }
}

struct LogItem: Identifiable, Codable, Equatable {
    static let presets = ["Dev Path", "体系型開発学習", "Quiz-review", "Google Colab", "AI学習"]
    var id = UUID()
    var tag: String
    var importedStepID: UUID?
    var text = ""
    var next = ""

    var preview: String {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? next.trimmingCharacters(in: .whitespacesAndNewlines) : body
    }
}

struct DayLog: Codable, Equatable {
    var text = ""
    var refs = ""
    var next: String?
    var goal: String?
    var template: String?
    // Older files and drafts omit this key.
    var tagged: [LogItem]?
    var ancestors: [String]?
    func digest() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return Data(SHA256.hash(data: try encoder.encode(self))).base64EncodedString()
    }
    var items: [LogItem] {
        get { tagged ?? [] }
        set { tagged = newValue.isEmpty ? nil : newValue }
    }
    var hasSummary: Bool {
        [text, next ?? "", goal ?? "", refs].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    var hasContent: Bool { hasSummary || items.contains { !$0.preview.isEmpty } }
    var tags: [String] {
        items.reduce(into: []) { names, item in
            if !names.contains(item.tag) { names.append(item.tag) }
        }
    }
    var markdown: String {
        var sections = [String]()
        if let goal, !goal.isEmpty { sections.append("## ゴール\n" + goal) }
        if !text.isEmpty { sections.append(text) }
        if let next, !next.isEmpty { sections.append("## 次\n" + next) }
        if !refs.isEmpty { sections.append("## 関連メモ・コミット\n" + refs) }
        for tag in tags {
            let entries = items.filter { $0.tag == tag && !$0.preview.isEmpty }
            guard !entries.isEmpty else { continue }
            sections.append("## " + tag)
            for item in entries {
                if !item.text.isEmpty { sections.append(item.text) }
                if !item.next.isEmpty { sections.append("次の一手： " + item.next) }
            }
        }
        return sections.joined(separator: "\n\n")
    }
}


enum DayArchive {
    static let received = Notification.Name("Scope.savedDayReceived")

    @MainActor static func read(_ url: URL) throws -> [String:DayLog] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        return try JSONDecoder().decode([String:DayLog].self, from: Data(contentsOf: url))
    }

    // Serialize file changes with the editor. A stale snapshot cannot replace a newer day.
    @MainActor static func accept(_ day: DayLog, date: String, at url: URL) throws -> Bool {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        guard let parsed = format.date(from: date), format.string(from: parsed) == date,
              day.hasContent, Set(day.items.map(\.id)).count == day.items.count,
              day.items.allSatisfy({ !$0.tag.isEmpty && !$0.preview.isEmpty }) else { throw LANError.invalid }
        var days = try read(url)
        if let current = days[date] {
            if day == current { return false }
            let digest = try current.digest()
            guard day.ancestors?.contains(digest) == true else { throw StoreError.conflictingID }
        }
        days[date] = day
        try JSONEncoder().encode(days).write(to: url, options: .atomic)
        NotificationCenter.default.post(name: received, object: url)
        return true
    }
}

// Read-only projection. The day file and the memo wire format stay independent.
struct ProjectOverview: Identifiable {
    static var unassigned: Self { Self(id: "", name: "案件なし") }
    struct Entry: Identifiable {
        let date: String
        let item: LogItem
        var id: String { date + item.id.uuidString }
    }
    let id: String
    let name: String
    var plan: ProjectPlan?
    var hasRecords: Bool { !entries.isEmpty || !memos.isEmpty }
    var action: String? { plan?.next?.title ?? nextEntry?.item.next }
    var entries: [Entry] = []
    var memos: [Post] = []
    private var latestMemoDate = ""
    var date: String { max(entries.first?.date ?? "", latestMemoDate) }
    var nextEntry: Entry? {
        guard plan?.managementGeneration == nil, plan?.incarnation == nil else { return nil }
        return entries.first { !$0.item.next.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
    static func collect(posts: [Post], days: [String:DayLog], library: ProjectLibrary = ProjectLibrary()) -> [Self] {
        var projects: [String:Self] = [:]
        for plan in library.plans {
            projects[plan.id] = Self(id: plan.id, name: plan.name, plan: plan)
        }
        // DayLog has no item timestamps. On the same date the last appended item comes first.
        for date in days.keys.sorted(by: >) {
            for item in (days[date]?.items ?? []).reversed() where !item.preview.isEmpty {
                let id = library.resolve(item.tag)
                guard !id.isEmpty, library.includesHistory(id) else { continue }
                projects[id, default: Self(id: id, name: item.tag.trimmingCharacters(in: .whitespacesAndNewlines))]
                    .entries.append(Entry(date: date, item: item))
            }
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        let ordered = posts.filter { $0.kind == .note && $0.deletedLocally != true && $0.parentID == nil && $0.memo != nil }
            .sorted { ($0.memo?.created ?? .distantPast) > ($1.memo?.created ?? .distantPast) }
        for post in ordered {
            guard let meta = post.memo, let name = meta.project?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { continue }
            let id = library.resolve(name)
            guard library.includesHistory(id) else { continue }
            if projects[id]?.memos.isEmpty != false {
                projects[id, default: Self(id: id, name: name)].latestMemoDate = format.string(from: meta.created)
            }
            projects[id]?.memos.append(post)
        }
        return projects.values.sorted {
            let lp = $0.plan?.pinned == true, rp = $1.plan?.pinned == true
            if lp != rp { return lp }
            if $0.date != $1.date { return $0.date > $1.date }
            let a = $0.entries.first?.date ?? "", b = $1.entries.first?.date ?? ""
            if a != b { return a > b }
            let items = days[a]?.items ?? []
            let left = $0.id, right = $1.id
            let l = items.lastIndex { library.resolve($0.tag) == left } ?? -1
            let r = items.lastIndex { library.resolve($0.tag) == right } ?? -1
            if l != r { return l > r }
            let m = $0.memos.first?.memo?.created ?? .distantPast
            let n = $1.memos.first?.memo?.created ?? .distantPast
            return m == n ? left < right : m > n
        }
    }
}

// A plan may exist before its first memo or tagged day.
struct ProjectPlan: Codable, Equatable, Identifiable {
    struct Step: Codable, Identifiable, Equatable {
        var id = UUID()
        var title: String
        var done = false
        var completedDay: String?
        var priority: Priority?
        var sourceMemo: UUID?
        var repeatsDaily: Bool?
        var dailyDoneDays: [String]?

        func wasCompleted(on day: String) -> Bool {
            (done && completedDay == day) || (dailyDoneDays?.contains(day) == true)
        }

        mutating func setRepeatsDaily(_ enabled: Bool, on day: String?) {
            repeatsDaily = enabled
            guard !enabled, let day else { return }
            // Older daily entries can store a completion in either field.
            // Keep previous dates in history and make today's mark undoable once.
            var history = Set(dailyDoneDays ?? [])
            if done, let previous = completedDay { history.insert(previous) }
            if done, completedDay == nil, !history.contains(day) { return }
            done = history.remove(day) != nil
            completedDay = done ? day : nil
            dailyDoneDays = history.isEmpty ? nil : history.sorted()
        }
    }
    enum Priority: String, Codable, CaseIterable {
        case high = "高", normal = "通常", low = "低"
    }
    enum Status: String, Codable, CaseIterable {
        case active = "進行中", planned = "未着手", paused = "保留中", complete = "完了", archived = "アーカイブ"
    }
    var name: String
    var goal = ""
    var steps: [Step] = []
    var pinned = false
    var status: Status?
    var startDay: String?
    var targetDay: String?
    var links: [String]?
    var aliases: [String]?
    var ancestry: [String]?
    var studyRoutineInstalled: Bool?
    // Existing plans keep their original wire encoding until management is reset.
    var managementGeneration: Int?
    var incarnation: UUID?
    var identity: String { aliases?.first ?? id }
    var keys: Set<String> { Set(aliases ?? []).union([id]) }
    func digest() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return Data(SHA256.hash(data: try encoder.encode(self))).base64EncodedString()
    }
    var id: String { ProjectOverview.key(name) }
    var next: Step? { steps.first { !$0.done } }

    func repeatsDaily(_ step: Step) -> Bool {
        // Keep existing daily study entries working; an explicit choice wins.
        step.repeatsDaily ?? (keys.contains("dev path/毎日2レッスン")
            && step.title == "２レッスン/前回少し難しかったものの復習")
    }

    func isComplete(_ step: Step, on day: String) -> Bool {
        step.wasCompleted(on: day) || (!repeatsDaily(step) && step.done)
    }

    func next(on day: String) -> Step? { steps.first { !isComplete($0, on: day) } }

    @discardableResult mutating func toggle(_ id: UUID, on day: String) -> Bool {
        guard let i = steps.firstIndex(where: { $0.id == id }) else { return false }
        if repeatsDaily(steps[i]) {
            var days = Set(steps[i].dailyDoneDays ?? [])
            if steps[i].done, let prior = steps[i].completedDay { days.insert(prior) }
            if !days.insert(day).inserted { days.remove(day) }
            steps[i].done = false
            steps[i].completedDay = nil
            steps[i].repeatsDaily = true
            steps[i].dailyDoneDays = days.isEmpty ? nil : days.sorted()
        } else {
            // Older editors could turn off recurrence without moving today's mark.
            if steps[i].dailyDoneDays?.contains(day) == true {
                steps[i].setRepeatsDaily(false, on: day)
            }
            steps[i].done.toggle()
        }
        return true
    }

    @discardableResult mutating func editNext(_ id: UUID?, title: String) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        if let id {
            guard let i = steps.firstIndex(where: { $0.id == id }) else { return false }
            // Renaming an older auto-recognized daily task must not end its recurrence.
            if repeatsDaily(steps[i]) { steps[i].repeatsDaily = true }
            steps[i].title = title
        } else {
            steps.append(.init(title: title))
        }
        return true
    }
    mutating func move(_ id: UUID, by delta: Int) {
        guard let from = steps.firstIndex(where: { $0.id == id }),
              steps.indices.contains(from + delta) else { return }
        steps.swapAt(from, from + delta)
    }
}

struct ProjectLibrary: Codable, Equatable {
    var plans: [ProjectPlan] = []
    var launchID: String?
    var removed: [String]?
    var managementGeneration: Int?
    var managementStamp: UUID?
    var lastResetGeneration: Int?

    func includesHistory(_ id: String) -> Bool {
        if plan(id) != nil { return true }
        return managementGeneration == nil && removed?.contains(id) != true
    }

    func allows(_ value: ProjectPlan) -> Bool {
        guard managementGeneration == value.managementGeneration else { return false }
        if let current = plans.first(where: { $0.identity == value.identity }) {
            return current.incarnation == value.incarnation
                && value.keys.subtracting(current.keys).isDisjoint(with: removed ?? [])
        }
        return value.keys.isDisjoint(with: removed ?? [])
    }
    func resolve(_ name: String) -> String {
        let key = ProjectOverview.key(name)
        return plans.first { $0.keys.contains(key) }?.id ?? key
    }

    func plan(_ id: String) -> ProjectPlan? { plans.first { $0.id == id } }

    private static let todoRoutineID = UUID(uuidString: "3AD1E85B-BD22-46C8-8DB6-EF6286AFDCEC")!

    // Add the requested routine once, only to the existing study project.
    @discardableResult mutating func installStudyRoutine(records: [ProjectOverview]) throws -> Bool {
        guard let plan = plan(resolve("体系開発学習01 | ToDo")),
              plan.studyRoutineInstalled != true else { return false }
        var draft = plan
        if let index = draft.steps.firstIndex(where: {
            let title = $0.title.replacingOccurrences(of: "２", with: "2")
            return $0.repeatsDaily == true && title.contains("2レッスン")
        }) {
            let existing = draft.steps.remove(at: index)
            draft.steps.insert(existing, at: 0)
        } else {
            draft.steps.insert(.init(id: Self.todoRoutineID, title: "毎日2レッスン", repeatsDaily: true), at: 0)
        }
        draft.studyRoutineInstalled = true
        try save(draft, replacing: plan.id, launch: launchID == plan.id, records: records)
        return true
    }

    mutating func save(_ proposal: ProjectPlan, replacing oldID: String?, launch: Bool,
                       records: [ProjectOverview], today: String? = nil) throws {
        var value = proposal
        value.name = value.name.trimmingCharacters(in: .whitespacesAndNewlines)
        value.goal = value.goal.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.id.isEmpty else { throw Failure.empty }
        let previous = plans.first { $0.id == oldID }
        if oldID != value.id {
            if plans.contains(where: { $0.id != oldID && $0.keys.contains(value.id) }) ||
                records.contains(where: { $0.id == value.id && includesHistory($0.id) && previous?.keys.contains($0.id) != true }) {
                throw Failure.duplicate
            }
            if let oldID {
                var aliases = previous?.aliases ?? []
                if !aliases.contains(oldID) { aliases.append(oldID) }
                value.aliases = aliases
            }
        }
        if let start = value.startDay, let target = value.targetDay, start > target { throw Failure.dates }
        if let links = value.links {
            let clean = links.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            guard clean.allSatisfy({ MemoFields.validatedSourceURL($0) != nil }) else { throw Failure.link }
            value.links = clean.isEmpty ? nil : clean
        }
        value.steps = value.steps.compactMap { step in
            var clean = step
            clean.title = step.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.done { clean.completedDay = nil }
            else if let today, previous?.steps.first(where: { $0.id == step.id })?.done != true {
                clean.completedDay = today
            }
            return clean.title.isEmpty ? nil : clean
        }
        value.ancestry = previous?.ancestry
        if let previous, value != previous {
            value.ancestry = Array(((previous.ancestry ?? []) + [try previous.digest()]).suffix(128))
        }
        value.managementGeneration = managementGeneration
        if value.id != previous?.id && removed?.contains(value.id) == true {
            value.incarnation = UUID()
            value.ancestry = nil
        } else if let previous {
            value.incarnation = previous.incarnation
        }
        if let index = plans.firstIndex(where: { $0.id == oldID }) { plans[index] = value }
        else { plans.insert(value, at: 0) }
        if launch { launchID = value.id }
        else if let oldID, oldID == launchID { launchID = nil }
    }

    mutating func remove(_ id: String) {
        let keys = plan(id)?.keys ?? [id]
        removed = Set(removed ?? []).union(keys).sorted()
        plans.removeAll { $0.id == id }
        if launchID == id { launchID = nil }
    }
    enum Failure: LocalizedError {
        case empty, duplicate, link, dates
        var errorDescription: String? {
            switch self {
            case .empty: return "プロジェクト名を入力してください。"
            case .duplicate: return "同じ名前のプロジェクトがあります。別の名前を入力してください。"
            case .link: return "関連リンクには https:// で始まるURLを入力してください。"
            case .dates: return "目標日は開始日以降にしてください。"
            }
        }
    }
}

// Synchronize one plan at a time. Only the app opts in to its own defaults key.
// Launch preference and local removal markers never travel across the LAN.
@MainActor enum PlanArchive {
    private static func load(_ key:String?, file:URL?) throws -> ProjectLibrary {
        guard let key else { return ProjectLibrary() }
        let value = UserDefaults.standard.object(forKey:key)
        guard value == nil || value is Data else { throw ManagementStore.Issue.pending }
        let bytes = value as? Data ?? Data()
        if let file { return try ManagementStore(file:file).syncLibrary(bytes) }
        guard key != ManagementStore.planKey else { throw ManagementStore.Issue.pending }
        return bytes.isEmpty ? ProjectLibrary() : try JSONDecoder().decode(ProjectLibrary.self,from:bytes)
    }
    static func read(_ key: String?, file:URL? = nil) throws -> ProjectLibrary {
        DevArchive.lock.lock()
        defer { DevArchive.lock.unlock() }
        return try load(key,file:file)
    }
    static func accept(_ value: ProjectPlan, key: String?, file:URL? = nil) throws -> Bool {
        var updated: URL?
        DevArchive.lock.lock()
        defer {
            DevArchive.lock.unlock()
            if let updated { NotificationCenter.default.post(name: DevArchive.changed, object: updated) }
        }
        guard let key, !value.id.isEmpty, Set(value.steps.map(\.id)).count == value.steps.count,
              (value.links ?? []).allSatisfy({ MemoFields.validatedSourceURL($0) != nil }),
              (value.ancestry ?? []).count <= 128 else { throw StoreError.invalidTransition }
        var library = try load(key,file:file)
        guard library.allows(value) else { return false }
        if library.plans.contains(where: { $0.identity != value.identity && !$0.keys.isDisjoint(with: value.keys) }) {
            throw StoreError.conflictingID
        }
        if let index = library.plans.firstIndex(where: { $0.identity == value.identity }) {
            let current = library.plans[index]
            if current == value { return false }
            let revision = try current.digest()
            guard value.ancestry?.contains(revision) == true else { throw StoreError.conflictingID }
            if let file, try DevArchive.read(file).wouldDiscardChanges(from: current, to: value) {
                throw StoreError.conflictingID
            }
            if library.launchID == current.id { library.launchID = value.id }
            library.plans[index] = value
        } else { library.plans.append(value) }
        let bytes = try JSONEncoder().encode(library)
        if let file {
            // Keep the recovery copy in step even when the peer disconnects
            // between the existing plan exchange and the study exchange.
            var dev = try DevArchive.read(file)
            dev.planCheckpoint = bytes
            try JSONEncoder().encode(dev).write(to: file, options: .atomic)
            updated = file
        }
        UserDefaults.standard.set(bytes, forKey: key)
        return true
    }

    struct Development {
        let snapshot: DevSyncSnapshot
        let changes: Int
        let conflicts: Int
        var needsReceipt = false
    }

    static func confirmTasks(_ store: PostStore, receipt: DevTaskReceipt) throws {
        guard let key = store.projectKey else { throw StoreError.invalidTransition }
        let file = store.managementFile
        let original = try DevArchive.read(file)
        let saved = try DevArchive.commit(at: file, from: original) { dev in
            guard try load(key, file: file).managementGeneration == receipt.generation else {
                throw ManagementStore.Issue.overlap
            }
            try dev.acknowledgeTasks(receipt)
        }
        if saved != original { NotificationCenter.default.post(name: DevArchive.changed, object: file) }
    }

    // Capture/merge the latest saved revision while holding the same lock
    // used by editors and management recovery. Never hold it over the LAN.
    static func development(_ store: PostStore, receiving incoming: DevSyncSnapshot? = nil,
                            expecting start: ProjectLibrary? = nil) throws -> Development {
        guard let key = store.projectKey else { throw StoreError.invalidTransition }
        let file = store.managementFile
        let original = try DevArchive.read(file)
        var result: Development?
        let saved = try DevArchive.commit(at: file, from: original) { dev in
            let library = try load(key, file: file)
            if let start {
                guard start.managementGeneration == library.managementGeneration,
                      start.managementStamp == library.managementStamp else { throw ManagementStore.Issue.overlap }
            }
            dev.prepareStudy(library: library)
            let prior = dev.syncHistory
            let before = try dev.syncSnapshot(library: library)
            if let incoming {
                let conflicts = try dev.mergeSync(incoming, library: library)
                let after = try dev.syncSnapshot(library: library)
                result = Development(snapshot: after, changes: after.changes(from: before), conflicts: conflicts)
            } else {
                result = Development(snapshot: before, changes: 0, conflicts: 0)
            }
            dev.trackTaskChanges(since: prior, peer: incoming)
            result?.needsReceipt = dev.pendingTaskChanges != nil
        }
        guard let result else { throw LANError.invalid }
        if original != saved {
            NotificationCenter.default.post(name: DevArchive.changed, object: file)
        }
        if incoming != nil {
            NotificationCenter.default.post(name: developmentReceived, object: file,
                                            userInfo: ["conflicts": result.conflicts])
        }
        return result
    }

    static let developmentReceived = Notification.Name("Scope.receivedDevelopment")
}

extension DayLog {
    mutating func importCompleted(_ plans: [ProjectPlan], on date: String) -> Int {
        let tasks = DayActivity(date: date, library: .init(plans: plans), posts: [], log: self)
        return tasks.append(tasks.available, to: &self, newTaskLogIDs: true)
    }
}

// Keep the editing base in local defaults only. The log on disk and the Wi-Fi
// payload remain DayLog. Older drafts have no base and require comparison.
struct DayDraft: Codable {
    var value: DayLog
    var base: String?
    enum Keys: String, CodingKey { case base = "localDraftBase" }
    init(_ log: DayLog, base: String?) {
        value = log.recordable
        self.base = base
    }
    init(from decoder: Decoder) throws {
        value = try DayLog(from: decoder).recordable
        base = try decoder.container(keyedBy: Keys.self).decodeIfPresent(String.self, forKey: .base)
    }
    func encode(to encoder: Encoder) throws {
        try value.encode(to: encoder)
        var fields = encoder.container(keyedBy: Keys.self)
        try fields.encodeIfPresent(base, forKey: .base)
    }
    func needsReview(_ stored: DayLog?) -> Bool {
        guard let stored, value != stored else { return false }
        guard let base else { return true }
        return (try? stored.digest()) != base
    }

    // Call only after the user has inspected both versions. Keep both variants
    // of an edited item, but do not duplicate identical rows from the common base.
    func retainingBoth(with stored: DayLog) -> DayLog {
        var result = stored
        func joined(_ a: String, _ b: String) -> String {
            if a.utf8.elementsEqual(b.utf8) || b.isEmpty { return a }
            return a.isEmpty ? b : a + "\n\n" + b
        }
        result.text = joined(stored.text, value.text)
        result.refs = joined(stored.refs, value.refs)
        if let next = value.next { result.next = joined(stored.next ?? "", next) }
        if let goal = value.goal { result.goal = joined(stored.goal ?? "", goal) }
        result.template = stored.template ?? value.template
        var items = stored.items
        for var row in value.items {
            func sameImport(_ prior: LogItem) -> Bool {
                prior.importedStepID != nil && prior.importedStepID == row.importedStepID &&
                    ProjectOverview.key(prior.tag) == ProjectOverview.key(row.tag)
            }
            if let prior = items.first(where: { $0.id == row.id || sameImport($0) }) {
                if prior.tag.utf8.elementsEqual(row.tag.utf8) && prior.text.utf8.elementsEqual(row.text.utf8) && prior.next.utf8.elementsEqual(row.next.utf8) { continue }
                if prior.id == row.id { row.id = UUID() }
                if sameImport(prior) { row.importedStepID = nil }
            }
            items.append(row)
        }
        result.items = items
        return result
    }
}

extension DayLog {
    var recordable: DayLog {
        var result = self
        result.items = items.filter { !$0.preview.isEmpty }
        return result
    }
}

extension DayArchive {
    enum SaveResult { case saved([String:DayLog]), review(DayLog) }

    @MainActor static func commit(_ draft: DayDraft, date: String, at url: URL) throws -> SaveResult {
        var days = try read(url)
        var value = draft.value
        guard value.hasContent else { throw LANError.invalid }
        if let previous = days[date] {
            if draft.needsReview(previous) { return .review(previous) }
            if previous == value { return .saved(days) }
            value.ancestors = (previous.ancestors ?? []) + [try previous.digest()]
        } else if draft.base != nil {
            throw StoreError.conflictingID
        }
        days[date] = value
        try JSONEncoder().encode(days).write(to: url, options: .atomic)
        return .saved(days)
    }
}

extension ProjectOverview {
    static func resume(in projects: [Self], recentID: String? = nil, recentDay: String = "") -> Self? {
        let active = projects.filter { ($0.plan?.status ?? .active) == .active }
        let candidates = active.isEmpty ? projects.filter { $0.plan?.status == .planned } : active
        if let pinned = candidates.first(where: { $0.plan?.pinned == true }) { return pinned }
        let latest = candidates.map(\.activityDay).max() ?? ""
        if let recentID, recentDay >= latest,
           let recent = candidates.first(where: { $0.id == recentID }) { return recent }
        return candidates.first { $0.activityDay == latest }
    }
}

extension Post {
    var activityTitle: String {
        let name = (memo?.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let line = text.split(whereSeparator: \.isNewline).lazy.map { $0.trimmingCharacters(in:.whitespaces) }.first { !$0.isEmpty } ?? "無題"
        return name.isEmpty ? String(line.prefix(80)) : name
    }
}

// Scope a composer to its entry point, including the project's original key
// after a rename. Home keeps the legacy keys for any pre-update draft.
enum MemoDraftScope {
    static func prefix(for project: ProjectOverview?) -> String {
        guard let project else { return "Scope.memo." }
        let id = project.plan?.identity ?? project.id
        return "Scope.memo.byProject." + Data(id.utf8).base64EncodedString() + "."
    }
}

// A snapshot for review. No additional activity history is stored or sent.
struct DayActivity: Identifiable, Equatable {
    struct Row: Identifiable, Equatable {
        let id: UUID
        let project: String?
        let title: String
        let sourceStepID: UUID?
        let projectKeys: Set<String>
        var isTask: Bool { sourceStepID != nil }
        var entryText: String { isTask ? title : "メモ　" + title }
    }
    let date: String
    var id: String { date }
    let rows: [Row]
    let imported: Set<UUID>
    var available: Set<UUID> { Set(rows.map(\.id)).subtracting(imported) }
    var projects: [String?] {
        var seen = Set<String?>()
        return rows.map(\.project).filter { seen.insert($0).inserted }
    }
    var taskCount: Int { rows.filter(\.isTask).count }

    // A review snapshot must be reproducible when the app validates it on save.
    // Only ambiguous rows use a project-specific UUID. LogItem.importedStepID
    // always remains the original step reference used by the timeline.
    private static func scopedID(_ step: UUID, project: String) -> UUID {
        let key = "Scope.day.task/" + project + "/" + step.uuidString
        var bytes = SHA256.hash(data: Data(key.utf8)).withUnsafeBytes { $0.loadUnaligned(as: uuid_t.self) }
        bytes.6 = (bytes.6 & 0x0f) | 0x80
        bytes.8 = (bytes.8 & 0x3f) | 0x80
        return UUID(uuid: bytes)
    }

    init(date: String, library: ProjectLibrary, posts: [Post], log: DayLog, timeZone: TimeZone = .current) {
        self.date = date
        var rows: [Row] = []
        var names = Dictionary(library.plans.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        var owners: [UUID: Set<String>] = [:]
        for plan in library.plans {
            for step in plan.steps { owners[step.id, default: []].insert(plan.id) }
        }
        var occupied = Set(posts.map(\.id))
        for item in log.items {
            if let source = item.importedStepID {
                owners[source, default: []].insert(library.resolve(item.tag))
            }
            if item.id != item.importedStepID { occupied.insert(item.id) }
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = timeZone
        format.dateFormat = "yyyy-MM-dd"
        for plan in library.plans {
            for step in plan.steps where step.wasCompleted(on: date) {
                let shared = (owners[step.id]?.count ?? 0) > 1 || occupied.contains(step.id)
                let id = shared ? Self.scopedID(step.id, project: plan.identity) : step.id
                rows.append(Row(id: id, project: plan.name, title: step.title,
                                sourceStepID: step.id, projectKeys: plan.keys))
            }
        }
        for post in posts where post.kind == .note && post.parentID == nil && post.deletedLocally != true {
            guard let fields = post.memo, format.string(from: fields.created) == date else { continue }
            let raw = (fields.project ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let key = library.resolve(raw)
            if !key.isEmpty && names[key] == nil { names[key] = raw }
            let label = post.activityTitle
            rows.append(Row(id: post.id, project: names[key], title: label, sourceStepID: nil, projectKeys: []))
        }
        var seen = Set<UUID>()
        self.rows = rows.filter { seen.insert($0.id).inserted }
        imported = Self.existing(log, rows: self.rows)
    }

    private static func existing(_ log: DayLog, rows: [Row]) -> Set<UUID> {
        let refs = Set(log.refs.components(separatedBy: .newlines))
        let scoped = Set(rows.filter { $0.isTask && $0.id != $0.sourceStepID }.map(\.id))
        var ids = Set<UUID>()
        var prior: [UUID: Set<String>] = [:]
        for item in log.items {
            if let source = item.importedStepID, !scoped.contains(item.id) {
                // Old imports may have either a fresh log UUID or the step UUID.
                prior[source, default: []].insert(ProjectOverview.key(item.tag))
            } else {
                ids.insert(item.id)
            }
        }
        for row in rows {
            if let source = row.sourceStepID, let tags = prior[source],
               source == row.id || !row.projectKeys.isDisjoint(with: tags) {
                ids.insert(row.id)
            } else if row.project == nil && refs.contains(row.entryText) {
                ids.insert(row.id)
            }
        }
        return ids
    }

    func append(_ selected: Set<UUID>, to log: inout DayLog, newTaskLogIDs: Bool = false) -> Int {
        var seen = Self.existing(log, rows: rows)
        var items = log.items
        var count = 0
        for row in rows where selected.contains(row.id) && seen.insert(row.id).inserted {
            if let tag = row.project {
                let id = newTaskLogIDs && row.id == row.sourceStepID ? UUID() : row.id
                items.append(LogItem(id: id, tag: tag, importedStepID: row.sourceStepID, text: row.entryText))
            } else {
                // A reference should not create a fictitious project.
                if log.refs.components(separatedBy: .newlines).contains(row.entryText) { continue }
                log.refs += (log.refs.isEmpty ? "" : "\n") + row.entryText
            }
            count += 1
        }
        log.items = items
        return count
    }
}

// Local presentation state only. A changed next action is a new checkable item.
struct LogHit: Identifiable {
    let date: String
    let itemID: UUID?
    let tag: String
    let body: String
    let next: String
    var id: String { date + (itemID?.uuidString ?? "summary") }
    var token: String { Data(SHA256.hash(data: Data((id + next).utf8))).base64EncodedString() }

    static func search(_ days: [String:DayLog], text: String = "", tag: String? = nil,
                       pending: Bool = false, done: Set<String> = [], library: ProjectLibrary) -> [Self] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var hits = [Self]()
        for date in days.keys.sorted(by: >) {
            guard let day = days[date] else { continue }
            func add(_ item: LogItem?, _ body: String, _ next: String) {
                let label = item?.tag ?? "1日のまとめ"
                if let tag, item == nil || library.resolve(label) != library.resolve(tag) { return }
                let name = item.flatMap { library.plan(library.resolve($0.tag))?.name } ?? label
                let fields = [date,label,name,body,next]
                guard query.isEmpty || fields.contains(where: { $0.localizedCaseInsensitiveContains(query) }) else { return }
                let hit = Self(date: date, itemID: item?.id, tag: name, body: body,
                               next: next.trimmingCharacters(in: .whitespacesAndNewlines))
                if pending && (hit.next.isEmpty || done.contains(hit.token)) { return }
                hits.append(hit)
            }
            if day.hasSummary {
                add(nil, [day.goal ?? "",day.text,day.refs].filter { !$0.isEmpty }.joined(separator:"　"),day.next ?? "")
            }
            for item in day.items.reversed() where !item.preview.isEmpty { add(item,item.text,item.next) }
        }
        return hits
    }
}

extension DayLog {
    var entryCount: Int { (hasSummary ? 1 : 0) + items.filter { !$0.preview.isEmpty }.count }
}

extension ProjectOverview {
    var activityDay: String {
        max(date, plan?.steps.flatMap { ($0.dailyDoneDays ?? []) + ($0.done ? [$0.completedDay ?? ""] : []) }.max() ?? "")
    }
    func homeAction(on day: String, completedLogActions: Set<String>) -> String? {
        if let step = plan?.next(on: day) { return step.title }
        // Once today’s routine is complete, do not replace it with an old log action.
        if let plan, plan.steps.contains(where: { plan.repeatsDaily($0) }) { return nil }
        return pendingEntry(completedLogActions)?.item.next
    }

    static func homeQueue(in projects: [Self], order: [String] = []) -> [Self] {
        let eligible = projects.filter {
            let status = $0.plan?.status ?? .active
            return status == .active || status == .planned
        }
        var result: [Self] = []
        let priority = order.isEmpty ? ["dev path/毎日2レッスン", "体系開発学習01 | todo"] : order
        for id in priority {
            if let match = eligible.first(where: { $0.id == id || $0.plan?.keys.contains(id) == true }),
               !result.contains(where: { $0.id == match.id }) { result.append(match) }
        }
        result.append(contentsOf: eligible.filter { item in !result.contains { $0.id == item.id } })
        return result
    }

    static func nextHomeProject(on day: String, in queue: [Self], completedLogActions: Set<String>) -> Self? {
        queue.first { $0.homeAction(on: day, completedLogActions: completedLogActions) != nil }
    }

    func pendingEntry(_ done: Set<String>) -> Entry? {
        // Before reconfiguration logs could act as implicit tasks. They are history
        // only for re-registered projects and the new explicit ToDo workspace.
        guard plan?.managementGeneration == nil, plan?.incarnation == nil else { return nil }
        return entries.first {
            let next = $0.item.next.trimmingCharacters(in:.whitespacesAndNewlines)
            return !next.isEmpty && !done.contains(LogHit(date:$0.date,itemID:$0.item.id,tag:$0.item.tag,body:"",next:next).token)
        }
    }
    enum Event: Identifiable {
        case log(Entry), memo(Post), step(ProjectPlan.Step)
        var id: String {
            switch self {
            case .log(let e): return "log" + e.id
            case .memo(let m): return "memo" + m.id.uuidString
            case .step(let s): return "step" + s.id.uuidString
            }
        }
    }
    func timeline(dayKey: (Date) -> String) -> [(date:String, events:[Event])] {
        var groups: [String:[Event]] = [:]
        for memo in memos {
            guard let date = memo.memo?.created else { continue }
            groups[dayKey(date),default:[]].append(.memo(memo))
        }
        let steps = plan?.steps ?? []
        for step in steps {
            let dates = Set((step.dailyDoneDays ?? []) + (step.done ? [step.completedDay ?? ""] : []))
            for date in dates { groups[date,default:[]].append(.step(step)) }
        }
        for entry in entries {
            let item = entry.item
            // Suppress only unchanged imports. Keep the author's additions.
            if item.next.isEmpty {
                if steps.contains(where: { $0.id == item.importedStepID && $0.wasCompleted(on: entry.date) && item.text == $0.title }) { continue }
                if memos.contains(where: { $0.id == item.id && item.text == "メモ　" + $0.activityTitle }) { continue }
            }
            groups[entry.date,default:[]].append(.log(entry))
        }
        return groups.keys.sorted(by: >).map { ($0,groups[$0] ?? []) }
    }
}

import Foundation

protocol DraftStorage: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: DraftStorage {}

// Keep the primary copy in the existing day or memo format.
protocol DraftContents: Codable, Equatable {
    var preview: String { get }
    static func read(_ key: String, from storage: DraftStorage) throws -> Self?
    static func save(_ value: Self?, key: String, to storage: DraftStorage) throws
}

extension DayDraft: DraftContents {
    static func == (lhs: DayDraft, rhs: DayDraft) -> Bool { lhs.value == rhs.value && lhs.base == rhs.base }
    var preview: String { value.text.isEmpty ? value.markdown : value.text }

    static func read(_ key: String, from storage: DraftStorage) throws -> Self? {
        guard let stored = storage.object(forKey: key) else { return nil }
        guard let data = stored as? Data else { throw CocoaError(.fileReadCorruptFile) }
        return try JSONDecoder().decode(Self.self, from: data)
    }

    static func save(_ value: Self?, key: String, to storage: DraftStorage) throws {
        storage.set(try value.map { try JSONEncoder().encode($0) }, forKey: key)
    }
}

struct MemoDraft: DraftContents {
    var body = ""
    var title = ""
    var category = ""
    var project = ""
    var ref = ""
    var line = ""
    var code = ""
    var sourceURL = ""
    var preview: String { [title, body, project, code, ref, sourceURL, category, line].first { !$0.isEmpty } ?? "" }

    private static let fields: [String: WritableKeyPath<Self, String>] = [
        "body": \.body, "title": \.title, "category": \.category, "project": \.project,
        "ref": \.ref, "line": \.line, "code": \.code, "sourceURL": \.sourceURL
    ]
    static let fieldNames = Set(fields.keys)

    static func read(_ key: String, from storage: DraftStorage) throws -> Self? {
        var result = Self()
        for (suffix, path) in fields {
            guard let raw = storage.object(forKey: key + suffix) else { continue }
            guard let string = raw as? String else { throw CocoaError(.fileReadCorruptFile) }
            result[keyPath: path] = string
        }
        return result == Self() ? nil : result
    }

    static func save(_ value: Self?, key: String, to storage: DraftStorage) {
        let result = value ?? Self()
        for (suffix, path) in fields {
            let next = result[keyPath: path]
            if (storage.object(forKey: key + suffix) as? String ?? "") != next {
                storage.set(next, forKey: key + suffix)
            }
        }
    }
}

// Serialize the comparison and the write across the app's windows. Each editor
// remembers its last persisted content, so leaving an untouched form is a no-op.
@MainActor struct WindowDraft<Value: DraftContents> {
    struct Version: Identifiable, Codable {
        let id: UUID?
        let value: Value
    }
    static var changed: Notification.Name { .init("Scope.windowDraftChanged") }
    let key: String
    private let storage: DraftStorage
    private var copiesKey: String { key + DraftRecovery.copiesSuffix }
    private(set) var selected: UUID?
    private(set) var value: Value?

    init(_ key: String, selecting id: UUID? = nil, storage: DraftStorage = UserDefaults.standard) {
        self.key = key
        self.storage = storage
        let versions = (try? versions()) ?? []
        let initial = versions.first { $0.id == id } ?? versions.first
        selected = initial?.id
        value = initial?.value
    }

    func versions() throws -> [Version] {
        var result = [Version]()
        if let main = try Value.read(key, from: storage) {
            result.append(Version(id: nil, value: main))
        }
        if let saved = storage.object(forKey: copiesKey) {
            guard let data = saved as? Data else { throw CocoaError(.fileReadCorruptFile) }
            result += try JSONDecoder().decode([Version].self, from: data)
        }
        return result
    }

    func hasChanged() throws -> Bool {
        try versions().first { $0.id == selected }?.value != value
    }

    mutating func write(_ next: Value?) throws {
        guard next != value else { return }
        let all = try versions()
        let current = all.first { $0.id == selected }?.value
        if current != value, next == nil {
            // A save finished after a different window had already edited this draft.
            value = nil
            selected = nil
            return
        }
        let target = current == value ? selected : UUID()
        try DraftRecovery.commit(key, in: storage) { pending in
            if let target {
                var copies = all.filter { $0.id != nil && $0.id != target }
                if let next { copies.append(Version(id: target, value: next)) }
                pending.set(copies.isEmpty ? nil : try JSONEncoder().encode(copies), forKey: copiesKey)
            } else {
                try Value.save(next, key: key, to: pending)
            }
        }
        value = next
        selected = next == nil ? nil : target
        NotificationCenter.default.post(name: Self.changed, object: key)
    }
}

import Foundation
import CryptoKit

// Each file belongs to one date or one memo composer, including its other
// windows. The directory is local to this notebook and excluded from backups.
@MainActor final class DraftRecovery {
    enum Issue: LocalizedError {
        case invalid, unavailable
        var errorDescription: String? {
            switch self {
            case .invalid: return "下書きの復元用ファイルが変更されたか、読み取れません。元のファイルを保持しました。"
            case .unavailable: return "下書きの復元用ファイルを更新できません。端末の保存先を確認してください。"
            }
        }
    }

    private struct Record: Codable, Equatable {
        let version: Int
        let scope: String
        var strings: [String: String] = [:]
        var data: [String: Data] = [:]
        var isEmpty: Bool { strings.isEmpty && data.isEmpty }
    }

    // Stage all fields together. An unsuccessful file write must leave the
    // previous primary draft, any other windows and the editor snapshot intact.
    private final class Pending: DraftStorage {
        let base: DraftStorage
        var changes: [String: Any?] = [:]
        init(_ base: DraftStorage) { self.base = base }
        func object(forKey key: String) -> Any? {
            if let changed = changes[key] { return changed }
            return base.object(forKey: key)
        }
        func set(_ value: Any?, forKey key: String) { changes.updateValue(value, forKey: key) }
        func apply() { for (key, value) in changes { base.set(value, forKey: key) } }
    }

    private static var active: DraftRecovery?
    private static let dayFormat = TaskDraft.format("yyyy-MM-dd")
    private let directory: URL
    private let storage: DraftStorage
    private var known: [String: SHA256.Digest] = [:]
    private var ready = false

    private init(_ folder: URL, storage: DraftStorage) {
        directory = folder.resolvingSymlinksInPath().appendingPathComponent("scope-drafts-v1", isDirectory: true)
        self.storage = storage
    }

    static func restore(in folder: URL) throws {
        let defaults = UserDefaults.standard
        try restore(in: folder, storage: defaults, keys: Array(defaults.dictionaryRepresentation().keys))
    }

    static func restore(in folder: URL, storage: DraftStorage, keys: [String]) throws {
        let recovery = DraftRecovery(folder, storage: storage)
        active = recovery
        do {
            try recovery.load(keys: keys)
            recovery.ready = true
        } catch let issue as Issue { throw issue }
        catch { throw Issue.unavailable }
    }

    static func commit(_ scope: String, in storage: DraftStorage, editing: (DraftStorage) throws -> Void) throws {
        guard let active, active.storage === storage else { try editing(storage); return }
        guard active.ready, valid(scope) else { throw Issue.invalid }
        let pending = Pending(storage)
        try editing(pending)
        guard !pending.changes.isEmpty else { return }
        do {
            try active.save(try snapshot(scope, from: pending))
            pending.apply()
        } catch let issue as Issue { throw issue }
        catch { throw Issue.unavailable }
    }

    private static func valid(_ scope: String) -> Bool {
        if scope.hasPrefix("Scope.day.") {
            let day = String(scope.dropFirst("Scope.day.".count))
            guard day.count == 10 else { return false }
            guard let date = dayFormat.date(from: day) else { return false }
            return dayFormat.string(from: date) == day
        }
        if scope == "Scope.memo." { return true }
        let prefix = "Scope.memo.byProject."
        guard scope.hasPrefix(prefix), scope.hasSuffix(".") else { return false }
        let raw = String(scope.dropFirst(prefix.count).dropLast())
        guard let id = Data(base64Encoded: raw), !id.isEmpty, id.base64EncodedString() == raw else { return false }
        return String(data: id, encoding: .utf8) != nil
    }

    private static func scope(for key: String) -> String? {
        let scope: String
        if key.hasSuffix(copiesSuffix) {
            scope = String(key.dropLast(copiesSuffix.count))
        } else if key.hasPrefix("Scope.day.") {
            scope = key
        } else if key.hasPrefix("Scope.memo."), let dot = key.lastIndex(of: "."),
                  MemoDraft.fieldNames.contains(String(key[key.index(after: dot)...])) {
            scope = String(key[...dot])
        } else { return nil }
        return valid(scope) ? scope : nil
    }

    static let copiesSuffix = ".otherDrafts.v1"

    private static func snapshot(_ scope: String, from source: DraftStorage) throws -> Record {
        var record = Record(version: 1, scope: scope)
        let memo = scope.hasPrefix("Scope.memo.")
        if memo {
            for field in MemoDraft.fieldNames {
                let key = scope + field
                guard let value = source.object(forKey: key) else { continue }
                guard let text = value as? String else { throw Issue.invalid }
                if !text.isEmpty { record.strings[key] = text }
            }
        }
        let copies = scope + copiesSuffix
        for key in memo ? [copies] : [scope, copies] {
            if let value = source.object(forKey: key) {
                guard let data = value as? Data else { throw Issue.invalid }
                record.data[key] = data
            }
        }
        return record
    }

    private static func checkCopies<Value>(_ data: Data, of type: Value.Type) throws where Value: DraftContents {
        let rows = try JSONDecoder().decode([WindowDraft<Value>.Version].self, from: data)
        guard Set(rows.compactMap(\.id)).count == rows.count else { throw Issue.invalid }
    }

    private static func validate(_ record: Record) throws {
        do {
            let scope = record.scope
            guard record.version == 1, valid(scope) else { throw Issue.invalid }
            let memo = scope.hasPrefix("Scope.memo.")
            for key in record.strings.keys {
                guard memo, MemoDraft.fieldNames.contains(where: { key == scope + $0 }) else { throw Issue.invalid }
            }
            for (key, data) in record.data {
                if key == scope + Self.copiesSuffix {
                    if memo { try Self.checkCopies(data, of: MemoDraft.self) }
                    else { try Self.checkCopies(data, of: DayDraft.self) }
                } else if !memo && key == scope {
                    _ = try JSONDecoder().decode(DayDraft.self, from: data)
                } else { throw Issue.invalid }
            }
        } catch { throw Issue.invalid }
    }

    // No data is restored until all file names, fields and payload types pass.
    private func read(_ file: URL) throws -> Record {
        do {
            let bytes = try fileData(file)
            let record = try PropertyListDecoder().decode(Record.self, from: bytes)
            let scope = record.scope
            guard !record.isEmpty, file.lastPathComponent == location(scope).lastPathComponent else { throw Issue.invalid }
            try Self.validate(record)
            known[scope] = SHA256.hash(data: bytes)
            return record
        } catch { throw Issue.invalid }
    }

    private func load(keys: [String]) throws {
        let manager = FileManager.default
        if !manager.fileExists(atPath: directory.path) {
            try manager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        try verifyDirectory()
        var root = directory
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try root.setResourceValues(flags)
        let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let records = try files.filter { $0.pathExtension == "plist" }.map(read)
        let changes = Pending(storage)
        var updates: [Record] = []
        var existing = Set(keys.compactMap(Self.scope(for:)))
        for record in records {
            for (key, text) in record.strings where storage.object(forKey: key) == nil {
                changes.set(text, forKey: key)
            }
            for (key, data) in record.data where storage.object(forKey: key) == nil {
                changes.set(data, forKey: key)
            }
            let merged = try Self.snapshot(record.scope, from: changes)
            if merged != record { updates.append(merged) }
            existing.remove(record.scope)
        }
        // Include pre-existing drafts without reading unrelated preferences.
        for scope in existing {
            let initial = try Self.snapshot(scope, from: storage)
            if !initial.isEmpty { updates.append(initial) }
        }
        for update in updates { try Self.validate(update) }
        for update in updates { try save(update) }
        changes.apply()
    }

    private func location(_ scope: String) -> URL {
        let name = SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(name + ".plist")
    }

    private func verifyDirectory() throws {
        let info = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard info.isDirectory == true, info.isSymbolicLink != true else { throw Issue.invalid }
    }

    private func fileData(_ file: URL) throws -> Data {
        let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true else { throw Issue.invalid }
        return try Data(contentsOf: file)
    }

    private func save(_ record: Record) throws {
        try verifyDirectory()
        let file = location(record.scope)
        let previous = known[record.scope]
        if FileManager.default.fileExists(atPath: file.path) {
            guard try SHA256.hash(data: fileData(file)) == previous else { throw Issue.invalid }
        } else if previous != nil { throw Issue.invalid }
        if record.isEmpty {
            if previous != nil { try FileManager.default.removeItem(at: file) }
            known[record.scope] = nil
            return
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let bytes = try encoder.encode(record)
        #if os(iOS)
        try bytes.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try bytes.write(to: file, options: .atomic)
        #endif
        known[record.scope] = SHA256.hash(data: bytes)
    }
}

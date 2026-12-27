import Foundation
import XCTest
@testable import PostCore

final class DraftRecoveryTests: XCTestCase {
    private final class Memory: DraftStorage {
        var values: [String: Any] = [:]
        var reads: Set<String> = []
        func object(forKey key: String) -> Any? { reads.insert(key); return values[key] }
        func set(_ value: Any?, forKey key: String) { values[key] = value }
        @MainActor func open(_ folder: URL) throws {
            try DraftRecovery.restore(in: folder, storage: self, keys: Array(values.keys))
        }
    }

    private let day = "Scope.day.2026-12-27"
    private let common = MemoDraftScope.prefix(for: nil)
    private let project = "Scope.memo.byProject.ZmFrZQ==."

    private func folder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func backups(_ dir: URL) throws -> [URL] {
        let folder = dir.appendingPathComponent("scope-drafts-v1")
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "plist" }
    }

    @MainActor func testRestartRestoresDayBothMemoScopesAndConflictingCopies() throws {
        let folder = try folder()
        let first = Memory()
        try first.open(folder)
        var dayA = WindowDraft<DayDraft>(day, storage: first)
        var dayB = dayA
        let a = DayDraft(DayLog(text: "日本語", tagged: [.init(tag: "例", text: "案件")]), base: "旧保存版")
        let b = DayDraft(DayLog(text: "別窓"), base: nil)
        try dayA.write(a)
        try dayB.write(b)
        let main = MemoDraft(body: "共通本文", title: "題", category: "分類", ref: "README", line: "3",
                             code: "let x = 1", sourceURL: "https://example.invalid/")
        let other = MemoDraft(body: "別窓本文")
        for key in [common, project] {
            var left = WindowDraft<MemoDraft>(key, storage: first)
            var right = left
            try left.write(main)
            try right.write(other)
        }
        XCTAssertEqual(try backups(folder).count, 3)
        let restart = Memory()
        try restart.open(folder)
        XCTAssertEqual(try WindowDraft<DayDraft>(day, storage: restart).versions().map(\.value), [a, b])
        for key in [common, project] {
            XCTAssertEqual(try WindowDraft<MemoDraft>(key, storage: restart).versions().map(\.value), [main, other])
        }
    }

    @MainActor func testExistingValuesAreNeverReplacedAndMissingValuesRecover() throws {
        let folder = try folder()
        let first = Memory()
        first.values[common + "body"] = "古い本文"
        first.values[common + "title"] = "復旧する題"
        first.values[day] = try JSONEncoder().encode(DayLog(text: "古い日報"))
        try first.open(folder)
        let second = Memory()
        second.values[common + "body"] = "優先する本文"
        second.values[day] = try JSONEncoder().encode(DayLog(text: "新しい日報"))
        try second.open(folder)
        XCTAssertEqual(second.values[common + "body"] as? String, "優先する本文")
        XCTAssertEqual(second.values[common + "title"] as? String, "復旧する題")
        XCTAssertEqual(WindowDraft<DayDraft>(day, storage: second).value?.value.text, "新しい日報")
        let third = Memory()
        try third.open(folder)
        XCTAssertEqual(third.values[common + "body"] as? String, "優先する本文")
        XCTAssertEqual(WindowDraft<DayDraft>(day, storage: third).value?.value.text, "新しい日報")
    }

    @MainActor func testOnlyWhitelistedDraftValuesAreReadOrBackedUp() throws {
        let folder = try folder()
        let first = Memory()
        let excluded = ["Scope.account", "Scope.projectLibrary.v1", "Scope.memo.password",
                        "Scope.day.2026-02-31", "Scope.day.2026-12-27.secret",
                        "Scope.memo.byProject.not_a_project.body", "Scope.memo.byProject.ZmFrZQ==.secret"]
        for key in excluded { first.values[key] = "not-a-draft" }
        first.values[project + "body"] = "下書き"
        try first.open(folder)
        XCTAssertTrue(first.reads.isDisjoint(with: excluded))
        let files = try backups(folder)
        XCTAssertEqual(files.count, 1)
        XCTAssertNil(try Data(contentsOf: XCTUnwrap(files.first)).range(of: Data("not-a-draft".utf8)))
        let fresh = Memory()
        try fresh.open(folder)
        XCTAssertEqual(Set(fresh.values.keys), [project + "body"])
    }

    @MainActor func testDeletingPrimaryAndCopiesDoesNotResurrectEither() throws {
        let folder = try folder()
        let first = Memory()
        try first.open(folder)
        var primary = WindowDraft<MemoDraft>(project, storage: first)
        var other = primary
        var log = WindowDraft<DayDraft>(day, storage: first)
        try primary.write(MemoDraft(body: "保存済み"))
        try other.write(MemoDraft(body: "未保存の別窓"))
        try log.write(DayDraft(DayLog(text: "日報"), base: nil))
        try primary.write(nil)
        try log.write(nil)
        let second = Memory()
        try second.open(folder)
        XCTAssertNil(second.values[day])
        XCTAssertNil(second.values[project + "body"])
        var remaining = WindowDraft<MemoDraft>(project, storage: second)
        XCTAssertEqual(remaining.value?.body, "未保存の別窓")
        try remaining.write(nil)
        let third = Memory()
        try third.open(folder)
        XCTAssertTrue(third.values.isEmpty)
        XCTAssertTrue(try backups(folder).isEmpty)
    }

    @MainActor func testDamagedRecoveryIsReportedAndPreserved() throws {
        let folder = try folder()
        let first = Memory()
        try first.open(folder)
        var editor = WindowDraft<MemoDraft>(common, storage: first)
        try editor.write(MemoDraft(body: "元の下書き"))
        let file = try XCTUnwrap(backups(folder).first)
        let corrupt = Data("unreadable".utf8)
        try corrupt.write(to: file)
        XCTAssertThrowsError(try editor.write(MemoDraft(body: "上書き禁止")))
        XCTAssertEqual(first.values[common + "body"] as? String, "元の下書き")
        let restarted = Memory()
        XCTAssertThrowsError(try restarted.open(folder))
        XCTAssertEqual(try Data(contentsOf: file), corrupt)
        XCTAssertTrue(restarted.values.isEmpty)
    }

    @MainActor func testDamagedDefaultCannotReplaceValidRecovery() throws {
        let folder = try folder()
        let first = Memory()
        try first.open(folder)
        var editor = WindowDraft<DayDraft>(day, storage: first)
        try editor.write(DayDraft(DayLog(text: "復旧可能な日報"), base: nil))
        let location = try XCTUnwrap(backups(folder).first)
        let previous = try Data(contentsOf: location)
        let restart = Memory()
        restart.values[day] = Data([0])
        XCTAssertThrowsError(try restart.open(folder))
        XCTAssertEqual(restart.values[day] as? Data, Data([0]))
        XCTAssertEqual(try Data(contentsOf: location), previous)
    }

    @MainActor func testUnexpectedPreferenceInRecoveryIsRejectedWithoutPartialRestore() throws {
        let folder = try folder()
        let first = Memory()
        first.values[common + "body"] = "復元対象"
        try first.open(folder)
        let file = try XCTUnwrap(backups(folder).first)
        let contents = try Data(contentsOf: file)
        var object = try XCTUnwrap(PropertyListSerialization.propertyList(from: contents, format: nil) as? [String: Any])
        object["strings"] = [common + "body": "復元対象", "Scope.private-setting": "対象外"]
        let invalid = try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
        try invalid.write(to: file)
        let restart = Memory()
        XCTAssertThrowsError(try restart.open(folder))
        XCTAssertTrue(restart.values.isEmpty)
        XCTAssertEqual(try Data(contentsOf: file), invalid)
    }

    @MainActor func testFailedFileCommitDoesNotClearPrimaryOrAcknowledgeChanges() throws {
        let folder = try folder()
        let first = Memory()
        try first.open(folder)
        var editor = WindowDraft<DayDraft>(day, storage: first)
        let initial = DayDraft(DayLog(text: "日報"), base: nil)
        try editor.write(initial)
        let location = folder.appendingPathComponent("scope-drafts-v1")
        let parked = folder.appendingPathComponent("parked")
        try FileManager.default.moveItem(at: location, to: parked)
        try Data([0]).write(to: location)
        XCTAssertThrowsError(try editor.write(nil))
        XCTAssertEqual(editor.value, initial)
        XCTAssertEqual(WindowDraft<DayDraft>(day, storage: first).value, initial)
        try FileManager.default.removeItem(at: location)
        try FileManager.default.moveItem(at: parked, to: location)
        try editor.write(nil)
        XCTAssertNil(first.values[day])
    }
}

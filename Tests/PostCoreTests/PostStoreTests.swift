import Foundation
import XCTest
@testable import PostCore

final class PostStoreTests: XCTestCase {
    enum FixtureError: Error { case simulatedFailure }

    private func withFile(_ run: (URL) async throws -> Void) async throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        try await run(dir.appendingPathComponent("posts.json"))
    }

    func testSaveUnclassifiedMemoAndExplicitRequest() async throws {
        try await withFile { file in
            let store = try PostStore(file: file)
            let id = UUID(), fields = MemoFields()
            try await store.saveMemo(id: id, body: "一文のメモ", fields: fields, attachmentID: nil)
            try await store.saveMemo(id: id, body: "一文のメモ", fields: fields, attachmentID: nil)
            let saved = try await PostStore(file: file).posts
            XCTAssertEqual(saved.count, 1)
            XCTAssertNil(saved[0].memo?.category)
            XCTAssertEqual(saved[0].kind, .note)
            let pending = await store.pendingRequests()
            XCTAssertTrue(pending.isEmpty)
            try await store.requestAnswer(for: id)
            let requested = await store.pendingRequests()
            XCTAssertEqual(requested.map(\.sourceMemoID), [id])
            XCTAssertNotEqual(requested.first?.id, id)
            let oldDraft = try await store.create(.draft, text: "下書き")
            try await store.saveMemo(id: oldDraft, body: "再開した本文", fields: fields, attachmentID: nil)
            let after = await store.posts
            XCTAssertEqual(after.count, 3)
            XCTAssertEqual(after.first?.kind, .note)
            XCTAssertEqual(after.last?.id, oldDraft)
        }
    }

    func testDeleteMemoIsLocalPersistentAndDoesNotResurrect() async throws {
        try await withFile { file in
            let store = try PostStore(file: file)
            let id = UUID()
            try await store.saveMemo(id: id, body: "discard this body", fields: MemoFields(title: "discard this title"), attachmentID: UUID())
            try await store.requestAnswer(for: id)
            let requestID = await store.pendingRequests().first?.id
            let draft = try await store.create(.draft, text: "keep this draft")
            try await store.editMemo(id: id, body: "updated body", title: nil, expected: nil)
            let current = await store.sharedMemos().first
            let memo = try XCTUnwrap(current)
            do {
                try await store.deleteMemo(id: id, expected: nil)
                XCTFail("Stale revision deleted the newer memo")
            } catch StoreError.conflictingID {}
            do {
                try await store.deleteMemo(id: draft, expected: nil)
                XCTFail("Memo deletion deleted a draft")
            } catch StoreError.invalidTransition {}
            try await store.deleteMemo(id: id, expected: memo.revision)
            let reloaded = try PostStore(file: file)
            let resurrected = try await reloaded.receiveSharedMemo(memo)
            XCTAssertFalse(resurrected)
            let visible = await reloaded.posts
            let shared = await reloaded.sharedMemos()
            XCTAssertEqual(Set(visible.map(\.id)), Set([draft, try XCTUnwrap(requestID)]))
            XCTAssertTrue(shared.isEmpty)
            let raw = try JSONDecoder().decode([Post].self, from: Data(contentsOf: file))
            let marker = try XCTUnwrap(raw.first(where: { $0.id == id }))
            XCTAssertEqual(marker.deletedLocally, true)
            XCTAssertEqual(marker.text, "")
            XCTAssertNil(marker.memo)
            XCTAssertNil(marker.attachmentID)
        }
    }

    func testLegacyMemoDecodesWithoutCustomCategoryOrSourceURL() throws {
        let data = Data(#"{"title":"既存メモ","category":"気づき","reference":"App.swift","line":12,"created":0}"#.utf8)
        let result = try JSONDecoder().decode(MemoFields.self, from: data)
        XCTAssertEqual(result.title, "既存メモ")
        XCTAssertEqual(result.category, .insight)
        XCTAssertEqual(result.reference, "App.swift")
        XCTAssertEqual(result.line, 12)
        XCTAssertNil(result.customCategory)
        XCTAssertNil(result.sourceURL)
    }

    func testCustomCategoryAndSourceURLSurviveStoreRestart() async throws {
        try await withFile { file in
            let store = try PostStore(file: file)
            let id = UUID()
            var fields = MemoFields()
            fields.customCategory = "設計メモ"
            fields.sourceURL = try XCTUnwrap(MemoFields.validatedSourceURL("https://example.com/spec?q=scope#memo"))
            try await store.saveMemo(id: id, body: "設計上の決定", fields: fields, attachmentID: nil)

            let reopened = try PostStore(file: file)
            let posts = await reopened.posts
            XCTAssertEqual(posts.first?.id, id)
            XCTAssertEqual(posts.first?.memo?.customCategory, "設計メモ")
            XCTAssertEqual(posts.first?.memo?.sourceURL, fields.sourceURL)
            XCTAssertNil(posts.first?.memo?.category)
        }
    }

    func testValidatedWebSourceURLs() {
        XCTAssertEqual(
            MemoFields.validatedSourceURL("  https://example.com/spec?q=scope#memo  ")?.absoluteString,
            "https://example.com/spec?q=scope#memo"
        )
        XCTAssertNotNil(MemoFields.validatedSourceURL("http://localhost:8080"))
        for invalid in ["", "  ", "example.com", "https://", "/tmp/file", "file:///tmp/file",
                        "javascript:alert(1)", "https://user:pass@example.com", "https://example.com/a b"] {
            XCTAssertNil(MemoFields.validatedSourceURL(invalid), "Unexpectedly accepted: \(invalid)")
        }
    }

    func testNotebookImportsOnlyCodeInOrderAndPreservesSource() throws {
        let json = #"""
        {"nbformat":4,"cells":[
          {"cell_type":"markdown","source":["Not Python"]},
          {"cell_type":"code","source":["def greet():\n","    print('こんにちは')"],
           "outputs":[{"text":"do not import"}]},
          {"cell_type":"raw","source":["ignored"]},
          {"cell_type":"code","source":["   \n"]},
          {"cell_type":"code","source":"greet()"}
        ]}
        """#
        XCTAssertEqual(
            try NotebookCodeImport.code(from: Data(json.utf8)),
            "def greet():\n    print('こんにちは')\n\ngreet()"
        )
    }

    func testNotebookRejectsMissingOrMalformedCode() {
        for fixture in [#"{"cells":[]}"#, #"{"cells":[{"cell_type":"code","source":"\t\n "}]}"#] {
            XCTAssertThrowsError(try NotebookCodeImport.code(from: Data(fixture.utf8))) {
                XCTAssertEqual($0 as? NotebookCodeImport.ImportError, .noCode)
            }
        }
        for fixture in ["not JSON", "{}", #"{"cells":[{"cell_type":"code","source":[7]}]}"#] {
            XCTAssertThrowsError(try NotebookCodeImport.code(from: Data(fixture.utf8))) {
                XCTAssertEqual($0 as? NotebookCodeImport.ImportError, .invalidNotebook)
            }
        }
    }

    func testNotebookRejectsOversizedInputAndCombinedSource() throws {
        let input = Data(repeating: 0x20, count: NotebookCodeImport.maximumNotebookBytes + 1)
        XCTAssertThrowsError(try NotebookCodeImport.code(from: input)) {
            XCTAssertEqual($0 as? NotebookCodeImport.ImportError, .tooLarge)
        }
        // Both cells fit individually; UTF-8 bytes plus the two-byte separator exceed the final limit.
        let source = String(repeating: "あ", count: NotebookCodeImport.maximumCodeBytes / 6 + 1)
        let combined = try JSONSerialization.data(withJSONObject: [
            "cells": [["cell_type": "code", "source": source], ["cell_type": "code", "source": source]]
        ])
        XCTAssertThrowsError(try NotebookCodeImport.code(from: combined)) {
            XCTAssertEqual($0 as? NotebookCodeImport.ImportError, .tooLarge)
        }
    }

    func testOnlyRequestedQuestionsSurviveRestartWithAnswer() async throws {
        try await withFile { file in
            let store = try PostStore(file: file)
            let draft = try await store.create(.draft, text: "架空の下書き")
            _ = try await store.create(.question, text: "架空の未依頼質問")
            let id = try await store.create(.question, text: "架空の依頼対象")
            do {
                try await store.requestAnswer(for: draft)
                XCTFail("下書きへの依頼を受理した")
            } catch StoreError.invalidTransition {}
            try await store.requestAnswer(for: id)
            let reopened = try PostStore(file: file)
            let processed = try await reopened.processNext { post in
                XCTAssertEqual(post.id, id)
                return "架空の回答"
            }
            XCTAssertEqual(processed, id)
            let result = try PostStore(file: file)
            let posts = await result.posts
            XCTAssertEqual(posts.map(\.answer), [.idle, .idle, .answered("架空の回答")])
            XCTAssertEqual(posts.map(\.sync), [.localOnly, .localOnly, .localOnly])
            let next = try await result.processNext { _ in XCTFail(); return "" }
            XCTAssertNil(next)
        }
    }

    func testReimportFailureAndExplicitRetry() async throws {
        try await withFile { file in
            let id = UUID()
            func receive(_ store: PostStore, _ requested: Bool) async throws {
                try await store.importSample(id: id, kind: .question, text: "架空の質問", requested: requested)
            }
            let store = try PostStore(file: file)
            try await receive(store, false)
            try await receive(store, true)
            try await receive(store, false)
            do {
                try await store.processNext { _ in throw FixtureError.simulatedFailure }
                XCTFail("模擬エラーが呼び出し元に届かなかった")
            } catch FixtureError.simulatedFailure {}
            let reopened = try PostStore(file: file)
            try await receive(reopened, true)
            let failed = await reopened.posts
            XCTAssertEqual(failed.map(\.answer), [.failed])
            let skipped = try await reopened.processNext { _ in XCTFail(); return "" }
            XCTAssertNil(skipped)
            try await reopened.requestAnswer(for: id)
            let retried = try await reopened.processNext { _ in "再試行の回答" }
            XCTAssertEqual(retried, id)
            try await receive(reopened, true)
            try await reopened.requestAnswer(for: id)
            let result = try PostStore(file: file)
            let posts = await result.posts
            XCTAssertEqual(posts.map(\.id), [id])
            XCTAssertEqual(posts.map(\.sync), [.imported])
            XCTAssertEqual(posts.map(\.answer), [.answered("再試行の回答")])
            let next = try await result.processNext { _ in XCTFail(); return "" }
            XCTAssertNil(next)
        }
    }

    func testUnreadableFormatIsPreserved() async throws {
        try await withFile { file in
            let sample = Data("架空の破損データ".utf8)
            try sample.write(to: file)
            XCTAssertThrowsError(try PostStore(file: file))
            XCTAssertEqual(try Data(contentsOf: file), sample)
        }
    }
}

extension PostStoreTests {
    func testProjectResumeAfterReload() async throws {
        try await withFile { url in
            let store = try PostStore(file: url)
            var meta = MemoFields()
            meta.created = Date(timeIntervalSince1970: 1)
            for project in [" dev path ", "Dev Path 2", ""] {
                meta.project = project
                try await store.saveMemo(id: UUID(), body: "Dev Path", fields: meta, attachmentID: nil)
            }
            let days = [
                "2026-12-09": DayLog(text: "summary", next: "unassigned"),
                "2026-12-10": DayLog(tagged: [LogItem(tag: "Dev Path", text: "a", next: "test")]),
                "2026-12-11": DayLog(tagged: [LogItem(tag: "Scope", text: "b"), LogItem(tag: "Dev Path", text: "c"), LogItem(tag: "Empty")])
            ]
            let loaded = try await PostStore(file: url).posts
            let projects = ProjectOverview.collect(posts: loaded, days: days)
            XCTAssertEqual(projects.map(\.name), ["Dev Path", "Scope", "Dev Path 2"])
            XCTAssertEqual(projects.first?.memos.count, 1)
            XCTAssertEqual(projects.first?.entries.map { $0.item.text }, ["c", "a"])
            XCTAssertEqual(projects.first?.nextEntry?.item.next, "test")
            XCTAssertNil(projects.last?.nextEntry)
            XCTAssertTrue(ProjectOverview.collect(posts: [], days: [:]).isEmpty)
        }
    }
}

extension PostStoreTests {
    func testIndependentProjectPlanAndLaunch() throws {
        var library = ProjectLibrary()
        var plan = ProjectPlan(name: "  My Lab ", goal: " 初版 ", steps: [.init(title:"A"), .init(title:"B"), .init(title:" ")])
        let days = ["2026-12-10": DayLog(tagged:[LogItem(tag:"Dev Path", text:"note", next:"from log")])]
        let records = ProjectOverview.collect(posts:[], days:days)
        try library.save(plan, replacing:nil, launch:true, records:records)
        let data = try JSONEncoder().encode(library)
        library = try JSONDecoder().decode(ProjectLibrary.self, from:data)
        XCTAssertEqual(library.launchID, "my lab")
        plan = try XCTUnwrap(library.plan("my lab"))
        XCTAssertEqual(plan.goal, "初版")
        XCTAssertEqual(plan.steps.count, 2)
        XCTAssertEqual(plan.next?.title, "A")
        plan.move(plan.steps[1].id, by:-1)
        XCTAssertEqual(plan.next?.title, "B")
        plan.steps[0].done = true
        XCTAssertEqual(plan.next?.title, "A")
        plan.pinned = true
        try library.save(plan, replacing:"my lab", launch:true, records:records)
        let projects = ProjectOverview.collect(posts:[], days:days, library:library)
        XCTAssertEqual(projects.first?.name,"My Lab")
        XCTAssertEqual(projects.first?.hasRecords,false)
        XCTAssertEqual(projects.last?.action,"from log")
        for name in ["  ", "my LAB", "dev PATH"] {
            XCTAssertThrowsError(try library.save(.init(name:name), replacing:nil, launch:true, records:records))
        }
        try library.save(.init(name:"Dev Path", steps:[.init(title:"manual")]), replacing:"dev path", launch:false, records:records)
        XCTAssertEqual(library.launchID, "my lab")
        XCTAssertEqual(ProjectOverview.collect(posts:[], days:days, library:library).last?.action,"manual")
        XCTAssertThrowsError(try library.save(.init(name:"My Lab"), replacing:"dev path", launch:false, records:records))
        plan.name = "Renamed"
        try library.save(plan, replacing:"my lab", launch:true, records:records)
        XCTAssertEqual(library.launchID, "renamed")
        library.remove("renamed")
        library.remove("dev path")
        XCTAssertNil(library.launchID)
        XCTAssertTrue(ProjectOverview.collect(posts:[], days:days, library:library).isEmpty)
        XCTAssertEqual(ProjectOverview.collect(posts:[],days:days).first?.action,"from log")
    }
}

extension PostStoreTests {
    func testTrashAndDuplicateAcrossLaunches() async throws {
        try await withFile { url in
            let store = try PostStore(file:url)
            let id = UUID(), attachment = UUID()
            var fields = MemoFields()
            fields.title = "A"; fields.attachmentName = "demo"; fields.code = "let a = 1"; fields.pinned = true
            try await store.saveMemo(id:id, body:"a", fields:fields, attachmentID:attachment)
            let other = try await store.duplicate(id)
            XCTAssertNotEqual(other,id)
            let originals = await store.posts
            XCTAssertNil(originals.last?.memo?.pinned)
            let memo = await store.sharedMemos()[0]
            try await store.deleteMemo(id:id, expected:nil)
            let reload = try PostStore(file:url)
            let trash = await reload.trash
            XCTAssertEqual(trash,[originals[0]])
            let imported = try await reload.receiveSharedMemo(memo)
            XCTAssertFalse(imported)
            try await reload.restore(id)
            do { try await reload.restore(id); XCTFail("restored twice") } catch StoreError.unknownPost {}
            let saved = try PostStore(file:url)
            let visible = await saved.posts
            let empty = await saved.trash
            XCTAssertEqual(visible.count,2)
            XCTAssertEqual(visible.last,originals[0])
            XCTAssertTrue(empty.isEmpty)
        }
    }

    func testAliasHistoryAndCompletionLog() throws {
        var library = ProjectLibrary()
        let original = ProjectPlan(name:"Alpha",steps:[.init(title:"step",done:true,priority:.high)])
        try library.save(original,replacing:nil,launch:true,records:[],today:"2026-12-12")
        var plan = try XCTUnwrap(library.plans.first)
        plan.name = "Beta"
        plan.links = ["https://example.org"]; plan.status = .paused
        let records = ["2026-12-10":DayLog(tagged:[LogItem(tag:"Alpha",text:"old")])]
        try library.save(plan,replacing:"alpha",launch:true,records:ProjectOverview.collect(posts:[],days:records))
        let projects = ProjectOverview.collect(posts:[], days:records, library:library)
        XCTAssertEqual(projects.map(\.name),["Beta"])
        XCTAssertEqual(projects.first?.entries.first?.item.text,"old")
        XCTAssertEqual(library.launchID,"beta")
        XCTAssertThrowsError(try library.save(.init(name:"alpha"),replacing:nil,launch:false,records:[]))
        var day = DayLog(text:"keep")
        XCTAssertEqual(day.importCompleted(library.plans,on:"2026-12-11"),0)
        XCTAssertEqual(day.importCompleted(library.plans,on:"2026-12-12"),1)
        day = try JSONDecoder().decode(DayLog.self,from:JSONEncoder().encode(day))
        XCTAssertEqual(day.importCompleted(library.plans,on:"2026-12-12"),0)
        XCTAssertEqual(day.items.first?.tag,"Beta")
        XCTAssertEqual(day.text,"keep")
        plan.links = ["file:///private"]
        XCTAssertThrowsError(try library.save(plan,replacing:"beta",launch:false,records:[]))
        plan.links = nil; plan.startDay = "2026-11-20"; plan.targetDay = "2026-11-10"
        XCTAssertThrowsError(try library.save(plan,replacing:"beta",launch:false,records:[]))
    }
}

extension PostStoreTests {
    func testRestoreFailureDoesNotLoseTrash() async throws {
        try await withFile { url in
            let store = try PostStore(file:url)
            let id = UUID()
            try await store.saveMemo(id:id,body:"safe",fields:MemoFields(),attachmentID:nil)
            try await store.deleteMemo(id:id,expected:nil)
            let safe = url.appendingPathExtension("previous")
            try FileManager.default.moveItem(at:url,to:safe)
            try FileManager.default.createDirectory(at:url,withIntermediateDirectories:false)
            do { try await store.restore(id); XCTFail("write unexpectedly succeeded") } catch {}
            let stillInTrash = await store.trash
            let live = await store.posts
            XCTAssertEqual(stillInTrash.first?.text,"safe")
            XCTAssertTrue(live.isEmpty)
            try FileManager.default.removeItem(at:url)
            try FileManager.default.moveItem(at:safe,to:url)
            try await store.restore(id)
            let restored = try await PostStore(file:url).posts
            XCTAssertEqual(restored.map(\.id),[id])
        }
    }

    func testBuild17PlanAndLocalLaunchStayReadable() throws {
        let bytes = Data(#"{"plans":[{"name":"First","goal":"課題","steps":[{"id":"0866B00B-288D-41B8-9D4B-A6C99D9120A4","title":"done","done":true}],"pinned":true}],"launchID":"first"}"#.utf8)
        var library = try JSONDecoder().decode(ProjectLibrary.self,from:bytes)
        var plan = try XCTUnwrap(library.plan("first"))
        plan.status = .paused
        try library.save(plan,replacing:"first",launch:true,records:[],today:"2026-12-12")
        var day = DayLog()
        XCTAssertEqual(day.importCompleted(library.plans,on:"2026-12-12"),0)
        XCTAssertNil(library.plan("first")?.steps.first?.completedDay)
        XCTAssertEqual(library.launchID,"first")
    }

    func testHundredCompletionsDoNotDuplicateAcrossDays() throws {
        var library = ProjectLibrary()
        for index in 0..<10 {
            let steps = (0..<10).map { ProjectPlan.Step(title:"Task \($0)",done:true) }
            let plan = ProjectPlan(name:"project \(index)",steps:steps)
            try library.save(plan,replacing:nil,launch:false,records:[],today:"2026-12-12")
        }
        var day = DayLog()
        XCTAssertEqual(day.importCompleted(library.plans,on:"2026-12-12"),100)
        XCTAssertEqual(day.importCompleted(library.plans,on:"2026-12-12"),0)
        let records = ["2026-12-12": day]
        XCTAssertEqual(ProjectOverview.collect(posts:[],days:records,library:library).count,10)
        XCTAssertEqual(Set(day.items.map(\.id)).count,100)
        XCTAssertEqual(day.tags.count,10)
    }

    @MainActor func testRejectedPlanLeavesLocalDataUntouched() throws {
        let key = UUID().uuidString
        defer { UserDefaults.standard.removeObject(forKey:key) }
        let plan = ProjectPlan(name:"A",goal:"safe")
        XCTAssertTrue(try PlanArchive.accept(plan,key:key))
        var malformed = ProjectPlan(name:"B")
        malformed.links = ["file:///private/file"]
        XCTAssertThrowsError(try PlanArchive.accept(malformed,key:key))
        let step = ProjectPlan.Step(title:"one")
        malformed.links = nil; malformed.steps = [step,step]
        XCTAssertThrowsError(try PlanArchive.accept(malformed,key:key))
        XCTAssertEqual(try PlanArchive.read(key).plans,[plan])
        var library = try PlanArchive.read(key)
        library.remove("a")
        UserDefaults.standard.set(try JSONEncoder().encode(library),forKey:key)
        XCTAssertFalse(try PlanArchive.accept(plan,key:key))
        XCTAssertTrue(try PlanArchive.read(key).plans.isEmpty)
    }
}

import Foundation

enum SampleError: Error { case failed }
@main struct Smoke {
    static func main() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("devpost-smoke-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = try PostStore(file: file)
        _ = try await store.create(.draft, text: "架空A")
        _ = try await store.create(.question, text: "架空B")
        let id = UUID()
        func receive(_ target: PostStore) async throws {
            try await target.importSample(id: id, kind: .question, text: "架空C", requested: true)
        }
        try await receive(store)
        do {
            _ = try await store.processNext { p in
                precondition(p.id == id)
                throw SampleError.failed
            }
            fatalError("expected failure")
        } catch SampleError.failed {}
        let reopened = try PostStore(file: file)
        try await receive(reopened)
        let failed = await reopened.posts
        precondition(failed.map(\.answer) == [.idle, .idle, .failed])
        try await reopened.requestAnswer(for: id)
        let retried = try await reopened.processNext { _ in "架空の回答" }
        precondition(retried == id)
        try await receive(reopened)
        let final = try PostStore(file: file)
        let posts = await final.posts
        precondition(posts.map(\.answer) == [.idle, .idle, .answered("架空の回答")])
        let next = try await final.processNext { _ in fatalError("duplicate") }
        precondition(next == nil)
        print("PASS")
    }
}

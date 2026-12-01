import XCTest
@testable import TesseraHost
@testable import TesseraKit

/// Lookups the board repeats every few seconds: answers must not change when they are remembered.
final class OriginTitleTests: XCTestCase {
    private func home() throws -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tessera-titles-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent(".codex"), withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    func testCodexTitleIsTheLastNameWrittenAndFollowsTheIndex() throws {
        let home = try home()
        let index = home.appendingPathComponent(".codex/session_index.jsonl")
        XCTAssertNil(OriginTitles.codex("t1", home: home))
        try #"""
        {"id":"t1","thread_name":"First"}
        {"id":"t2","thread_name":"Other"}
        not json
        {"id":"t1","thread_name":""}
        {"id":"t1","thread_name":"Renamed"}
        """#.write(to: index, atomically: true, encoding: .utf8)
        XCTAssertEqual(OriginTitles.codex("t1", home: home), "Renamed")
        XCTAssertEqual(OriginTitles.codex("t2", home: home), "Other")
        XCTAssertNil(OriginTitles.codex("t3", home: home))
        // The index is appended to as threads are named: a remembered read must not hide that.
        let handle = try FileHandle(forWritingTo: index)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n{\"id\":\"t3\",\"thread_name\":\"Late\"}\n".utf8))
        try handle.close()
        XCTAssertEqual(OriginTitles.codex("t3", home: home), "Late")
        XCTAssertEqual(OriginTitles.codex("t1", home: home), "Renamed")
    }

    func testSafeIdsArePlainAsciiOnly() {
        for id in ["a", "local_0f3A-9z", "019a2b3c-4d5e-7f00-8a9b-0c1d2e3f4a5b", String(repeating: "a", count: 128)] {
            XCTAssertTrue(SessionResume.isSafeId(id), id)
        }
        for id in ["", "a b", "a;b", "a/b", "../x", "a$b", "é", "ａ", "a\n", "a.b", String(repeating: "a", count: 129)] {
            XCTAssertFalse(SessionResume.isSafeId(id), id)
        }
    }

    func testRedactingAgainGivesTheSameText() {
        let text = "export API_KEY=abcdef123456 and sk-ant-abcdefghijklmnopqrstuv then plain words"
        let first = Redactor.redact(text)
        XCTAssertFalse(first.contains("abcdef123456"))
        XCTAssertFalse(first.contains("sk-ant-abcdefghijklmnopqrstuv"))
        XCTAssertTrue(first.contains("plain words"))
        XCTAssertEqual(Redactor.redact(text), first)
        XCTAssertEqual(Redactor.redact(""), "")
        XCTAssertEqual(Redactor.redact("nothing secret"), "nothing secret")
    }
}

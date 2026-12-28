import XCTest
@testable import TesseraHost
@testable import TesseraKit

/// Selecting a conversation in an app that has no link to one: its row in the app's own list.
final class ConversationRowsTests: XCTestCase {
    /// A made-up accessibility tree.
    private final class Node: RowNode {
        let role: String?
        let url: URL?
        let children: [Node]
        private(set) var asked = 0
        init(_ role: String?, _ url: String? = nil, _ children: [Node] = []) {
            self.role = role
            self.url = url.flatMap(URL.init(string:))
            self.children = children
        }
        var rowChildren: [Node] { asked += 1; return children }
    }

    private func window(_ pages: Node...) -> Node { Node("AXWindow", nil, [Node("AXGroup", nil, pages)]) }

    func testOnlyAntigravityNamesARow() {
        XCTAssertEqual(AgentApp.antigravity.conversationRow("0a1b2c3d-4e5f-4a6b"), "/c/0a1b2c3d-4e5f-4a6b")
        XCTAssertNil(AgentApp.antigravity.conversationRow("../settings"))
        XCTAssertNil(AgentApp.antigravity.conversationRow(""))
        for app in AgentApp.allCases where app != .antigravity { XCTAssertNil(app.conversationRow("abc")) }
    }

    func testFindsTheRowByItsLinkInTheAppsOwnPage() {
        let wanted = Node("AXLink", "https://127.0.0.1:55394/c/wanted")
        let tree = window(Node("AXWebArea", "https://127.0.0.1:55394/c/other", [
            Node("AXGroup", nil, [Node("AXLink", "https://127.0.0.1:55394/c/other"), Node("AXGroup", nil, [wanted])])
        ]))
        let found = ConversationRows.find("/c/wanted", in: [tree])
        XCTAssertTrue(found.row === wanted)
        XCTAssertTrue(found.listed)
    }

    /// Antigravity has served its interface over https and, from 2.43, over plain http.
    func testTheAppsOwnPageMayBePlainHTTP() {
        let wanted = Node("AXLink", "http://127.0.0.1:63850/c/wanted")
        let stray = Node("AXLink", "http://127.0.0.1:3000/c/wanted")
        let tree = window(Node("AXWebArea", "http://127.0.0.1:63850/c/other?project=p", [stray, wanted]))
        XCTAssertTrue(ConversationRows.find("/c/wanted", in: [tree]).row === wanted)
    }

    /// A page the app is browsing can hold any link at all: only the app's own page counts, and a
    /// browsed page is never walked.
    func testAPageTheAppIsBrowsingIsNotSearched() {
        let foreign = Node("AXWebArea", "https://example.com/c/wanted", [Node("AXLink", "https://example.com/c/wanted")])
        // A local server being previewed is a browsed page too, and so is a stray link out of the app's own.
        let preview = Node("AXWebArea", "http://localhost:3000/", [Node("AXLink", "http://localhost:3000/c/wanted")])
        let own = Node("AXWebArea", "https://127.0.0.1:9/", [Node("AXLink", "http://127.0.0.1:3000/c/wanted")])
        let found = ConversationRows.find("/c/wanted", in: [window(foreign, preview, own)])
        XCTAssertNil(found.row)
        XCTAssertFalse(found.listed)
        XCTAssertEqual(foreign.asked, 0)
        XCTAssertEqual(preview.asked, 0)
    }

    func testAListWithoutTheConversationSaysSo() {
        let tree = window(Node("AXWebArea", "https://127.0.0.1:1/", [
            Node("AXLink", "https://127.0.0.1:1/c/a"), Node("AXLink", "https://127.0.0.1:1/settings"),
            // Only links are rows: text that merely carries the address is not pressed.
            Node("AXStaticText", "https://127.0.0.1:1/c/wanted")
        ]))
        let found = ConversationRows.find("/c/wanted", in: [tree])
        XCTAssertNil(found.row)
        XCTAssertTrue(found.listed)
    }

    func testATreeNotBuiltYetListsNothing() {
        let found = ConversationRows.find("/c/wanted", in: [window()])
        XCTAssertNil(found.row)
        XCTAssertFalse(found.listed)
    }

    func testTheWalkIsBounded() {
        let wanted = Node("AXLink", "https://127.0.0.1:1/c/wanted")
        let filler = (0..<50).map { _ in Node("AXGroup") }
        let tree = window(Node("AXWebArea", "https://127.0.0.1:1/", filler + [wanted]))
        XCTAssertNil(ConversationRows.find("/c/wanted", in: [tree], budget: 20).row)
        XCTAssertTrue(ConversationRows.find("/c/wanted", in: [tree], budget: 200).row === wanted)
    }

    func testAnAntigravityConversationCarriesItsRow() throws {
        let transcript = AntigravityAppSessions.Transcript()
        let summary = AntigravityAppSessions.Summary(id: "abc-1", title: "T", folder: "/w", updatedAt: Date(), running: false)
        let session = AntigravityAppSessions.session(summary, transcript: transcript, appRunning: true)
        XCTAssertEqual(session.id, "antigravity:abc-1")
        XCTAssertNil(session.openURL)
        XCTAssertEqual(session.openRow, "/c/abc-1")
    }
}

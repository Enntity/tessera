import XCTest
@testable import TesseraHost
@testable import TesseraKit

/// The order the board shows while it sorts itself, and what dragging and paging do to it.
final class BoardSortTests: XCTestCase {
    @MainActor
    private func board(tiles count: Int) throws -> (Workspace, [String]) {
        #if !DEBUG
        throw XCTSkip("needs a debug build")
        #endif
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("tessera-order-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        setenv("TESSERA_DATA_DIR", dir.path, 1)
        defer { unsetenv("TESSERA_DATA_DIR") }
        let workspace = Workspace()
        let sort = workspace.boardSort
        addTeardownBlock { @MainActor in
            workspace.boardSort = sort
            for id in workspace.order { workspace.close(id) }
        }
        workspace.boardSort = .recent
        let ids = (0..<count).compactMap { _ in workspace.launch(command: "cat", cwd: dir.path) }
        XCTAssertEqual(ids.count, count)
        workspace.collapse()
        return (workspace, ids)
    }

    /// Going to a tile in another tab goes to that tab, and keeps a filter that doesn't hide it.
    @MainActor
    func testSelectingATileElsewhereGoesToItsTab() throws {
        let (workspace, ids) = try board(tiles: 3)
        let (inTab, inOther, unfiled) = (ids[0], ids[1], ids[2])
        let tab = workspace.createGroup(named: "Zqxj", with: inTab), other = workspace.createGroup(named: "Wvkp", with: inOther)
        workspace.filter = .group(other)
        // Typed text finds a tile by its tab's name too: this filter shows the first tab's tile.
        workspace.query.text = "Zqxj"
        workspace.select(inTab)
        XCTAssertEqual(workspace.filter, .group(tab))
        XCTAssertEqual(workspace.query.text, "Zqxj", "the filter still shows it")
        XCTAssertEqual(workspace.selectedId, inTab)
        // A tile in no tab is under All, and a filter that hides it is cleared.
        workspace.select(unfiled)
        XCTAssertEqual(workspace.filter, .all)
        XCTAssertTrue(workspace.query.isEmpty)
        // A filter that hides a tile in the tab on view is cleared, and the tab stays.
        workspace.filter = .group(tab)
        workspace.query.text = "Wvkp"
        workspace.select(inTab)
        XCTAssertEqual(workspace.filter, .group(tab))
        XCTAssertTrue(workspace.query.isEmpty)
    }

    @MainActor
    func testInstalledAppsAreReadAgain() throws {
        let (workspace, _) = try board(tiles: 0)
        workspace.refreshInstalledApps { $0 == .codex }
        XCTAssertEqual(workspace.installedApps, [.codex])
        workspace.refreshInstalledApps { _ in false }
        XCTAssertEqual(workspace.installedApps, [])
    }

    /// Dragging a tile while the board sorts itself starts from the order on screen: only the
    /// dragged tile moves.
    @MainActor
    func testTheFirstDragKeepsTheOrderOnScreen() throws {
        let (workspace, ids) = try board(tiles: 4)
        workspace.open(ids[1])
        workspace.collapse()
        let shown = workspace.tabIds
        XCTAssertEqual(shown.first, ids[1], "the tile just opened leads a board sorted by recent use")
        XCTAssertNotEqual(shown, workspace.order)
        workspace.move(shown[3], before: shown[1])
        XCTAssertEqual(workspace.boardSort, .manual)
        XCTAssertEqual(workspace.tabIds, [shown[0], shown[3], shown[1], shown[2]])
    }

    /// Paging through open tiles goes on from each one: it must not reorder the board under itself.
    @MainActor
    func testPagingLeavesTheOrderAlone() throws {
        let (workspace, ids) = try board(tiles: 4)
        workspace.open(ids[2])
        let shown = workspace.tabIds
        XCTAssertEqual(shown.first, ids[2])
        workspace.open(shown[1], paging: true)
        XCTAssertEqual(workspace.expandedId, shown[1])
        XCTAssertEqual(workspace.tabIds, shown)
        workspace.open(shown[2], paging: true)
        XCTAssertEqual(workspace.tabIds, shown)
        // Opening one outright still brings it to the front.
        workspace.open(shown[3])
        XCTAssertEqual(workspace.tabIds.first, shown[3])
    }
}

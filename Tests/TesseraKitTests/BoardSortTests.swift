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

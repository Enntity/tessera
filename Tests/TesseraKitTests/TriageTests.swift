import XCTest
@testable import TesseraKit

private func tile(_ id: String, _ activity: TileActivity = .idle, attention: Bool = false, age: TimeInterval = 0,
                  kind: TileKind = .terminal, flavor: AgentFlavor = .shell, title: String? = nil, folder: String = "",
                  detail: String? = nil) -> TileInfo {
    TileInfo(id: id, kind: kind, flavor: flavor, title: title ?? id, subtitle: folder, activity: activity, attention: attention,
             lastActivityAt: Date(timeIntervalSince1970: age), detail: detail)
}

/// ⌘J, the HUD counters, the palette and the phone all visit waiting tiles in one order.
final class AttentionQueueTests: XCTestCase {
    func testQuestionsThenFailuresThenResultsOldestFirst() {
        let tiles = [tile("done-old", .done, attention: true, age: 1), tile("failed", .failed, attention: true, age: 40),
                     tile("ask-new", .needsInput, attention: true, age: 30), tile("ask-old", .needsInput, age: 20),
                     tile("working", .working, attention: true, age: 2), tile("failed-seen", .failed, age: 3), tile("idle", age: 4)]
        XCTAssertEqual(tiles.attentionQueue().map(\.id), ["ask-old", "ask-new", "failed", "done-old"])
        XCTAssertEqual([TileInfo]().attentionQueue(), [])
    }

    func testNextMovesOnFromATileTheUserHasSeen() {
        let ask = tile("ask", .needsInput, age: 50), ask2 = tile("ask2", .needsInput, attention: true, age: 60)
        let failed = tile("failed", .failed, attention: true, age: 20), done = tile("done", .done, attention: true, age: 30)
        let tiles = [done, ask2, failed, ask]
        XCTAssertEqual(tiles.next(after: nil), "ask")
        // On a question already seen (put off, or opened in its app) it moves on, and round again after the last.
        XCTAssertEqual(tiles.next(after: ask), "ask2")
        XCTAssertEqual([ask].next(after: ask), "ask")
        // A tile that is only selected, not yet seen, isn't passed over: the most pressing comes first.
        XCTAssertEqual(tiles.next(after: failed), "ask")
        XCTAssertEqual(tiles.next(after: tile("elsewhere")), "ask")
        XCTAssertNil([TileInfo]().next(after: ask))
        // Tiles that aren't waiting (the working counter's) go oldest first.
        XCTAssertEqual([tile("w2", .working, age: 9), tile("w1", .working, age: 5)].next(after: nil), "w1")
    }

    func testNextGoesOnFromATileThatStoppedWaitingWhenItWasOpened() {
        let ask = tile("ask", .needsInput, age: 50), failed = tile("failed", .failed, attention: true, age: 20)
        let done = tile("done", .done, attention: true, age: 30)
        // Opening the failure marked it seen, so it left the queue: its old place still says what is next.
        XCTAssertEqual([ask, done].next(after: failed), "done")
        XCTAssertEqual([ask].next(after: done), "ask")
    }

    /// The palette's highlight: rows that arrive above it (Accord results) don't move it to another row.
    func testAListSelectionStaysOnItsRow() {
        let rows = ["tile-a", "run", "search"]
        XCTAssertEqual(rows.selectionIndex(of: nil), 0)
        XCTAssertEqual(rows.selection(moving: nil, by: 1), "run")
        let arrived = ["tile-a", "shared-1", "shared-2", "run", "search"]
        XCTAssertEqual(arrived.selectionIndex(of: "run"), 3)
        XCTAssertEqual(arrived.selection(moving: "run", by: -1), "shared-2")
        XCTAssertEqual(arrived.selection(moving: "search", by: 1), "search")
        XCTAssertEqual(arrived.selection(moving: "tile-a", by: -1), "tile-a")
        // A row that left (the query changed under it) falls back to the first.
        XCTAssertEqual(rows.selectionIndex(of: "shared-1"), 0)
        XCTAssertNil([String]().selection(moving: "run", by: 1))
    }

    func testEveryWaitingTileSaysWhy() {
        XCTAssertEqual(tile("q", .needsInput, detail: "Allow command: rm -rf build/ ?").reason, "Allow command: rm -rf build/ ?")
        XCTAssertEqual(tile("f", .failed, detail: "exit 1").reason, "exit 1")
        // With nothing of its own to say, its state says it.
        XCTAssertEqual(tile("q", .needsInput).reason, "Waiting for an answer")
        XCTAssertEqual(tile("f", .failed).reason, "Failed")
        XCTAssertEqual(tile("d", .done, attention: true).reason, "Finished")
    }

    func testTheLaneLinePrefersTheTilesOwnWordsForQuestionsAndFailures() {
        // A question or failure speaks for itself even where the steward has more to say.
        var ask = tile("q", .needsInput, detail: "Allow rm -rf build/ ?")
        ask.needs = "Approve or deny the cleanup"
        ask.summary = "cleaning up build products"
        XCTAssertEqual(ask.laneLine, "Allow rm -rf build/ ?")
        var failed = tile("f", .failed, detail: "exit 1")
        failed.needs = "Restart the tests"
        XCTAssertEqual(failed.laneLine, "exit 1")
        XCTAssertEqual(tile("q2", .needsInput).laneLine, "Waiting for an answer")

        // A result reads: what to do with it, then what it did, then its own last line.
        var done = tile("d", .done, attention: true, detail: "132 tests passed")
        done.summary = "finished the suite"
        done.needs = "Read the failures before merging"
        XCTAssertEqual(done.laneLine, "Read the failures before merging")
        done.needs = nil
        XCTAssertEqual(done.laneLine, "finished the suite")
        done.summary = nil
        XCTAssertEqual(done.laneLine, "132 tests passed")
        XCTAssertEqual(tile("d2", .done, attention: true).laneLine, "Finished")
        // With the tile's own text at hand, a quiet result still says what it ended on.
        let quiet = tile("d3", .done, attention: true)
        XCTAssertEqual(quiet.laneLine(shown: "All 132 tests passed in 3.1s\n \n"), "All 132 tests passed in 3.1s")
        XCTAssertEqual(quiet.laneLine(shown: "  \n"), "Finished")
        XCTAssertEqual(quiet.laneLine(shown: "132 tests passed\nWorked for 2m\nAsk Codex to do anything\nGPT-6 High · /work\n? for shortcuts����"), "132 tests passed")
        XCTAssertEqual(quiet.laneLine(shown: "Fusion · Claude Opus · bypass permissions\nEnter:send | Shift+Tab:mode\n❯"), "Finished")
    }

    func testTriageStandsWhereTheLeavingItemWas() {
        // The item being looked at left mid-list: the one now in its place is next.
        XCTAssertEqual(["a", "b", "c"].triageIndex(afterLeaving: 1), 1)
        // It was last: clamp to the new end.
        XCTAssertEqual(["a", "b"].triageIndex(afterLeaving: 2), 1)
        // The queue emptied: nothing to look at.
        XCTAssertNil([String]().triageIndex(afterLeaving: 0))
        // Stepping by hand wraps at both ends.
        XCTAssertEqual(["a", "b", "c"].triageIndex(from: 2, by: 1), 0)
        XCTAssertEqual(["a", "b", "c"].triageIndex(from: 0, by: -1), 2)
        XCTAssertEqual(["a", "b", "c"].triageIndex(from: 1, by: -1), 0)
    }

    func testBoardStateCountsEachTileUnderItsOwnState() {
        let state = BoardState([tile("w", .working, attention: true), tile("q", .needsInput, attention: true, age: 9),
                                tile("seen", .needsInput, age: 5), tile("d", .done, attention: true), tile("f", .failed, attention: true),
                                tile("f-seen", .failed), tile("i")])
        XCTAssertEqual(state.working, ["w"])
        XCTAssertEqual(state.needsInput, ["q", "seen"])
        XCTAssertEqual(state.failed, ["f"])
        XCTAssertEqual(state.done, ["d"])
        XCTAssertEqual(state.queue, ["seen", "q", "f", "d"])
        XCTAssertEqual(state.needsUser, ["q", "seen", "f", "d"])
        // A tab's dot shows the most pressing state among its tiles.
        XCTAssertEqual(state.waiting(in: ["d", "f", "i"]), .failed)
        XCTAssertEqual(state.waiting(in: ["d", "q"]), .needsInput)
        XCTAssertNil(state.waiting(in: ["w", "i", "f-seen"]))
    }

    /// The Dock badge and the lane's header show one number: what is asking or has failed. Results
    /// to look over wait, they don't call.
    func testCallingCountsQuestionsAndFailuresNotResults() {
        let state = BoardState([tile("q", .needsInput), tile("f", .failed, attention: true), tile("seen", .failed),
                                tile("d", .done, attention: true), tile("w", .working)])
        XCTAssertEqual(state.calling, 2)
        XCTAssertEqual(BoardState().calling, 0)
    }

    /// A click answers its row, which leaves; the next row slides under the pointer and the
    /// second click of a double-click must not answer that one too. Keys are never held back.
    func testTheAnswerShieldHoldsBackOnlyAStrayClick() {
        let start = Date(timeIntervalSince1970: 100)
        var shield = AnswerShield()
        XCTAssertTrue(shield.allows("a", byPointer: true, at: start, within: 0.5))
        XCTAssertFalse(shield.allows("b", byPointer: true, at: start.addingTimeInterval(0.2), within: 0.5))
        XCTAssertTrue(shield.allows("a", byPointer: true, at: start.addingTimeInterval(0.3), within: 0.5), "the same row again is meant")
        XCTAssertTrue(shield.allows("b", byPointer: false, at: start.addingTimeInterval(0.4), within: 0.5), "a key is meant")
        XCTAssertTrue(shield.allows("c", byPointer: true, at: start.addingTimeInterval(1), within: 0.5))
    }

    /// A tile that is never a result to review — the overseer, whose card stands for it — leaves
    /// `done` and the queue; the other tiles are untouched.
    func testWithoutReviewTakesOnlyADoneTileOutOfTheQueue() {
        var state = BoardState([tile("over", .done, attention: true), tile("d", .done, attention: true),
                                tile("q", .needsInput, attention: true), tile("w", .working, attention: true)])
        state.withoutReview(of: "over")
        XCTAssertEqual(state.done, ["d"])
        XCTAssertEqual(state.needsInput, ["q"])
        XCTAssertEqual(state.queue, ["q", "d"])
        XCTAssertEqual(state.needsUser, ["q", "d"])
        // Asking or failed, it still counts and is visited (⌘J and triage lead to it).
        var asking = BoardState([tile("over", .needsInput, attention: true)])
        asking.withoutReview(of: "over")
        XCTAssertEqual(asking.needsInput, ["over"])
        XCTAssertEqual(asking.queue, ["over"])
        var failed = BoardState([tile("over", .failed, attention: true)])
        failed.withoutReview(of: "over")
        XCTAssertEqual(failed.failed, ["over"])
        XCTAssertEqual(failed.queue, ["over"])
        // No id, or one not waiting as done, is a no-op.
        var idle = BoardState([tile("over")])
        idle.withoutReview(of: "over")
        idle.withoutReview(of: nil)
        idle.withoutReview(of: "absent")
        XCTAssertTrue(idle.queue.isEmpty)
    }
}

/// ⌘K finds tiles by title, folder, tab and state; the best match leads, so ⏎ jumps to it.
final class TileSearchTests: XCTestCase {
    private func found(_ query: String, _ candidates: [TileSearch.Candidate]) -> [String] {
        TileSearch.rank(query, candidates).map(\.tile.id)
    }

    func testTitleBeatsFolderBeatsTabBeatsState() {
        let candidates = [
            TileSearch.Candidate(tile: tile("state", .failed, title: "build")),
            TileSearch.Candidate(tile: tile("tab", title: "notes"), tab: "Failed experiments"),
            TileSearch.Candidate(tile: tile("folder", title: "shell", folder: "~/src/failed-run")),
            TileSearch.Candidate(tile: tile("inside", title: "an unfailed run")),
            TileSearch.Candidate(tile: tile("word", title: "the failed deploy")),
            TileSearch.Candidate(tile: tile("prefix", title: "Failed deploy")),
            TileSearch.Candidate(tile: tile("other", title: "tessera", folder: "~/src/tessera"))
        ]
        XCTAssertEqual(found("failed", candidates), ["prefix", "word", "inside", "folder", "tab", "state"])
        XCTAssertEqual(found("FAIL", candidates).first, "prefix")
        XCTAssertEqual(TileSearch.match("dep", in: "Failed deploy"), 1)
        XCTAssertEqual(TileSearch.match("ploy", in: "Failed deploy"), 2)
        XCTAssertNil(TileSearch.match("x", in: "Failed deploy"))
    }

    func testEveryWordMustMatchSomewhere() {
        let candidates = [
            TileSearch.Candidate(tile: tile("a", .needsInput, title: "api server", folder: "~/src/shop"), tab: "Work"),
            TileSearch.Candidate(tile: tile("b", title: "api client", folder: "~/src/blog"))
        ]
        XCTAssertEqual(found("api shop", candidates), ["a"])
        XCTAssertEqual(found("api work needs", candidates), ["a"])
        XCTAssertEqual(found("api server", candidates), ["a"])
        XCTAssertEqual(found("api nothing", candidates), [])
        XCTAssertEqual(found("  ", candidates), [])
    }

    func testATileIsFoundByWhatItAsksAndWhatItShows() {
        let candidates = [
            TileSearch.Candidate(tile: tile("screen", title: "shell"), text: "$ npm test\n PASS tests/auth.test.ts"),
            TileSearch.Candidate(tile: tile("asks", .needsInput, title: "deploy", detail: "Allow command: rm -rf build/ ?")),
            TileSearch.Candidate(tile: tile("title", title: "auth flow")),
            TileSearch.Candidate(tile: tile("other", title: "notes"))
        ]
        // The title leads, then the folder, what it asks, its tab, its state, and last what is on it.
        XCTAssertEqual(found("auth", candidates), ["title", "screen"])
        XCTAssertEqual(found("allow", candidates), ["asks"])
        XCTAssertEqual(found("deploy build", candidates), ["asks"])
        XCTAssertEqual(found("shell pass", candidates), ["screen"])
        XCTAssertNil(TileSearch.score(" ", candidates[0]))
        XCTAssertEqual(TileSearch.score("needs", candidates[1]), 6)
    }

    func testWhereTheWordsAreInATitle() {
        func lit(_ query: String, _ title: String) -> [String] { TileSearch.ranges(of: query, in: title).map { String(title[$0]) } }
        XCTAssertEqual(lit("auth", "Refactor auth flow"), ["auth"])
        XCTAssertEqual(lit("AUTH", "Auth: reauthorise"), ["Auth", "auth"])
        XCTAssertEqual(lit("flow auth", "Refactor auth flow"), ["auth", "flow"])
        // Words that run into each other light up as one.
        XCTAssertEqual(lit("refac actor", "Refactor auth flow"), ["Refactor"])
        XCTAssertEqual(lit("api", "Refactor auth flow"), [])
        XCTAssertEqual(lit("", "Refactor auth flow"), [])
    }

    func testEqualMatchesPutTheBoardBeforeHiddenAndTheLatestFirst() {
        let candidates = [
            TileSearch.Candidate(tile: tile("hidden", age: 90, title: "deploy notes"), hidden: true),
            TileSearch.Candidate(tile: tile("old", age: 10, title: "deploy staging")),
            TileSearch.Candidate(tile: tile("new", age: 50, title: "deploy prod"))
        ]
        XCTAssertEqual(found("deploy", candidates), ["new", "old", "hidden"])
    }
}

/// The filter field and its chips narrow the board in place, within the tab being viewed.
final class BoardQueryTests: XCTestCase {
    private let tiles = [
        tile("shell"),
        tile("claude-asks", .needsInput, flavor: .claude, title: "auth flow"),
        tile("claude-app", .working, kind: .agentSession, flavor: .claudeDesktop, title: "auth docs"),
        tile("codex", .working, flavor: .codex),
        tile("codex-done", .done, attention: true, kind: .agentSession, flavor: .codexDesktop),
        tile("dsh", kind: .agentSession, flavor: .dsh),
        tile("page", kind: .browser, flavor: .web, title: "auth provider docs")
    ]
    private var ids: [String] { tiles.map(\.id) }
    private var holdings: BoardQuery.Holdings { BoardQuery.holdings(of: tiles) }

    private func shown(_ query: BoardQuery) -> [String] {
        query.narrow(ids, found: query.find(in: tiles.map { TileSearch.Candidate(tile: $0) }), holdings: holdings)
    }

    func testEachChipHoldsItsOwnTiles() {
        XCTAssertEqual(holdings[.needsYou], ["claude-asks", "codex-done"])
        XCTAssertEqual(holdings[.working], ["claude-app", "codex"])
        XCTAssertEqual(holdings[.terminals], ["shell", "claude-asks", "codex"])
        XCTAssertEqual(holdings[.claude], ["claude-asks", "claude-app"])
        XCTAssertEqual(holdings[.codex], ["codex", "codex-done"])
        XCTAssertEqual(holdings[.dsh], ["dsh"])
        XCTAssertEqual(holdings[.web], ["page"])
        XCTAssertEqual(BoardQuery.Chip.allCases.map(\.label), ["Needs you", "Working", "Terminals", "Claude", "Codex", "dsh", "ZCode", "Antigravity", "Jobs", "Web"])
    }

    func testAnEmptyQueryShowsEverythingInOrder() {
        XCTAssertTrue(BoardQuery().isEmpty)
        XCTAssertTrue(BoardQuery(text: "  ").isEmpty)
        XCTAssertNil(BoardQuery(text: "  ").find(in: []))
        XCTAssertEqual(shown(BoardQuery()), ids)
    }

    func testChipsOfOneSortWidenAndTheTwoSortsNarrow() {
        XCTAssertEqual(shown(BoardQuery(chips: [.claude, .codex])), ["claude-asks", "claude-app", "codex", "codex-done"])
        XCTAssertEqual(shown(BoardQuery(chips: [.needsYou, .working])), ["claude-asks", "claude-app", "codex", "codex-done"])
        XCTAssertEqual(shown(BoardQuery(chips: [.claude, .working])), ["claude-app"])
        XCTAssertEqual(shown(BoardQuery(chips: [.terminals, .web, .needsYou])), ["claude-asks"])
        // A chip that holds nothing shows nothing, but for the tile that is open.
        XCTAssertEqual(BoardQuery(chips: [.dsh]).narrow(ids, found: nil, holdings: [:]), [])
        XCTAssertEqual(BoardQuery(chips: [.dsh]).narrow(ids, found: nil, holdings: [:], keeping: "page"), ["page"])
    }

    func testTextNarrowsWithTheChipsAndKeepsTheBoardsOrder() {
        XCTAssertEqual(shown(BoardQuery(text: "auth")), ["claude-asks", "claude-app", "page"])
        XCTAssertEqual(shown(BoardQuery(text: "auth docs", chips: [.claude])), ["claude-app"])
        XCTAssertEqual(shown(BoardQuery(text: "nothing like it")), [])
        // The tab being viewed narrows first: only its tiles are there to find.
        let query = BoardQuery(text: "auth")
        XCTAssertEqual(query.narrow(["page", "shell"], found: query.find(in: tiles.map { TileSearch.Candidate(tile: $0) }), holdings: holdings), ["page"])
    }

    func testAChipCountsWhatItWouldShowAmongTheOtherSortAndTheText() {
        func count(_ chip: BoardQuery.Chip, _ query: BoardQuery) -> Int {
            query.count(chip, in: ids, found: query.find(in: tiles.map { TileSearch.Candidate(tile: $0) }), holdings: holdings)
        }
        XCTAssertEqual(count(.claude, BoardQuery()), 2)
        XCTAssertEqual(count(.working, BoardQuery()), 2)
        // Its own sort doesn't change a chip's number; the other sort and the text do.
        XCTAssertEqual(count(.claude, BoardQuery(chips: [.codex])), 2)
        XCTAssertEqual(count(.claude, BoardQuery(chips: [.working])), 1)
        XCTAssertEqual(count(.working, BoardQuery(chips: [.claude, .codex])), 2)
        XCTAssertEqual(count(.web, BoardQuery(text: "auth")), 1)
        XCTAssertEqual(count(.codex, BoardQuery(text: "auth")), 0)
    }
}

final class TileHistoryTests: XCTestCase {
    private struct Closed: Identifiable, Equatable {
        var id: String
        var note = ""
    }

    func testRecentlyClosedKeepsTheLatestNewestFirst() {
        var closed = RecentlyClosed<Closed>(limit: 3)
        for id in ["a", "b", "c", "d"] { closed.push(Closed(id: id)) }
        XCTAssertEqual(closed.tiles.map(\.id), ["d", "c", "b"])
        // Closed again, a tile has one record: the new one.
        closed.push(Closed(id: "b", note: "again"))
        XCTAssertEqual(closed.tiles, [Closed(id: "b", note: "again"), Closed(id: "d"), Closed(id: "c")])
        XCTAssertEqual(closed.take("d"), Closed(id: "d"))
        XCTAssertNil(closed.take("d"))
        XCTAssertEqual(closed.tiles.map(\.id), ["b", "c"])
        XCTAssertEqual(RecentlyClosed([Closed(id: "x"), Closed(id: "y")], limit: 1).tiles.map(\.id), ["x"])
    }

    func testControlTabGoesBackToTheTileOpenedBefore() {
        var opened = OpenHistory()
        XCTAssertNil(opened.previous(from: "a") { _ in true })
        for id in ["a", "b", "c", "b"] { opened.note(id) }
        XCTAssertEqual(opened.ids, ["b", "c", "a"])
        // A toggle: from the open tile to the one before, and back.
        XCTAssertEqual(opened.previous(from: "b") { _ in true }, "c")
        XCTAssertEqual(opened.previous(from: "c") { _ in true }, "b")
        // On the board with none of them open, it is the last one opened; closed tiles are passed over.
        XCTAssertEqual(opened.previous(from: nil) { _ in true }, "b")
        XCTAssertEqual(opened.previous(from: "b") { $0 != "c" }, "a")
    }
}

final class BoardCommandTests: XCTestCase {
    private func targets(_ command: BoardCommand, suspended: Set<String> = []) -> [String] {
        let tiles = [tile("unseen", .done, attention: true), tile("asking", .needsInput), tile("exited", .exited), tile("down", .exited),
                     tile("failed", .failed, attention: true), tile("shell"), tile("page", kind: .browser),
                     tile("chat", kind: .agentSession), tile("chat-busy", .working, kind: .agentSession)]
        return tiles.filter { command.applies(to: $0, suspended: suspended.contains($0.id)) }.map(\.id)
    }

    func testEachCommandPicksItsOwnTiles() {
        // Questions too: dismissed, as much as results are seen.
        XCTAssertEqual(targets(.markAllSeen), ["unseen", "asking", "failed"])
        // A terminal the user shut down is kept for Resume, not swept away.
        XCTAssertEqual(targets(.closeExited, suspended: ["down"]), ["exited"])
        XCTAssertEqual(targets(.restartFailed), ["failed"])
        XCTAssertEqual(targets(.hideIdle), ["chat"])
        XCTAssertEqual(targets(.resumeAll, suspended: ["down"]), ["down"])
        XCTAssertEqual(targets(.shutDownAll, suspended: ["down"]), ["unseen", "asking", "exited", "failed", "shell"])
        // Hidden conversations aren't among the board's tiles.
        XCTAssertEqual(targets(.showHidden), [])
        XCTAssertEqual(BoardCommand.allCases.filter(\.everyTab), [.shutDownAll, .resumeAll])
    }
}

final class WatchDockTests: XCTestCase {
    func testHoldsTwoAndTheOldestMakesRoom() {
        var dock = WatchDock()
        XCTAssertNil(dock.add("a"))
        XCTAssertNil(dock.add("b"))
        // Docked again, a tile stays where it is.
        XCTAssertNil(dock.add("a"))
        XCTAssertEqual(dock.ids, ["a", "b"])
        XCTAssertEqual(dock.add("c"), "a")
        XCTAssertEqual(dock.ids, ["b", "c"])
        XCTAssertTrue(dock.remove("b"))
        XCTAssertFalse(dock.remove("b"))
        XCTAssertEqual(dock.ids, ["c"])
    }

    func testASavedDockIsReadWithinItsLimits() {
        XCTAssertEqual(WatchDock(["a", "a", "b", "c"]).ids, ["a", "b"])
        XCTAssertEqual(WatchDock().ids, [])
    }

    private func columns(_ width: CGFloat, dock: CGFloat? = 460, lane: Bool = true, accounts: Bool = true) -> BoardColumns {
        BoardColumns(width: width, lane: lane ? 220 : nil, accounts: accounts ? 290 : nil, dock: dock, dockMin: 320, boardMin: 300)
    }

    func testTheDockKeepsTheBoardItsRoom() {
        let wide = columns(1680)
        XCTAssertEqual([wide.lane, wide.accounts], [true, true])
        XCTAssertEqual(wide.dock, 460)
        XCTAssertEqual(wide.dockMax, 870)
        // No narrower than it reads, no wider than leaves the board its room.
        XCTAssertEqual(columns(1680, dock: 100).dock, 320)
        XCTAssertEqual(columns(1680, dock: 2000).dock, 870)
        XCTAssertEqual(columns(1270).dock, 460)
        XCTAssertEqual(columns(1200).dock, 390)
        // Nothing docked: no dock, and the columns are the user's.
        XCTAssertEqual(columns(900, dock: nil), columns(5000, dock: nil))
        XCTAssertNil(columns(900, dock: nil).dock)
    }

    func testInASmallWindowTheOtherColumnsMakeWay() {
        // The accounts first, then the lane.
        let small = columns(1100)
        XCTAssertEqual([small.lane, small.accounts], [true, false])
        XCTAssertEqual(small.dock, 460)
        let smaller = columns(800)
        XCTAssertEqual([smaller.lane, smaller.accounts], [false, false])
        XCTAssertEqual(smaller.dock, 460)
        // Columns the user has closed have nothing to give.
        XCTAssertEqual(columns(900, lane: false).dock, 460)
        XCTAssertEqual(columns(900, lane: false).accounts, false)
        // Smaller than both need, dock and board share.
        XCTAssertEqual(columns(500, lane: false, accounts: false).dock, 250)
        XCTAssertEqual(columns(0, lane: false, accounts: false).dock, 0)
    }
}

final class BoardDensityTests: XCTestCase {
    func testStepsStopAtTheEnds() {
        let standard = BoardDensity.standard
        XCTAssertEqual(standard.minTileWidth, 230)
        XCTAssertGreaterThan(try XCTUnwrap(standard.stepped(by: 1)).minTileWidth, 230)
        XCTAssertLessThan(try XCTUnwrap(standard.stepped(by: -1)).minTileWidth, 230)
        XCTAssertNil(BoardDensity(rawValue: 0).stepped(by: -1))
        XCTAssertNil(BoardDensity(rawValue: BoardDensity.widths.count - 1).stepped(by: 1))
        // A step saved by another build is read as the nearest there is.
        XCTAssertEqual(BoardDensity(rawValue: 99).minTileWidth, BoardDensity.widths.last)
        XCTAssertEqual(BoardDensity(rawValue: -3).minTileWidth, BoardDensity.widths.first)
    }

    /// A step down shows at least as many tiles at once, and a step up never more.
    func testSmallerTilesShowMoreOfTheBoard() {
        let board = CGSize(width: 1100, height: 850)
        let shown = BoardDensity.widths.indices.map { step -> Int in
            let grid = GridLayout.fit(count: 40, in: board, minTileWidth: BoardDensity(rawValue: step).minTileWidth)
            let rows = Int((board.height + grid.spacing) / (grid.tileSize.height + grid.spacing))
            return min(40, grid.columns * rows)
        }
        XCTAssertEqual(shown, shown.sorted(by: >))
        XCTAssertGreaterThan(shown[0], shown[shown.count - 1])
    }
}

final class KeyHintTests: XCTestCase {
    private func keys(_ hints: [KeyHint]) -> [String] { hints.map(\.keys) }

    func testHintsSayHowToLeaveFirst() {
        // A live terminal or page gets Esc itself.
        XCTAssertEqual(keys(KeyHint.panel(tile("t", .working))), ["⌘⏎", "⌘D", "⌘[ ⌘]", "⌘J", "⌘K"])
        XCTAssertEqual(keys(KeyHint.panel(tile("w", kind: .browser))).prefix(2), ["⌘⏎", "⌘L"])
        XCTAssertEqual(keys(KeyHint.panel(tile("d", kind: .agentSession), live: true)).first, "⌘⏎")
        // An ended terminal and a transcript have no use for Esc or ⏎ of their own.
        XCTAssertEqual(KeyHint.panel(tile("t", .failed)).prefix(2), [KeyHint("⏎", "restart"), KeyHint("esc", "board")])
        XCTAssertEqual(KeyHint.panel(tile("t", .exited), suspended: true).first, KeyHint("⏎", "resume"))
        XCTAssertEqual(KeyHint.panel(tile("c", kind: .agentSession), app: "Claude").prefix(2), [KeyHint("esc", "board"), KeyHint("⌘O", "open in Claude")])
        XCTAssertEqual(keys(KeyHint.panel(tile("c", kind: .agentSession))), ["esc", "⌘D", "⌘[ ⌘]", "⌘J", "⌘K"])
    }
}

import AppKit
import SwiftUI
import TesseraHost
import TesseraKit

@main
struct TesseraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    private var model: AppModel { appDelegate.model }

    var body: some Scene {
        WindowGroup("Tessera", id: "board") {
            FillProposal { DashboardView() }
                .environment(model)
                .frame(minWidth: 900, minHeight: 560)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1680, height: 1000)
        .alwaysPresented()
        .commands { BoardCommands(model: model) }

        Settings {
            SettingsView()
                .environment(model)
                .preferredColorScheme(.dark)
        }
    }
}

extension Scene {
    /// The board restores itself, so the system's window restoration only gets in the way: state
    /// saved with no window open (a copy killed mid-run) would bring Tessera back with no board.
    func alwaysPresented() -> some Scene {
        defaultLaunchBehavior(.presented).restorationBehavior(.disabled)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Launched as a bare SwiftPM binary during development, AppKit needs telling we're a real app.
        NSApp.setActivationPolicy(.regular)
        // Agent coordination must start even if macOS delays presenting the board (for example
        // at login or while the screen is locked). A view's onAppear is not an app lifecycle event.
        model.start()
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// App-wide state the views share: the workspace, the remote server, and transient UI state. Every
/// open, new tile, close and hand-off of the keyboard goes through here, whoever asks for it
/// (a click, a shortcut, the palette, a notification, the phone).
@Observable
@MainActor
final class AppModel {
    let workspace = Workspace()
    @ObservationIgnored lazy var server = HostServer(workspace: workspace, open: { [weak self] in self?.open($0) },
                                                     close: { [weak self] in self?.close([$0], fromPhone: true) })
    var showPalette = false {
        didSet {
            if showPalette { showTriage = false; showOverseer = false } else { launchDirectory = nil }
        }
    }
    /// The folder picked in the launcher for what it starts next (see `contextDirectory`); it goes
    /// when the launcher does.
    var launchDirectory: String?
    /// ⇧⌘J: the Needs-you queue one item at a time, from the keyboard; `triageId` is the item shown.
    var showTriage = false {
        didSet { if showTriage { showOverseer = false } }
    }
    /// ⌘O: the overseer's chat panel (see `openOverseer`); its transcript is read faster while it shows.
    var showOverseer = false {
        didSet {
            if showOverseer { showPalette = false; showTriage = false }
            workspace.overseerChat.watching = showOverseer
        }
    }
    var triageId: String?
    var showSidebar = true
    /// The Needs-you lane, as the user left it.
    var showLane = Preferences.store.object(forKey: "tessera.lane") as? Bool ?? true {
        didSet { Preferences.store.set(showLane, forKey: "tessera.lane") }
    }
    /// How small tiles get before the board scrolls, as the user left it (⌘= ⌘- ⌘0).
    private(set) var density = BoardDensity(rawValue: Preferences.store.object(forKey: "tessera.density") as? Int ?? BoardDensity.standard.rawValue) {
        didSet { Preferences.store.set(density.rawValue, forKey: "tessera.density") }
    }
    /// Screenshot-safe: terminals, conversations and pages stay lively but unreadable.
    var privacyMode = Preferences.store.bool(forKey: "tessera.privacy") {
        didSet { Preferences.store.set(privacyMode, forKey: "tessera.privacy") }
    }
    /// The tab Settings shows: set by what leads there, before it opens.
    var settingsTab = SettingsTab.accounts
    /// The "connect an account" sheet in Settings; the sidebar's + opens it directly.
    var showAddAccount = false
    /// The "watch a machine" sheet in Settings → Machines.
    var showAddMachine = false
    var paletteMode: PaletteMode = .all
    /// Bumped to hand the keyboard to the board (see `restoreFocus`).
    private(set) var boardFocus = 0
    /// Bumped to put the cursor in the open web tile's address field (⌘L).
    private(set) var addressFocus = 0
    /// Bumped to put the cursor in the filter field (typing on the board, ⌘F).
    private(set) var filterFocus = 0
    /// The docked tile whose terminal or page has the keyboard, or is being given it. It keeps it
    /// through whatever happens on the board, until the keyboard is sent somewhere else.
    private(set) var keyboardDock: String?
    /// Bumped to hand the keyboard to that tile's panel in the dock.
    private(set) var dockFocus = 0
    /// The filter field has the keyboard, and keeps it while the board changes under it.
    @ObservationIgnored var isFiltering = false
    /// A tile or a tab is being named in a popover: what is typed is the name's.
    @ObservationIgnored var isNaming = false
    #if DEBUG
    /// A scripted Rename… (see `DebugActions`).
    var debugRenaming: String?
    #endif
    /// Holds back a click that lands on the row after the one just answered (see `answer`).
    @ObservationIgnored private var answerShield = AnswerShield()
    #if DEBUG
    /// The lane row a scripted run's pointer rests on (`hover=<title>`): it has no pointer to move.
    var debugHover: String?
    #endif
    /// The last close, while its toast offers to undo it.
    private(set) var closedToast: ClosedToast?
    /// A short-lived note (a queued rename, a refusal), shown where the close toast sits.
    var note: String?
    /// The closes Edit ▸ Undo can still undo, the latest last.
    private var undoMarks: [UndoMark] = []
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var notifier: AttentionNotifier?

    /// ⌘K finds and does anything; ⌘L only opens an address; ⌘N only starts things.
    enum PaletteMode { case all, url, new }

    func start() {
        guard !started else { return }
        started = true
        if handOffToRunningCopy() { return }
        workspace.onLink = { [weak self] url in self?.create { $0.openBrowser(url.absoluteString) } }
        workspace.onAgentClose = { [weak self] id, by in self?.close([id], by: by) }
        workspace.onNote = { [weak self] text in self?.note = text }
        // In privacy mode the steward reads nothing and agents can't read tiles.
        workspace.steward.paused = { [weak self] in self?.privacyMode ?? true }
        workspace.agentTools.privacy = { [weak self] in self?.privacyMode ?? true }
        workspace.start()
        // The brief says what happened since the user last went away from Tessera.
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.workspace.awaySince = Date() }
        }
        // An agent app installed or removed while Tessera ran is found when the user comes back.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.workspace.refreshInstalledApps() }
        }
        reportUnreadableFiles()
        if Preferences.store.bool(forKey: "tessera.remoteEnabled") { server.start() }
        // Record every terminal's folder and conversation, then stop them, so next launch resumes.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.workspace.prepareForQuit() }
        }
        // UNUserNotificationCenter requires an app bundle; a bare `swift run` binary goes without.
        if Bundle.main.bundleIdentifier != nil, !Preferences.isDevelopmentCopy {
            notifier = AttentionNotifier { [weak self] id in self?.openWaiting(id) }
        }
        // The Dock badge and alerts follow the board's attention state.
        observe({ [weak self] in self?.workspace.state }) { [weak self] _ in self?.attentionChanged() }
        #if DEBUG
        startDebugRun()
        #endif
    }

    func setRemote(_ on: Bool) {
        Preferences.store.set(on, forKey: "tessera.remoteEnabled")
        on ? server.start() : server.stop()
    }

    private func attentionChanged() {
        // The lane header's number: what is asking or has failed.
        let waiting = workspace.state.calling
        let badge = waiting > 0 ? "\(waiting)" : nil
        if NSApp.dockTile.badgeLabel != badge { NSApp.dockTile.badgeLabel = badge }
        notifier?.update(with: workspace.announcedTiles)
    }

    // MARK: Open, create, close

    /// One user action is one SwiftUI transaction. Changes split across two (say a plain one, then
    /// an animated one) make SwiftUI redraw in between, and a view redrawn then can miss the second.
    private func act(_ animation: Animation, _ change: () -> Void) {
        withAnimation(animation, change)
        restoreFocus()
    }

    /// ⇧⌘J, the lane's triage button, Board ▸ Triage Needs You: the queue one at a time.
    func openTriage() {
        triageId = workspace.state.queue.first
        guard triageId != nil else { return }
        showTriage = true
    }

    func closeTriage() {
        showTriage = false
        triageId = nil
    }

    /// Opens a tile: in place on the board, or for a Claude or Codex conversation, straight in its
    /// app, landing where the opened tile would have. `inApp: false` shows such a conversation's
    /// transcript in Tessera instead. (Opening anything leaves triage and the overseer's panel.)
    func open(_ id: String, inApp: Bool = true, paging: Bool = false) {
        // The overseer's tile never expands: everywhere it can be opened from lands in its panel
        // (and leaves it showing: only ⌘O puts it away).
        if id == workspace.overseerId { showOverseerPanel(); return }
        act(Style.Motion.zoom) {
            leaveOverlays()
            workspace.open(id, inApp: inApp, nativeAt: appRect(for: id), paging: paging)
            // A docked tile is open where it is: the keyboard goes to it there.
            if workspace.expandedId == nil, workspace.dock.contains(id), keyView(id) != nil { keyboardDock = id }
        }
    }

    /// The lane, triage, ⌘J and notifications lead to what is waiting: the tile, or the linked
    /// session it waits through (see `Workspace.waitingTarget`).
    func openWaiting(_ id: String) {
        let target = workspace.waitingTarget(id)
        open(target.id, inApp: target.inApp)
    }

    /// Where the app's window goes when tile `id` opens in its app (AppKit screen coordinates).
    private func appRect(for id: String) -> CGRect? {
        openedRect(from: tileFrame(id)).flatMap(screenRect(fromWindow:))
    }

    /// Every way of starting a tile ends here: `make` starts it, and it opens at once.
    func create(_ make: (Workspace) -> String?) {
        act(Style.Motion.zoom) {
            leaveOverlays()
            if let id = make(workspace) { workspace.open(id) }
        }
    }

    /// What acts on the board first puts away what covers it (triage, the overseer's panel): a tile
    /// opened or a filter typed behind a scrim is not seen.
    private func leaveOverlays() {
        if showTriage { showTriage = false }
        if showOverseer { showOverseer = false }
    }

    /// Back to the board; the tile stays selected.
    func collapse() {
        act(Style.Motion.zoom) { workspace.collapse() }
    }

    /// Closes tiles (an app conversation: hides it), and offers the way back: a toast, and Undo on
    /// the Edit menu (⌘Z). Every close comes through here. `by` names who asked — the toast says
    /// so when it wasn't the developer.
    func close(_ ids: [String], by: String = "the developer", fromPhone: Bool = false) {
        // A close that would end something asks first: a terminal in the middle of its work (Undo
        // brings back the tile, not the process), or an agent holding shared hardware (the
        // reservation only orphans). An unavailable Accord yields no warning about holds. A close
        // sent from the phone is asked about holds alone, as it always was: a question about the
        // terminal would wait on the Mac with no one there.
        if by == "the developer", let warning = workspace.closeWarning(for: ids, stops: !fromPhone) {
            guard confirm(ids.count == 1 ? "Close this tile?" : "Close \(ids.count) tiles?", warning, button: "Close") else { return }
        }
        act(Style.Motion.standard) {
            let closed = ids.compactMap { workspace.close($0, by: by) }
            guard let first = closed.first else { return }
            let many = first.kind == .agentSession ? "conversations" : "tiles"
            let forWhom = by == "the developer" ? "" : " for \(by.preview(40))"
            closedToast = ClosedToast(ids: closed.map(\.id), text: first.kind.closedLabel + " "
                                      + (closed.count == 1 ? first.title.preview(40) : "\(closed.count) \(many)") + forWhom)
            guard let undo = window?.undoManager else { return }
            let mark = UndoMark(ids: closed.map(\.id), name: first.kind == .agentSession ? "Hide Conversation" : "Close Tile")
            undoMarks.append(mark)
            // Each close is an Undo of its own, however it arrives (a key, a menu, the phone): AppKit
            // would group it with whatever else is registered before the next event.
            undo.groupsByEvent = false
            undo.beginUndoGrouping()
            undo.registerUndo(withTarget: mark) { [weak self] mark in self?.reopen(mark.ids) }
            undo.setActionName(mark.name)
            undo.endUndoGrouping()
            undo.groupsByEvent = true
            pruneUndo()
        }
    }

    func close(_ id: String, by: String = "the developer") { close([id], by: by) }

    /// A warning the user answers before something that can't be taken back; true to go ahead.
    func confirm(_ title: String, _ text: String, button: String) -> Bool {
        #if DEBUG
        // A scripted run has no one to answer.
        if ProcessInfo.processInfo.environment["TESSERA_DEBUG_ACTIONS"] != nil { return true }
        #endif
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Settings and the sidebar: forgets an account, its key with it.
    func removeAccount(_ id: String, named name: String) {
        guard confirm("Remove \(name)?", "Tessera forgets this account and deletes its key from your login Keychain. "
                      + "To see it again, connect it again with the key.", button: "Remove") else { return }
        workspace.usage.remove(id: id)
    }

    /// A tile's menu and the overseer's panel: stops one of an agent's schedules for good.
    func deleteSchedule(_ schedule: AccordSchedule) {
        guard confirm("Delete this schedule?", "\(schedule.line.preview(200))\n\nAccord stops running it, and Tessera can't bring it back: "
                      + "the agent that made it would have to make it again.", button: "Delete") else { return }
        workspace.cancelSchedule(schedule.id)
    }

    /// Brings closed tiles and hidden conversations back to their places (Undo, the toast, ⌘K's
    /// "Reopen …", which also opens the tile).
    func reopen(_ ids: [String], open: Bool = false) {
        act(Style.Motion.zoom) {
            let back = ids.filter { workspace.reopen($0) }
            if open, let id = back.first { workspace.open(id, nativeAt: appRect(for: id)) }
            if let toast = closedToast, !toast.ids.contains(where: isClosed) { closedToast = nil }
            pruneUndo()
        }
    }

    private func isClosed(_ id: String) -> Bool { workspace.recentlyClosed.tiles.contains { $0.id == id } }

    /// An Undo with nothing left to bring back (its tiles are back already, or closed too long ago
    /// to still be kept) leaves the Edit menu.
    private func pruneUndo() {
        undoMarks.removeAll { mark in
            guard !mark.ids.contains(where: isClosed) else { return false }
            window?.undoManager?.removeAllActions(withTarget: mark)
            return true
        }
    }

    /// Edit ▸ Undo (⌘Z), `key` being the window with the keyboard. Whatever has the keyboard undoes
    /// its own typing, and otherwise its window undoes the last close. But SwiftUI's stand-in for
    /// the focused board has no undo manager, which leaves the window's own Undo dead: then the
    /// close is undone here.
    func undo(key: NSWindow?) {
        let responder = key?.firstResponder
        if key === window, responder?.undoManager == nil {
            window?.undoManager?.undo()
        } else {
            responder?.tryToPerform(Selector(("undo:")), with: nil)
        }
    }

    /// What Edit ▸ Undo is called: after the last close still to undo.
    var undoTitle: String { "Undo" + (undoMarks.last.map { " " + $0.name } ?? "") }

    /// The toast goes after a few seconds; Undo stays on the Edit menu.
    func dismiss(_ toast: ClosedToast) {
        if closedToast == toast { withAnimation(Style.Motion.standard) { closedToast = nil } }
    }

    /// A command on many tiles at once, from ⌘K or the Board menu.
    func run(_ command: BoardCommand) {
        let ids = workspace.targets(of: command)
        switch command {
        case .closeExited, .hideIdle: close(ids)
        case .showHidden: reopen(ids)
        case .markAllSeen: ids.forEach(workspace.dismiss)
        case .restartFailed: ids.forEach(workspace.restart)
        case .shutDownAll:
            // One chord stops every agent in every tab: it says so first. (Terminals that have
            // already ended are only marked shut down: there is nothing in them to stop.)
            let running = ids.filter { workspace.terminals[$0]?.isRunning == true }
            guard running.isEmpty || confirm(running.count == 1 ? "Shut down 1 terminal?" : "Shut down \(running.count) terminals?",
                                             Workspace.shutDownWarning(count: running.count, busy: workspace.busyTerminals(among: running).count),
                                             button: "Shut Down") else { return }
            ids.forEach(workspace.shutDown)
        case .resumeAll: ids.forEach(workspace.resume)
        }
    }

    /// Tab clicks, ⌘1…9 and new tabs change the board itself, so an open panel closes first.
    func onBoard(_ change: (Workspace) -> Void) {
        act(Style.Motion.standard) {
            workspace.collapse()
            change(workspace)
        }
    }

    // MARK: The dock and the board's density

    /// ⌘D, Dock and Undock in a tile's menu, and the buttons on the open panel and in the dock.
    /// Docked from its open panel, a tile keeps the keyboard it had there.
    func setDocked(_ id: String, _ docked: Bool) {
        let open = workspace.expandedId == id
        act(open ? Style.Motion.zoom : Style.Motion.standard) {
            if docked, open, keyView(id) != nil { keyboardDock = id }
            workspace.setDocked(id, docked)
        }
    }

    /// The tile ⌘D is about: the one being typed into or looked at, else the selection.
    var dockTarget: String? { workspace.expandedId ?? keyboardDock ?? workspace.selectedId }

    /// Out of the dock and open full size (a Claude or Codex conversation: its transcript).
    func expand(_ id: String) {
        act(Style.Motion.zoom) { workspace.openFromDock(id) }
    }

    /// How wide the user made the dock, or how wide it starts.
    var dockWidth: CGFloat { workspace.dockWidth ?? Style.Metrics.dock }

    /// A docked terminal or page took the keyboard (a click in it), or lost it. The palette only
    /// borrows it.
    func dockKeyboard(_ id: String, has: Bool) {
        if has {
            if keyboardDock != id { keyboardDock = id }
        } else if keyboardDock == id, !showPalette {
            keyboardDock = nil
        }
    }

    /// ⌘= and ⌘-: larger tiles, or more of them on show (nil: the standard size again, ⌘0).
    func stepDensity(by steps: Int?) {
        guard let next = steps.map(density.stepped) ?? .standard, next != density else { return }
        act(Style.Motion.standard) { density = next }
    }

    /// The board's one layout: what is drawn, where a tile opens from, and what the arrow keys walk.
    func grid(count: Int, in size: CGSize) -> TesseraKit.GridLayout {
        GridLayout.fit(count: count, in: size, spacing: Style.Space.gutter, aspect: 16.0 / 10.5, minTileWidth: density.minTileWidth)
    }

    /// ⇧⌘P and the eye in the top bar.
    func togglePrivacy() {
        act(Style.Motion.standard) { privacyMode.toggle() }
    }

    /// ⌘\ and its button in the top bar.
    func toggleSidebar() {
        act(Style.Motion.standard) { showSidebar.toggle() }
    }

    /// ⌥⌘\ and View ▸ Needs You Lane.
    func toggleLane() {
        act(Style.Motion.standard) { showLane.toggle() }
    }

    // MARK: The filter

    /// What the filter field holds: the board narrows as it is typed.
    func filter(text: String) {
        if text != workspace.query.text { onBoard { $0.typeFilter(text) } }
    }

    /// A key typed on the board, and ⌘F: the typing goes on in the filter field.
    func beginFilter(text: String? = nil) {
        isFiltering = true
        keyboardDock = nil
        onBoard {
            leaveOverlays()
            $0.query.text = text ?? $0.query.text
        }
        filterFocus &+= 1
    }

    func toggle(_ chip: BoardQuery.Chip) {
        onBoard { $0.query.chips.formSymmetricDifference([chip]) }
    }

    /// Esc: the whole tab again, and the keyboard back where it was (with nothing to clear, that is
    /// all: a panel left open under the field stays open).
    func clearFilter() {
        isFiltering = false
        if workspace.query.isEmpty { restoreFocus() } else { onBoard { $0.query = BoardQuery() } }
    }

    /// A one-tap answer from the lane or triage, typed into the terminal unopened. Its row leaves
    /// as it is answered and the next one slides under the pointer: a click that lands there
    /// straight after (the second of a double-click) answers nothing. A key is always meant.
    func answer(_ id: String, with answer: QuickAnswer, byPointer: Bool = false) {
        guard answerShield.allows(id, byPointer: byPointer, within: NSEvent.doubleClickInterval) else { return }
        workspace.answer(id, with: answer)
    }

    /// Puts the keyboard where the user is, after anything that took it away (the palette, a
    /// popover, a panel closing): in the open tile's terminal or page, else in the filter field
    /// while it is being typed in, else in the docked tile that had it, else on the board.
    func restoreFocus() {
        DispatchQueue.main.async { [self] in
            guard !showPalette, let window else { return }
            guard let id = workspace.expandedId else {
                if isFiltering { return }
                if let id = keyboardDock, workspace.dock.contains(id), keyView(id) != nil {
                    dockFocus &+= 1
                    return
                }
                toBoard()
                return
            }
            if keyboardDock != nil { keyboardDock = nil }
            // A terminal that isn't running takes no typing: the window keeps the keys, so ⏎
            // and Esc reach its Resume / Restart panel.
            let view = keyView(id)
            window.makeFirstResponder(view?.window === window ? view : nil)
        }
    }

    /// A click on an open panel's own chrome (its header, its hints) leaves the keyboard on the
    /// board under it. The board is offered every key before it is typed: offered one then, it
    /// puts the keyboard back in the panel's terminal or page, where the key goes on to be typed.
    /// (A field being typed in, a page's address, is offered its keys the same way and keeps them.)
    func keyboardToPanel() {
        guard let window, let view = workspace.expandedId.flatMap(keyView), view.window === window else { return }
        if window.firstResponder !== view, !(window.firstResponder is NSText) { window.makeFirstResponder(view) }
    }

    /// The keyboard to the board itself: the arrows move the selection, typing filters.
    private func toBoard() {
        if keyboardDock != nil { keyboardDock = nil }
        window?.makeFirstResponder(window?.contentView)
        boardFocus &+= 1
    }

    /// The view that takes typing in a tile's panel, open or docked: a running terminal, a page.
    private func keyView(_ id: String) -> NSView? {
        if let terminal = workspace.terminals[id] { return terminal.isRunning ? terminal.view : nil }
        return workspace.browsers[id]?.webView ?? (workspace.dshSession == id ? workspace.dshPage?.webView : nil)
    }

    /// ⌘⏎: back to the board from an open panel or from the dock, and on the board, opens the selection.
    func toggleOpen() {
        if workspace.expandedId != nil {
            collapse()
        } else if keyboardDock != nil {
            toBoard()
        } else if let id = workspace.selectedId {
            open(id)
        }
    }

    /// ⌘W closes what is in front: another window (Settings), the palette, the open panel (back to
    /// the board), a docked tile being typed into (back to the board too: it stays docked), and on
    /// the board itself the selected tile. `key` is the window with the keyboard.
    func closeFront(key: NSWindow?) {
        if let key, key !== window { return key.performClose(nil) }
        if showTriage {
            closeTriage()
        } else if showOverseer {
            closeOverseer()
        } else if showPalette {
            showPalette = false
        } else if workspace.expandedId != nil {
            collapse()
        } else if keyboardDock != nil {
            toBoard()
        } else if let id = workspace.selectedId {
            close(id)
        }
    }

    /// Arrow keys and ⌘[ ⌘]. On the board the selection moves; with a panel open the open tile
    /// changes in place and never leaves Tessera (a Claude or Codex conversation shows its
    /// transcript), passing over the docked tiles: those are open already, beside it.
    func move(_ step: GridMove) {
        let ids = workspace.visibleIds
        let layout = grid(count: ids.count, in: boardFrame?.size ?? .zero)
        var from = workspace.selectedId.flatMap(ids.firstIndex(of:))
        for _ in ids {
            guard let i = layout.index(moving: step, from: from, count: ids.count) else { return }
            guard workspace.expandedId != nil else {
                workspace.prepareToOpen(ids[i])
                return workspace.select(ids[i])
            }
            if !workspace.dock.contains(ids[i]) { return open(ids[i], inApp: false, paging: true) }
            from = i
        }
    }

    /// The HUD counters and ⌘J: opens the next of `ids` in the order they are visited.
    func jump(to ids: Set<String>) {
        if let id = workspace.next(in: ids, on: showOverseer ? workspace.overseerId : nil) { openWaiting(id) }
    }

    /// ⌃Tab: back to the tile opened before this one, and again to return. Like ⌘[ ⌘], it stays in
    /// Tessera while a panel is open.
    func openPrevious() {
        if let id = workspace.previousTile { open(id, inApp: workspace.expandedId == nil) }
    }

    /// The web tile that is open, if one is.
    var openPage: BrowserSession? { workspace.expandedId.flatMap { workspace.browsers[$0] } }

    /// ⌘L: the open web tile's address field, or (also from the palette, which covers that field)
    /// a new web tile.
    func openLocation() {
        if openPage != nil, !showPalette {
            addressFocus &+= 1
        } else {
            paletteMode = .url
            showPalette = true
        }
    }

    // MARK: Geometry

    /// Converts a window-space rect (top-left origin) to AppKit screen coordinates.
    func screenRect(fromWindow rect: CGRect) -> CGRect? {
        guard let window, let content = window.contentView else { return nil }
        let flipped = NSRect(x: rect.minX, y: content.bounds.height - rect.maxY, width: rect.width, height: rect.height)
        return window.convertToScreen(flipped)
    }

    /// Set by the board: its rectangle in the window, and how far it is scrolled.
    @ObservationIgnored var boardFrame: CGRect?
    @ObservationIgnored var boardScroll: CGFloat = 0

    /// Where tile `id` sits on the board right now (window coordinates), for opening in place.
    func tileFrame(_ id: String) -> CGRect? {
        let ids = workspace.visibleIds
        guard let board = boardFrame, let index = ids.firstIndex(of: id) else { return nil }
        let layout = grid(count: ids.count, in: board.size)
        let origin = layout.origin(of: index, in: board.size)
        return CGRect(x: board.minX + origin.x, y: board.minY + origin.y - boardScroll,
                      width: layout.tileSize.width, height: layout.tileSize.height)
    }

    /// How far from the board's middle the Undo toast sits, to be over the middle of a tile.
    var toastOffset: CGFloat {
        guard let width = boardFrame?.width else { return 0 }
        return grid(count: workspace.visibleIds.count, in: boardFrame?.size ?? .zero).middleColumnCenter(in: width) - width / 2
    }

    /// Where a tile opened from `source` settles (window coordinates, top-left origin).
    func openedRect(from source: CGRect?) -> CGRect? {
        boardFrame.map { ExpandedPanel.target(from: source, board: $0) }
    }

    /// Starts a conversation in the Claude or Codex app and lands its window where an opened tile
    /// sits, so the eye doesn't leave the board.
    func newAppConversation(_ app: AgentApp, prompt: String? = nil) {
        workspace.newAppConversation(app, folder: contextDirectory, prompt: prompt,
                                     placeAt: openedRect(from: nil).flatMap(screenRect(fromWindow:)))
    }

    /// New tiles start in the folder picked in the launcher, else where the selected tile is
    /// working (a terminal, or a conversation in a folder on this Mac), else in the default folder.
    /// The overseer's folder is its own.
    var contextDirectory: String {
        if let launchDirectory { return launchDirectory }
        if let sel = workspace.selectedId, sel != workspace.overseerId {
            if let t = workspace.terminals[sel] { return t.cwd }
            if let cwd = workspace.agents.session(sel)?.cwd, cwd.hasPrefix("/"), StartFolders.isFolder(cwd) { return cwd }
        }
        return workspace.defaultDirectory
    }

    // MARK: The launcher and the overseer

    /// ⌘N, and the + menu's folders: the palette with only what can be started, in `folder` when
    /// one was picked there.
    func openLauncher(in folder: String? = nil) {
        paletteMode = .new
        showPalette = true
        launchDirectory = folder
    }

    /// A folder picked from disk, starting the panel at `directory`.
    func chooseFolder(from directory: String) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = URL(fileURLWithPath: directory)
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    /// ⌘O, the top bar's Ask, the lane's card, the palette's "Ask Tessera": the overseer's panel
    /// (⌘O again puts it away), with `question` put to it when there is one.
    func openOverseer(asking question: String? = nil) {
        if question == nil, showOverseer { return closeOverseer() }
        showOverseerPanel(asking: question)
    }

    /// The overseer's panel on show, and left there if it already is (⌘J reaching the overseer).
    private func showOverseerPanel(asking question: String? = nil) {
        guard workspace.overseer(asking: question) != nil else { return }
        workspace.overseerChat.markSeen()
        if let id = workspace.overseerId { workspace.acknowledge(id) }
        withAnimation(Style.Motion.standard) { showOverseer = true }
    }

    /// The overseer's panel put away: polling slows again, and the keyboard goes back where it was.
    func closeOverseer() {
        withAnimation(Style.Motion.standard) { showOverseer = false }
        restoreFocus()
    }
}

/// What the toast says after a close, and the tiles its Undo brings back.
struct ClosedToast: Equatable {
    let ids: [String]
    let text: String
}

/// The target of one close's Undo on the Edit menu, so that when its tiles come back some other
/// way (the toast, ⌘K) that Undo can be taken off the menu.
private final class UndoMark {
    let ids: [String]
    let name: String

    init(ids: [String], name: String) {
        self.ids = ids
        self.name = name
    }
}

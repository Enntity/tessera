import SwiftUI
import TesseraHost
import TesseraKit

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            Backdrop()
            VStack(spacing: 0) {
                HUDBar()
                // The columns: what needs you · the board · what is being watched · the accounts.
                GeometryReader { geo in
                    let columns = BoardColumns(width: geo.size.width, lane: model.showLane ? Style.Metrics.lane : nil,
                                               accounts: model.showSidebar ? Style.Metrics.sidebar : nil,
                                               dock: model.workspace.docked.isEmpty ? nil : model.dockWidth,
                                               dockMin: Style.Metrics.dockMin, boardMin: Style.Metrics.boardMin)
                    HStack(spacing: 0) {
                        if columns.lane {
                            AttentionLane()
                                .frame(width: Style.Metrics.lane)
                                .backToBoardOnTap()
                                .transition(.move(edge: .leading).combined(with: .opacity))
                        }
                        VStack(spacing: 0) {
                            TabStrip()
                                .backToBoardOnTap()
                            if !model.workspace.fleet.lanes.isEmpty { FleetBand().backToBoardOnTap() }
                            BoardView()
                        }
                        .overlay(alignment: .bottom) {
                            if let toast = model.closedToast {
                                UndoToast(toast: toast)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                            if let note = model.note {
                                Text(note).font(Style.ui(.label, .medium)).foregroundStyle(Style.dim).lineLimit(1)
                                    .padding(.horizontal, Style.Space.l)
                                    .frame(height: Style.Metrics.control)
                                    .task(id: note) {
                                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                                        if !Task.isCancelled, model.note == note { model.note = nil }
                                    }
                            }
                        }
                        if let dock = columns.dock {
                            WatchDockColumn(width: dock, widest: columns.dockMax)
                                .frame(width: dock)
                                .backToBoardOnTap()
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                        if columns.accounts {
                            AccountsSidebar()
                                .frame(width: Style.Metrics.sidebar)
                                .backToBoardOnTap()
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .animation(Style.Motion.standard, value: [columns.lane, columns.accounts])
                }
            }
            if model.showPalette {
                CommandPalette()
                    .transition(.opacity)
                    .zIndex(20)
            }
            if model.showTriage {
                TriageView()
                    .transition(.opacity)
                    .zIndex(20)
            }
            if model.showOverseer {
                Style.scrim.opacity(0.5)
                    .onTapGesture { model.closeOverseer() }
                    .transition(.opacity)
                    .zIndex(19)
                OverseerPanel()
                    .transition(.scale(scale: 0.92, anchor: .topLeading).combined(with: .opacity))
                    .zIndex(20)
            }
        }
        .environment(\.tesseraPrivacy, model.privacyMode)
        .tint(Style.control)
        .coordinateSpace(name: "window")
        .background(WindowAccessor { model.window = $0 })
        .ignoresSafeArea()
        .animation(Style.Motion.quick, value: model.showPalette)
        .animation(Style.Motion.quick, value: model.showTriage)
        .onChange(of: model.showPalette) { _, shown in if !shown { model.restoreFocus() } }
        .onChange(of: model.showTriage) { _, shown in if !shown { model.restoreFocus() } }
    }
}

/// With a panel open, a click on the chrome around it goes back to the board — the same way any
/// click on Tessera brings the board in front of an app conversation (see `Workspace.open`).
/// Buttons, fields, cards and other controls keep their own taps: only the chrome's dead space
/// answers.
struct BackToBoardOnTap: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.onTapGesture {
            if model.workspace.expandedId != nil { model.collapse() }
        }
    }
}

extension View {
    /// Clicking the chrome with a panel open: back to the board.
    func backToBoardOnTap() -> some View { modifier(BackToBoardOnTap()) }
}

/// After a close: what was closed and the way back, for a few seconds. (Undo stays on the Edit
/// menu.) It sits at the bottom of the board, over the last row's footers where they are blank:
/// level with them, in the middle of a tile.
struct UndoToast: View {
    @Environment(AppModel.self) private var model
    let toast: ClosedToast

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Style.Space.m) {
            Text(toast.text).font(Style.ui(.label, .medium)).foregroundStyle(Style.dim).lineLimit(1)
            Button { model.reopen(toast.ids) } label: {
                HStack(alignment: .firstTextBaseline, spacing: Style.Space.xs) {
                    Text("Undo").font(Style.label).foregroundStyle(Style.ink)
                    Text("⌘Z").font(Style.caption).foregroundStyle(Style.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Style.Space.l)
        .frame(height: Style.Metrics.control)
        .overlaySurface(Capsule())
        .offset(x: model.toastOffset)
        .padding(.bottom, Style.Space.m)
        .task(id: toast) {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { model.dismiss(toast) }
        }
    }
}

/// Takes whatever size it is offered without measuring its content. At the window's root this keeps
/// AppKit's min-size checks, and any change deep in the board, from re-measuring the whole tree.
struct FillProposal: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews { subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// The void behind the board: a faint lattice under a glow, so tiles float.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Style.void
            Canvas { ctx, size in
                let step: CGFloat = 28
                var path = Path()
                var x: CGFloat = 0
                while x < size.width {
                    var y: CGFloat = 0
                    while y < size.height {
                        path.addEllipse(in: CGRect(x: x, y: y, width: 1.2, height: 1.2))
                        y += step
                    }
                    x += step
                }
                ctx.fill(path, with: .color(.white.opacity(0.05)))
            }
            // A cool glow from above, in no state's color.
            RadialGradient(colors: [Style.control.opacity(Style.Tint.wash), .clear], center: .top, startRadius: 0, endRadius: 900)
        }
        .ignoresSafeArea()
    }
}

/// Captures the hosting NSWindow so we can convert between window and screen space.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            if let w = v.window {
                w.isMovableByWindowBackground = false
                w.titlebarAppearsTransparent = true
                w.backgroundColor = NSColor(Style.void)
                // Its window must not become the frame the real app opens with next time.
                if Preferences.isDevelopmentCopy { w.setFrameAutosaveName("") }
                onWindow(w)
            }
        }
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

/// The top bar: the mark and what is going on at the left, the filter field in the middle, the
/// machines and what can be started at the right (see `HUDLayout`).
struct HUDBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HUDLayout {
            HStack(spacing: Style.Space.l) {
                Wordmark()
                    .padding(.leading, 78) // clear the traffic lights
                StateCounters()
            }
            FilterField()
            HStack(spacing: Style.Space.l) {
                MachineStrip()
                OverseerButton()
                NewButton()
                HStack(spacing: 0) {
                    toggle("sidebar.left", on: model.showLane, help: "Needs-you lane (⌥⌘\\)") { model.toggleLane() }
                    toggle(model.privacyMode ? "eye.slash.fill" : "eye", on: model.privacyMode,
                           help: "Privacy mode (⇧⌘P): terminals and conversations stay lively but unreadable") { model.togglePrivacy() }
                    toggle("sidebar.right", on: model.showSidebar, help: "Accounts (⌘\\)") { model.toggleSidebar() }
                }
            }
            .padding(.trailing, Style.Space.l)
        }
        .frame(height: Style.Metrics.hud)
        .chromeSurface(rule: .bottom)
        .backToBoardOnTap()
    }

    private func toggle(_ symbol: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Style.body)
                .foregroundStyle(on ? Style.ink : Style.dim)
                .frame(width: Style.Metrics.control, height: Style.Metrics.control)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        // The name without the key and the explanation the tooltip adds.
        .accessibilityLabel(String(help.prefix { $0 != "(" && $0 != ":" }).trimmingCharacters(in: .whitespaces))
    }
}

/// Ask: the overseer's chat, one click away. Its mark takes the overseer's state's color while it
/// is at work, or has said something not yet read.
struct OverseerButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tile = model.workspace.overseerId.flatMap(model.workspace.info)
        Button { model.openOverseer() } label: {
            HStack(alignment: .firstTextBaseline, spacing: Style.Space.s) {
                OverseerOrb(size: 14, active: tile?.activity == .working)
                Text("Ask Tessera")
                if model.workspace.overseerChat.unread {
                    Circle().fill(Style.Overseer.violet).frame(width: Style.Metrics.dot, height: Style.Metrics.dot)
                }
                Text("⌘O").font(Style.caption).foregroundStyle(Style.muted)
            }
        }
        .buttonStyle(.capsule)
        .fixedSize()
        .help("Ask Tessera's overseer what is going on, or have it direct the agents (⌘O)")
    }
}

/// +: a shell at once, in the folder new tiles start in; beside it, everything else that can be
/// started, a click away, and the folders to start it in.
struct NewButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let workspace = model.workspace
        let folder = model.contextDirectory
        HStack(spacing: 0) {
            Button { model.create { $0.launch(command: nil, cwd: folder) } } label: {
                HStack(alignment: .firstTextBaseline, spacing: Style.Space.s) {
                    Image(systemName: "plus")
                    Text("New")
                }
                .padding(.leading, Style.Space.l)
                .padding(.trailing, Style.Space.m)
                .frame(height: Style.Metrics.control)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New shell in \(folder.abbreviatingHome) (⌘T)")
            Hairline(.vertical).frame(height: Style.Space.xl)
            Menu {
                Section("New in \(folder.abbreviatingHome)") {
                    ForEach(workspace.presets) { preset in
                        Button { model.create { $0.launch(command: preset.command, cwd: folder) } } label: {
                            Label(preset.name, systemImage: preset.flavor.symbol)
                        }
                    }
                    ForEach(workspace.installedApps, id: \.self) { app in
                        Button { app.canCreateConversation ? model.newAppConversation(app) : workspace.openApplication(app) } label: {
                            Label(app.newLabel, systemImage: app.flavor.symbol)
                        }
                    }
                    Button { model.paletteMode = .url; model.showPalette = true } label: { Label("Web Tile…", systemImage: "globe") }
                }
                Section("Start in") {
                    ForEach(workspace.recentDirectories.filter { $0 != folder }, id: \.self) { dir in
                        Button { model.openLauncher(in: dir) } label: { Label(dir.abbreviatingHome, systemImage: "folder") }
                    }
                    Button("Choose Folder…") {
                        if let dir = model.chooseFolder(from: folder) { model.openLauncher(in: dir) }
                    }
                }
                Divider()
                Button("Anything Else…") { model.openLauncher() }
            } label: {
                Image(systemName: "chevron.down")
                    .font(Style.ui(.caption, .semibold))
                    .frame(width: Style.Metrics.control, height: Style.Metrics.control)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(Style.dim)
            .fixedSize()
            .help("Start anything, anywhere (⌘N)")
            .accessibilityLabel("Start something else")
        }
        .font(Style.label)
        .foregroundStyle(Style.ink)
        .background(Style.glass, in: Capsule())
        .overlay(Capsule().strokeBorder(Style.Neutral.border).allowsHitTesting(false))
        .fixedSize()
    }
}

struct Wordmark: View {
    var body: some View {
        HStack(spacing: Style.Space.m) {
            TesseraGlyph().frame(width: Style.Space.xl, height: Style.Space.xl)
            // The one text outside the type ramp.
            Text("TESSERA")
                .font(Style.ui(12, .heavy))
                .tracking(3)
                .foregroundStyle(Style.ink)
        }
        .fixedSize()
    }
}

/// What is going on, as counters: each opens the next tile in its state, oldest first. A state
/// nothing is in has no counter. Short of room, they are numbers alone.
struct StateCounters: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.workspace.state
        ViewThatFits(in: .horizontal) {
            ForEach([true, false], id: \.self) { labelled in
                HStack(spacing: Style.Space.s) {
                    ForEach([(TileActivity.needsInput, state.needsInput), (.failed, state.failed), (.done, state.done), (.working, state.working)],
                            id: \.0) { activity, ids in
                        if !ids.isEmpty {
                            CountChip(activity: activity, count: ids.count, labelled: labelled) { model.jump(to: ids) }
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                }
            }
        }
        .animation(Style.Motion.standard, value: state)
    }
}

struct CountChip: View {
    let activity: TileActivity
    let count: Int
    var labelled = true
    let action: () -> Void

    var body: some View {
        let color = Style.state(activity)
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: Style.Space.xs) {
                Text("\(count)").font(Style.mono(.label, .bold)).contentTransition(.numericText())
                if labelled { Text(activity.label).font(Style.label) }
            }
            .fixedSize()
            .foregroundStyle(color)
            .padding(.horizontal, Style.Space.gutter)
            .frame(height: Style.Metrics.control)
            .background {
                // A question waiting breathes; the rest hold still.
                if activity == .needsInput {
                    Ambient(.pulse(color, low: Style.Tint.fill, high: Style.Tint.strong))
                } else {
                    Capsule().fill(color.opacity(Style.Tint.fill))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Open the next tile that is \(activity.label.lowercased())")
    }
}

/// Every watched machine as a chip, then the clock. When space is short the chips go compact, and
/// when there is none they go: a chip is whole or not there.
struct MachineStrip: View {
    @Environment(\.openSettings) private var openSettings
    @Environment(AppModel.self) private var model

    var body: some View {
        let monitor = model.workspace.machines
        HStack(spacing: Style.Space.s) {
            ViewThatFits(in: .horizontal) {
                ForEach([false, true], id: \.self) { compact in
                    HStack(spacing: Style.Space.s) {
                        ForEach(monitor.ids, id: \.self) { WatchedMachine(id: $0, compact: compact).fixedSize() }
                    }
                }
                Color.clear.frame(width: 0)
            }
            Menu {
                let hosts = monitor.unwatchedHosts
                ForEach(hosts, id: \.self) { host in
                    Button(host) { monitor.add(host: host, name: nil) }
                }
                if !hosts.isEmpty { Divider() }
                Button("Other Host…") {
                    model.showAddMachine = true
                    model.settingsTab = .machines
                    openSettings()
                }
            } label: {
                Image(systemName: "plus").font(Style.label).foregroundStyle(Style.dim)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .tint(Style.dim)
            .fixedSize()
            .named("Watch another machine over SSH")
            TimelineView(.everyMinute) { ctx in
                Text(ctx.date, format: .dateTime.hour().minute())
                    .font(Style.mono(.body, .semibold))
                    .foregroundStyle(Style.ink)
                    .padding(.leading, Style.Space.xs)
                    .fixedSize()
            }
        }
    }
}

/// One machine's chip. Its words are read apart from its loads, which alone change with every
/// sample: those redraw in place, and the top bar is laid out again only when the words change. A
/// click on a remote opens a terminal there.
struct WatchedMachine: View {
    @Environment(AppModel.self) private var model
    let id: String
    let compact: Bool

    var body: some View {
        let monitor = model.workspace.machines
        if let face = monitor.faces[id] {
            let host = monitor.config(id)?.sshHost
            // The tile is named after the machine (see `TerminalSession`), not by the user.
            let connect = { model.create { $0.launch(command: host.map { "ssh \($0)" }) } }
            MachineChip(vitals: face, compact: compact) { Loads(monitor: monitor, id: id, compact: compact) }
                .overlay { Details(monitor: monitor, id: id) }
                .onTapGesture { if host != nil { connect() } }
                .contextMenu {
                    if host != nil {
                        Button("Open Terminal on \(face.name)", action: connect)
                        Button("Stop Watching", role: .destructive) { monitor.remove(id: id) }
                    }
                }
        }
    }

    private struct Loads: View {
        let monitor: MachineMonitor
        let id: String
        let compact: Bool

        var body: some View {
            if let vitals = monitor.vitals[id] { MachineLoads(vitals: vitals, compact: compact) }
        }
    }

    /// The full numbers as the chip's tooltip, kept current without the chip being redrawn.
    private struct Details: View {
        let monitor: MachineMonitor
        let id: String

        var body: some View {
            Color.clear.contentShape(Rectangle()).help(monitor.vitals[id]?.details ?? "")
        }
    }
}

/// All · the user's own tabs · +, in a strip over the board, with the filter's chips at its right.
/// Tiles can be dropped onto a tab to file them.
struct TabStrip: View {
    @Environment(AppModel.self) private var model
    @State private var naming = false
    @State private var renaming: String?
    @State private var draft = ""

    var body: some View {
        let workspace = model.workspace
        let state = workspace.state
        HStack(spacing: Style.Space.l) {
            tabs(workspace, state)
            // The chips take the room they need first; the tabs scroll in the rest.
            FilterChips().layoutPriority(1)
            Menu {
                Button("Recently opened" + (workspace.boardSort == .recent ? " ✓" : "")) { workspace.boardSort = .recent }
                Button("Manual order" + (workspace.boardSort == .manual ? " ✓" : "")) { workspace.boardSort = .manual }
            } label: { Image(systemName:"arrow.up.arrow.down") }
            .menuStyle(.borderlessButton).frame(width:24).padding(.trailing,12)
            .help("Task order. Recently opened stays stable during background activity; dragging switches to manual.")
            .accessibilityLabel("Task order")
        }
        .frame(height: Style.Metrics.strip)
        .chromeSurface(rule: .bottom)
        .animation(Style.Motion.standard, value: workspace.groups)
    }

    private func tabs(_ workspace: Workspace, _ state: BoardState) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Style.Space.xxs) {
                TabChip(title: "All", count: workspace.boardTiles.count,
                        selected: workspace.filter == .all, dropTile: { file($0, into: nil) }) { model.onBoard { $0.filter = .all } }
                if !workspace.groups.list.isEmpty {
                    Hairline(.vertical).frame(height: Style.Space.xl).padding(.horizontal, Style.Space.xs)
                }
                ForEach(workspace.groups.list) { group in
                    let members = workspace.groups.members(of: group.id)
                    TabChip(title: group.name, count: members.filter(workspace.exists).count,
                            waiting: state.waiting(in: members),
                            selected: workspace.filter == .group(group.id), dropTile: { file($0, into: group.id) }) {
                        model.onBoard { $0.filter = .group(group.id) }
                    }
                        .contextMenu {
                            Button("Rename…") {
                                draft = group.name
                                renaming = group.id
                            }
                            Button("Delete Tab", role: .destructive) {
                                // An empty tab is only a name; one with tiles took filing to make.
                                let tiles = members.filter(workspace.exists).count
                                guard tiles == 0 || model.confirm("Delete the tab “\(group.name)”?",
                                                                  "Its \(tiles == 1 ? "tile stays" : "\(tiles) tiles stay") on the board, under All. "
                                                                  + "The tab is not kept: to have it back, make it and file them again.",
                                                                  button: "Delete Tab") else { return }
                                withAnimation(Style.Motion.standard) { workspace.deleteGroup(group.id) }
                            }
                        }
                        .popover(isPresented: Binding(get: { renaming == group.id }, set: { if !$0 { renaming = nil } })) {
                            nameField("Tab name") { workspace.renameGroup(group.id, to: $0) }
                        }
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                }
                TabSuggestions()
                Button {
                    draft = ""
                    naming = true
                } label: {
                    Image(systemName: "plus")
                        .font(Style.label)
                        .frame(width: Style.Metrics.control, height: Style.Metrics.control)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Style.dim)
                .help("New tab — then drag tiles onto it")
                .accessibilityLabel("New tab")
                .popover(isPresented: $naming) {
                    nameField("New tab") { name in model.onBoard { _ = $0.createGroup(named: name) } }
                }
                PutAwayMenu()
            }
            .padding(.horizontal, Style.Space.l)
        }
        .frame(minWidth: Style.Metrics.tabs)
    }

    private func file(_ tileId: String, into groupId: String?) {
        withAnimation(Style.Motion.standard) { model.workspace.move(tile: tileId, toGroup: groupId) }
    }

    private func nameField(_ prompt: String, commit: @escaping (String) -> Void) -> some View {
        NameField(prompt: prompt, text: $draft) {
            commit(draft)
            naming = false
            renaming = nil
        }
        .padding(Style.Space.gutter)
    }
}

/// The organizer's moves, when it offers them rather than making them: each one, or all at once.
/// Absent when there are none.
struct TabSuggestions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let workspace = model.workspace
        let moves = workspace.tabSuggestions
        if !moves.isEmpty {
            Menu {
                Section("Tessera would file") {
                    ForEach(moves, id: \.self) { move in
                        Button("\(workspace.info(move.tile)?.title ?? move.tile) → \(workspace.tabName(move.tab))") {
                            withAnimation(Style.Motion.standard) { workspace.fileTabs([move]) }
                        }
                    }
                }
                Divider()
                Button("File All") { withAnimation(Style.Motion.standard) { workspace.fileTabs(moves) } }
                Button("Always File Without Asking") {
                    workspace.autoTabsApply = true
                    withAnimation(Style.Motion.standard) { workspace.fileTabs(moves) }
                }
                Button("Not These") { workspace.dismissTabSuggestions() }
            } label: {
                Label("\(moves.count) to file", systemImage: "sparkles").font(Style.caption).foregroundStyle(Style.muted)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(Style.muted)
            .help("Tessera's suggestions for your tabs")
            .transition(.opacity)
        }
    }
}

/// Hidden conversations and closed tiles, one click from coming back. Absent when there are none.
struct PutAwayMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let workspace = model.workspace
        let count = workspace.putAwayCount
        if count > 0 {
            Menu {
                let hidden = workspace.hiddenTiles, closed = workspace.closedTiles
                if !hidden.isEmpty {
                    Section("Hidden") {
                        ForEach(hidden) { tile in Button("Show \(tile.title)") { model.reopen([tile.id]) } }
                    }
                }
                if !closed.isEmpty {
                    Section("Closed") {
                        ForEach(closed) { tile in Button("Reopen \(tile.title)") { model.reopen([tile.id]) } }
                    }
                }
                Divider()
                Button("Bring All Back") { model.reopen(hidden.map(\.id) + closed.map(\.id)) }
            } label: {
                Label("\(count) put away", systemImage: "eye.slash").font(Style.caption).foregroundStyle(Style.muted)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(Style.muted)
            .help("Hidden conversations and closed tiles — bring them back")
            .transition(.opacity)
        }
    }
}

/// A capsule in the strip: a tab, or (outlined, to tell them apart) one of the filter's chips.
struct TabChip: View {
    let title: String
    let count: Int
    /// The most pressing state waiting on the user among the tab's tiles, or the state a chip
    /// stands for: its dot takes that colour.
    var waiting: TileActivity?
    /// The tool whose glyph a chip wears.
    var flavor: AgentFlavor?
    let selected: Bool
    var outlined = false
    /// Short of room, a chip is its mark and its number.
    var labelled = true
    /// Accepts a tile dragged onto the tab.
    var dropTile: ((String) -> Void)?
    let action: () -> Void
    @State private var targeted = false
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Style.Space.s) {
                if let waiting { Dot(Style.state(waiting), lit: true) }
                if let flavor {
                    Image(systemName: flavor.symbol).font(Style.ui(.caption, .semibold)).foregroundStyle(Style.accent(flavor))
                }
                HStack(alignment: .firstTextBaseline, spacing: Style.Space.s) {
                    if labelled { Text(title).font(Style.ui(.label, selected ? .semibold : .medium)).lineLimit(1) }
                    if count > 0 {
                        Text("\(count)").font(Style.caption)
                            .foregroundStyle(selected ? Style.dim : Style.muted)
                            .contentTransition(.numericText())
                    }
                }
            }
            .foregroundStyle(selected ? Style.ink : Style.dim)
            .padding(.horizontal, Style.Space.gutter)
            .frame(height: Style.Metrics.control)
            .fixedSize()
            .background(selected ? Style.Neutral.selected : hovering ? Style.Neutral.hover : .clear, in: Capsule())
            .overlay { if outlined { Capsule().strokeBorder(selected ? Style.Neutral.focus : Style.Neutral.border) } }
            .overlay(Capsule().strokeBorder(targeted ? Style.Neutral.focus : .clear, lineWidth: Style.Metrics.edge))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Style.Motion.quick, value: hovering)
        .onDrop(of: [.text], isTargeted: dropTile == nil ? nil : $targeted) { providers in
            guard let dropTile else { return false }
            return providers.loadTileId { dropTile($0) }
        }
    }
}

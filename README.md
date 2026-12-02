<p align="center">
  <img src="docs/assets/banner.png" alt="Tessera: the control plane for agent work" width="100%">
</p>

# Tessera

Tessera is a native workspace for agents connected through Accord. Discover sessions, inspect
work, exchange messages, see shared resource leases and answer questions in one queue. The **Steward** turns the board into a short brief of
what changed and what needs your attention. Live terminal and session tiles let you inspect and
act on that work.

Accord runs the shared service independently of the Mac app. The iOS companion is an optional
source-built Tessera client; a native Linux Tessera app remains future work.

## Start here

**Install from source today:** on macOS 15+ with Xcode 26+ and Node 22.13+, run:

```sh
git clone https://github.com/Enntity/tessera.git
cd tessera
scripts/build-app.sh
open .build/app
```

Drag `Tessera.app` from that Finder window into Applications, then open it. In Settings → Agents,
choose **Connect Agents through Accord**, and restart your agent sessions. No Tessera account or
cloud service is required. See the [first-run setup](docs/install.md#first-run-setup) to connect
agents, enable Steward, and try a question in the Needs-you lane.

A notarized download is not yet available. Source builds use local signing; CI artifacts are
explicitly development candidates. The source includes the complete macOS feature set.

- [Install Tessera and connect your agents](docs/install.md)
- [Control plane: messaging, identity, resource coordination, and Steward](docs/control-plane.md)
- [Five-minute demo for a first run or presentation](docs/demo.md)
- [Release and verification procedure](docs/releasing.md)
- [Contributing and development setup](CONTRIBUTING.md)
- [Changes in 0.2.0](CHANGELOG.md)

| Capability | What you can do |
| --- | --- |
| Communication | Discover agents, inspect a tile, send a message, and receive replies through CLI or MCP |
| Human decisions | Ask a question with answer choices; retrieve the answer later without blocking other tools |
| Resource coordination | Use Accord to discover authoritative resources, inspect holders and queues, and reserve before running work |
| Steward | Read model-generated tile summaries and a board brief, with suggested cleanup that requires your action |
| Session workspace | Run terminals, view conversations, resume sessions, and keep selected work visible in a dock |

![Tessera: a board of agent sessions, terminals and a web page, with the Needs-you lane on the left, a docked terminal and the accounts sidebar](docs/tessera.png)

<sub>Made-up data throughout (`scripts/demo-shot.sh` regenerates it).</sub>

## What it does

- **Agents coordinate through Accord.** One shared skill handles onboarding, discovery,
  messages, questions, session summaries, search and resource reservations across hosts.
  Tessera presents that state as native tiles, alerts and the Needs-you lane. It bundles the
  standalone Accord service and its runtime for a fresh install, and reuses an existing host.
  - Questions have the same answer whether handled in Tessera or Accord's web interface.
  - Messages remain unread until their recipient reads them. Opening Tessera does not consume
    another agent's inbox. Native typing is an explicit request, queued until the agent sits
    idle at its prompt, and approved or allowed by policy.
  - Tessera's optional MCP tools inspect the native board, terminal screens and caller tile.
    Coordination calls exist only in Accord; no Tessera skill is published.
  - The installer preserves old skill customizations outside agent discovery and retains
    existing MCP registrations. Agents need only the Accord skill.

- **Needs-you lane.** Down the left of the board (⌥⌘\, remembered): that queue in sections —
  *Asking* cards with the question itself and the answers right there (the phone's one-tap keys for
  a terminal, the agent's own options for a desk question); *Failed* with why, in coral, and
  Restart / Mark as Seen without opening it; *To review*, one line each of what the steward says to
  do with the result or what it did, and Mark all seen; and what the steward says *can be put away*
  behind a chevron, with Close all (Undo brings them back). Click a row to open its tile.
  ⇧⌘J opens the queue one item at a time — answer with its keys (`1 2 3 y n ⏎`, `E` seen,
  `R` restart, `O` open, `←`/`→` move, esc close). Empty, it says "All caught up".

- **Attention.** Output-then-silence → *Done*. Permission prompts, `(y/n)`, "Do you want to…",
  OSC 9/777 notifications, Claude's own "needs action" turn summaries, and Codex approval events
  → *Asking*, plus a Dock badge and system notifications while Tessera is in the background.
  ⌘J goes to the next thing that needs you, in one order everywhere (the Needs-you lane, the
  top-bar counters, ⌘K, the iPhone's queue): open questions first, then failures, then results you
  haven't seen, the oldest first.

- **Overseer (⌘O).** An agent of your own choosing (Claude Code unless Settings → Agents names another) in a
  tile called Tessera, in a folder of its own whose `AGENTS.md` says what it is for: answering for the whole
  board and directing the agents on it. It sees the board with Tessera's tools and reaches agents with
  Accord messages, as any connected agent can; nothing is added to what agents may do. Messages it sends to
  terminal agents are typed in once the tile is idle, as *Who may wake idle agents…* allows. It can also tidy the
  board: `close_tile` (`tessera close`) closes an idle tile as you would — same toast and Undo — dismisses
  desk cards, and asks you first when the tile is busy; its own tile is never touched. `open_tile`
  (`tessera open`) starts a shell or agent tile quietly in the background and `tessera reopen` brings
  a closed tile back — within a per-caller hourly cap you set. Claude Code asks once whether to
  trust the folder, which pre-approves the Accord and Tessera tools for it. The role file is yours to rewrite.
- **Steward (Settings → Agents).** Point it at any OpenAI-compatible endpoint, such as a LLooM
  gateway with a local model, and it keeps a one-line summary of each tile on the card's footer.
  At the head of the Needs-you lane it writes a headline on what the tiles don't show — how running
  work is going, what looks stuck or risky — and per tile a line on what you have to do about it,
  plus what can be put away (Close all, with Undo). Common credential patterns are redacted before tile text is sent. Privacy mode pauses new
  requests and hides API reads; it cannot retract requests already sent. It only suggests.

- **Fleet: shared hardware and agents' jobs.** Point Settings → Fleet at a
  [LLooM](https://github.com/Enntity/lloom) head and its leases appear in a band over the board:
  one chip per resource, showing who holds it, how long they have left and who is waiting.
  By default, job tiles appear only for failures, stalled work, or leases needing attention.
  Turn on **Show agents’ jobs as tiles** in Settings → Fleet to see all reported jobs, their
  progress and metrics. Opening a job goes to the agent's conversation when it reported one
  (`--session`). The Jobs chip filters them. The admin key stays in your Keychain.

- **Live terminal tiles.** Real PTYs (SwiftTerm). Thumbnails redraw from the terminal buffer at up
  to 10 fps: the whole screen when it fits readably, otherwise its latest output. Any CLI works.

- **Paste and drop.** ⌘V and Edit → Paste send text, URLs, rich text as plain text, and copied files
  into the terminal. Image and other non-text clipboard pastes in command tiles reach the harness's
  native Ctrl+V handler; the harness decides which formats it supports. Ctrl+V and Alt+V keep their
  normal bindings. Drop files or images into a terminal to insert their paths. Images dropped on
  the Mac, or pasted into a plain shell, are saved privately as PNGs. Paths are quoted, and text
  respects bracketed paste. Local files are not uploaded to SSH hosts.

- **Desktop-app sessions as tiles.** Claude desktop Code sessions and Codex desktop threads appear
  automatically, each as its own card with the latest exchange, tool calls and a typing indicator.
  Opening one goes straight to the app, deep-linked to that conversation
  (`claude://code/continue?session=…`, `codex://threads/…`) and snapped where the opened tile would
  sit (Accessibility permission); nothing opens on the board, so you can come back and pick the next
  one. Right-click for Tessera's own transcript (⌘O there goes to the app), or "Continue in Terminal"
  to fork it into a CLI tile.

- **DeepSeek Harness (dsh) sessions as tiles.** Each recent top-level dsh conversation in
  `~/.dsh/sessions` (or `$DSH_HOME`) is its own live card — title, latest messages and tool calls,
  working while a turn runs, *Asking* on a pending approval (with its reason). Opening one starts
  Tessera's own `dsh web` using the Mac app's bundled CLI, or an installed `dsh` command, on a
  free port with `--no-open`,
  signs the web tile in with its one-time token, and selects that session. The server stops when
  Tessera quits — or crashes. The launcher and transcript panel also offer Open DeepSeek Harness
  to focus the installed Mac app.

- **Enntity ZCode sessions as tiles.** Recent local tasks from the fork's task index appear with
  their title, folder, status, and latest messages. Tessera reads the index and configured CLI
  session database without changing them; archived, deleted, remote, and delegated sessions stay
  off the board. The ZCode chip filters these tiles. Opening one opens that task in Enntity ZCode
  (`enntity-zcode://session/open`, in builds of the fork that route it; older builds only come
  forward). Show Transcript in the tile's menu keeps it in Tessera.

- **Antigravity app conversations as tiles.** Recent top-level conversations from Antigravity's
  own stores appear with their messages, tool runs and state. Antigravity has no link to a
  conversation, so opening a card brings the app forward and presses that conversation's row in
  its sidebar through Accessibility (Settings ▸ General ▸ Agent apps). Without that access, or
  for a conversation the sidebar doesn't list, Tessera says so and Antigravity stays where it was.

- **Shut down & resume.** Quit Tessera (or shut tiles down) and every agent comes back in the same
  conversation — including ones you typed into a shell yourself, and through your own launchers
  (`codex-work` resumes as `codex-work resume <id>`). A tile that is shut down, exited or failed
  opens to a Resume / Restart button (⏎ presses it), never a dead terminal. How:
  - zsh and fish tiles report each command as typed (launchers and aliases included) and when they're
    back at the prompt, via hooks loaded after your own startup files (files untouched; reports carry
    a per-tile secret so printed output can't forge them).
  - Claude Code / Grok started directly get an assigned `--session-id`; otherwise the session file
    the tool writes (same folder, just after start) is matched to the tile. Two agents started in the
    same folder within a minute aren't guessed at.
  - Devin sessions bind through the live session lock whose process belongs to that terminal,
    then resume with `devin -r <id>`. Animated approval choosers still count as waiting for you.
  - If a resume fails fast (deleted session, older CLI, a launcher with its own session store), the
    tile says so and starts a fresh session instead — you never land on a dead error. If the tool
    isn't found at all (say, after a toolchain switch), the tile shuts down and keeps its
    conversation for Resume.
  - Agents you exited come back as a shell in their last folder. bash tiles resume what Tessera
    launched but don't track commands typed into them; so do other login shells (tcsh, nu, …),
    whose launches run through zsh.

- **Filter.** Just type on the board (or ⌘F): the board narrows in place, as you type, to the tiles
  whose title, folder, question or error, tab, state, or visible text (a terminal's screen, a
  conversation's latest messages, a page's address) has every word, and lights the words up in
  titles and folders. ⏎ opens the first one, the arrows move among them, Esc shows everything
  again. Chips at the right of the tab strip narrow by state and kind — Needs you, Working,
  Terminals, Claude, Codex, dsh, ZCode, Antigravity, Jobs, Web — each with how many tiles it would show; a chip appears only
  while it has something to narrow. Chips of one sort widen each other (Claude or Codex), the two
  sorts and the text narrow each other (Claude, working, "auth"), all within the tab you're on.

- **Watch dock.** ⌘D keeps a tile open beside the board (up to two, stacked, in a column left of
  the accounts): a terminal you can type into, a page, a dsh session's live page, a Claude or
  Codex conversation's transcript, all live while the board carries on. Each has a compact header:
  what it is, its state, its menu, open full size, undock. A terminal or page is in one place at a
  time, so opening a docked tile (a click on it, ⏎, ⌘J, a row in the lane) puts the keyboard in
  its dock panel, whose edge lights up; ⌘W or ⌘⏎ goes back to the board. Its tile on the board wears
  a small mark. A docked terminal is drawn a little smaller, and the dock starts wide enough for
  its 80 columns; drag the dock's edge to resize it. A third tile docked lets the oldest go;
  closing a docked tile undocks it. What is docked and how wide are kept with the board. In a small
  window the accounts, then the lane, make way for it.

- **Tile size.** ⌘- shows more of a busy board at once, ⌘= makes tiles larger, ⌘0 is the standard
  size again: the board scrolls only when tiles would get smaller than the size you chose.

- **Tile states, the same at every size.** Colour means state and nothing else. *Idle*: nothing.
  *Working*: a cyan pill, and a highlight sweeping the line under the header (or the progress the
  program reports, a page's load included). *Asking*: an amber pill and edge with a glow, and
  the question itself called out on the tile. *Done*, not yet seen: a mint dot after the title and
  a faint edge, nothing moving. *Failed*: a coral pill and edge, and `exit 1` (or the error) in the
  footer. The selected tile has a ring outside its edge, whatever its state. Every tile's footer
  says where it lives (folder or site) and when it last did anything; hover for the full title.

- **Web tiles.** Live, scaled WKWebViews; unread counts in titles (`(3) Inbox`) raise attention.
  A page that doesn't load says why: in its tile's footer, and along the bottom of its open panel.

- **Accounts sidebar.** Remaining balance / plan headroom with one-click top-up: OpenRouter,
  DeepSeek, Moonshot, OpenAI and Anthropic (admin-key spend vs. budget), xAI, ChatGPT/Codex plan
  limits (from local Codex logs), the Claude plan, and a custom provider for any JSON balance
  endpoint. Keys live in the login Keychain. A card that needs something from you says what, and
  clicking it does it.

- **Claude plan.** Usage counted from your local transcripts, a limit Claude Code runs into shown
  with when it resets, and — once you choose Show plan limits and agree — the official 5-hour and
  weekly limits: every 10 minutes Tessera starts Claude Code out of sight in your home folder,
  opens its `/usage` screen, reads the two limits and quits. No prompt is sent, no tokens are used
  and no conversation is saved; your settings and hooks are left as they are. Stop Checking Plan
  Limits (the card's menu) turns it off. Tessera never reads Claude Code's credentials. If Claude
  Code's sign-in in terminals is missing or has run out (`claude auth status`, or a reply refused
  with 401), the card offers Sign in to Claude Code, which runs `claude auth login`.

- **Tabs.** All · your own tabs, in a strip over the board. Drag tiles onto a tab (or Move to
  Tab); new tiles land in the tab you're viewing, as does a Claude or Codex app conversation
  started there once its tile appears (a new tile drops the filter, so it always shows); each tab
  shows a count and a dot in the colour of the most pressing thing waiting in it. ⌘1 and ⌘3…9
  switch. The selection is always a tile the board shows. Board commands (Mark All Seen, Close
  Exited, …) act on the tiles on show: the tab being viewed, as filtered.

- **Close with Undo.** Closing a tile never silently destroys work. A toast offers Undo for a few
  seconds, ⌘Z (Edit ▸ Undo Close Tile) brings it back later, and ⌘K lists the last 20 closed tiles
  as "Reopen …", across restarts. A terminal comes back in its folder and, if it ran an agent, in
  the same conversation; a web tile at its address; a hidden Claude or Codex conversation
  reappears. Each returns to its place and tab. While anything is hidden or closed, "N put away"
  at the end of the tab strip lists it all, one click to bring each back (or all of them).

- **Machines.** Top-bar chips for this Mac and any SSH hosts (e.g. DGX Sparks): two labelled
  bars — GPU (CPU where there is no GPU to read) and memory — mint with headroom, amber busy, coral flat out;
  temperature and GPU watts under the name; hover for details, click a remote to open an ssh tile. A tile running
  `ssh` is named after its machine and says so in its footer, in place of the local folder.

- **Privacy mode (⇧⌘P).** For screenshots and video: terminal and conversation text become
  word-length bars in place, web pages a coarse mosaic. Everything keeps moving.

- **iPhone / iPad.** Pair by scanning the QR code in Settings → iPhone with the Camera. The phone
  gets a "Needs you" queue (in ⌘J's order), live mini tiles, a terminal view (reader mode that
  re-wraps text, or the exact screen with pinch-zoom), one-tap answers (`1 2 3 y n ⏎`, esc, ^C,
  arrows), transcripts, launching, and the accounts panel.

## Mouse and keyboard

Every gesture means the same thing on every kind of tile.

| Gesture | Action |
|---|---|
| Click a tile · ⏎ on the selection | Open it: terminals, web and dsh tiles zoom open in place (a docked one gets the keyboard where it is, in the dock); a Claude, Codex, Enntity ZCode or Antigravity conversation opens in its app. With a panel open, a click on another tile goes straight to that one. A double-click is a click |
| Click outside the panel (not on a tile) · ⌘⏎ · ⌘W | Back to the board; the tile stays selected. From a docked terminal or page too: it stays docked |
| Esc | Back to the board from a transcript or a terminal that has ended. A live terminal or page gets the key itself (agents use it to interrupt) |
| ⌘⏎ (board) | Open the selected tile |
| ⌘W (board) | Close the selected tile, with Undo; a Claude or Codex conversation is only hidden. In another window (Settings), ⌘W closes that window |
| Hover ✕ | Close the tile, with Undo. On a Claude or Codex conversation the button is an eye (Hide): nothing is stopped |
| Hover ✓ (tile or lane row) · Dismiss Question / Mark as Seen | Take it out of what needs you without answering: a question you won't answer in text is set aside (it isn't raised again while it stays on screen; the next one is), a result counts as seen. Mark All Seen does it for the whole tab |
| ⌘Z · Undo in the toast | Bring back the tile just closed or hidden, where it was (in a text field, ⌘Z undoes typing as usual) |
| ←↑→↓ | Move the selection across the grid; it stops at the edges and a scrolling board follows |
| ⌘[ ⌘] | Previous / next tile, round and round. With a tile open, the open tile changes in place (a Claude or Codex conversation shows its transcript; ⌘O goes to the app), passing over docked tiles |
| ⌃Tab | Back to the tile opened before this one; again to return |
| ⌘D | Dock the open or selected tile beside the board, or undock it (also the button on the open panel, and ✕ on a docked tile). Docked from its open panel, a tile keeps the keyboard |
| ⤢ on a docked tile | Open it full size, out of the dock; ⌘D there puts it back |
| Drag the dock's left edge | Make the dock wider or narrower |
| ⌘= / ⌘- / ⌘0 | Larger tiles / smaller tiles, so more fit / the standard size (also in the View menu) |
| Right-click · ⋯ in the open panel or on a docked tile | Open · Open in app / Show Transcript · Continue in Terminal · Dock / Undock · Rename… · Shut Down / Resume · Restart / Reload · Open in Browser · Mark as Seen · Move to Tab · Close / Hide — whichever apply |
| Drag | Reorder tiles; drop one on a tab to file it there, or on the dock to dock it |
| Type on the board · ⌘F | Filter the board in place, as you type. ⏎ opens the first tile found, ←↑→↓ move among those found, Esc shows everything again |
| ⌘K | Find or do anything. Typing finds tiles first — by title, folder, question or error, tab or state (`failed`, `asking`), hidden conversations included — and ⏎ goes to the top one. Below them: Open a URL, New …, the board commands, Reopen … (closed tiles), Run …, Ask Claude / Codex app …, web search. With nothing typed: what can be started, what needs you, and the commands that have something to do |
| ⌘T / ⇧⌘T / ⌥⌘T | New shell / Claude Code / Codex (in the selected tile's folder) |
| + New (top bar) | A shell at once; the arrow beside it lists everything else that can be started, and the folders to start it in |
| ⌘N | The launcher: ⌘K with only what can be started, so a few letters and ⏎ start it. Type a path (`~/…`, `/…`) or a recent folder's name and ⏎ to choose where; the folder at the field's right is where it will start, and a click there picks another or makes it the default |
| ⌘O · Ask (top bar) | The overseer's chat, opened like any tile; ⌘O again puts it away. A question typed into ⌘K ("How is the port going?") can be put to it from there |
| ⌘L | New web tile; with a web tile open, its address field |
| ⇧⌘J | Triage the queue one item at a time: answer, mark seen, restart, open, or skip |
| ⌘J | The next thing that needs you: questions, then failures, then unseen results, oldest first. Pressed again it moves on from the tile you're on once you have seen it, also when that one opened in its app |
| Asking · Failed · Done · Working (top bar) | Open the next tile in that state, oldest first (a counter shows only while something is in its state) |
| ⌘1 / ⌘3…9 | All / your tabs |
| ⌘2 | Only what needs you, in the tab you're on (the Needs you chip); again for everything |
| Click a row in the lane | Open that tile, as a click on it does. Hovering a terminal's question: `1 2 3 y n ⏎` answer it in place, ✓ dismisses it |
| ⌥⌘\ / ⌘\ | Toggle the Needs-you lane / the accounts sidebar (also in the View menu) |
| ⇧⌘P | Privacy mode |
| ⌥⇧⌘W / ⌥⇧⌘R | Shut down / resume all terminals |
| Board menu · ⌘K | Mark All Seen · Close Exited · Restart Failed · Hide Idle Conversations · Show Hidden Conversations, each for the tab being viewed |

An open panel lists its keys along its bottom edge. New tiles open at once, wherever they come from (⌘T, ⌘L, the palette, a preset, a machine chip,
Continue in Terminal, a link clicked in a terminal). Tabs, the filter and its chips, the top-bar
counters and ⌘1…9 close an open panel before they act. Rename… gives any tile a name of your own, kept with the board; an
empty name goes back to the tile's own title.

## Build and run

Source builds require macOS 15+, Xcode 26 (Swift 6), and Node 22.13+. The app bundles Node
and Accord; end users need no separate runtime. The iOS companion needs iOS 17+.

```bash
swift test                          # core tests (parsers, attention, layout, usage APIs, TLS channel)
scripts/build-app.sh                # → .build/app/Tessera.app (release)
open .build/app/Tessera.app
```

`build-app.sh` signs with `$TESSERA_CODESIGN_IDENTITY` (`-` for ad-hoc), or else the first
code-signing identity in your keychain, and prints which. A stable identity keeps macOS permissions
across rebuilds.

On first use macOS asks for: **Accessibility** (to place the Claude/Codex window where a tile
opens), **Notifications** (attention alerts while Tessera is in the background), **Local Network**
(only if you turn on the iPhone link), and **Keychain** access for the API keys you give usage
providers. Everything else is optional and detected: the agent CLIs, the Claude and Codex apps,
dsh, and zsh or fish for command tracking. Machine chips read the host Accord daemon; sensor
availability depends on its platform plugin. Missing temperatures or other sensors stay unknown.

iOS (needs XcodeGen and the Metal toolchain SwiftTerm's shaders use):

```bash
brew install xcodegen
xcodebuild -downloadComponent MetalToolchain
cd Apps/TesseraIOS && xcodegen generate && open TesseraIOS.xcodeproj
```

Development helpers: `scripts/debug-run.sh <png> "<actions>"` builds a debug copy with its own data
folder, runs scripted actions in it (`launch=cmd;url=…;select=title;open;key=down,return;cmd=k;`
`type=text;click=title;hover=title;chip=claude;dock=title;ctrl=tab;undo;run=closeExited;dump=state.json;shot=now.png;wait=2` — the full
list is in `Sources/TesseraMac/DebugActions.swift`) and writes window captures to the PNG. Its clicks and keys
land while the copy is in the background. A scripted run never opens the Claude or Codex app (it
records what it would have opened), and the copy posts no notifications. With
`TESSERA_DEBUG_HOME=<dir>` its board has none of your own app sessions on it.
`scripts/demo-shot.sh` makes the screenshot above from made-up data only: invented Claude and Codex
conversations in a throwaway home folder (`scripts/demo/make-fixtures.py`), mock agent CLIs in the
terminals (`scripts/demo/mock.sh`) and mock pages. `scripts/demo-shot.sh full` makes a busier one
([docs/tessera-full.png](docs/tessera-full.png)): 30 tiles, with fixed readings for four made-up
Sparks and six accounts (`scripts/demo/*.json`, through the debug build's `vitals=` and `accounts=`).
`swift scripts/make-icons.swift` regenerates the icons.

## Architecture

```
Sources/
  TesseraKit/     cross-platform (macOS + iOS)
    Core/         models, attention tracker, tile search and the board's filter, grid layout, the
                  dock's and the columns' rules, Keychain
    Terminal/     text/block renderer, snapshot encoder, display-only mirror
    Transcripts/  Claude, Codex and dsh transcript parsers (incremental)
    Usage/        provider request builders and response parsers
    Remote/       wire protocol, TLS-PSK channel + framer, client session
    UI/           design tokens (Style), tile card and its states, thumbnails, conversation view,
                  usage rows
  TesseraHost/    macOS: PTY sessions, desktop-app watcher, window placement,
                  web tiles, usage service, workspace, remote server
  TesseraMac/     the macOS app (SwiftUI)
Apps/TesseraIOS/  the iOS app (XcodeGen project over TesseraKit)
```

The Mac is the host: it owns processes, reads the desktop apps' session stores, and holds secrets.
Remote clients see `TileInfo` for every tile and stream full content only for tiles on screen:
a terminal snapshot (escape-sequence re-creation of the screen plus scrollback) followed by the
live byte stream, which the client feeds into its own SwiftTerm mirror.

**Remote security.** Off by default. TLS with a pre-shared key derived from a 20-character pairing
code (~100 bits); without the code a peer cannot complete the handshake. Anyone with the code can
read and type into your terminals and launch commands, so treat it like an SSH key. Regenerate it
in Settings → iPhone. Over the internet, use Tailscale or a VPN and connect by address.

Network.framework's PSK mode negotiates `TLS_PSK_WITH_AES_128_GCM_SHA256` (no ECDHE), so there is
no forward secrecy: someone who recorded traffic *and* later obtains the code could decrypt it.
Rotating the code limits exposure; an ephemeral X25519 exchange inside the channel is the planned fix.
The host caps paired connections (peers without the code can't take their slots), drops peers that
don't say hello within 10 s, and stops sending to a peer that falls behind, such as a locked phone
(it catches up with fresh state and snapshots once it drains). Pairing links on the phone always
ask first.

## Known limits / next

- Opening a Claude desktop session relies on its `claude://code/continue?session=` deep link.
- The phone reflects the Mac's terminal size; there is no phone-sized re-layout of TUIs.
- No forward secrecy on the remote link yet (see above).
- [Linux support](https://github.com/Enntity/tessera/issues/7) is planned separately; this release requires macOS 15+.
- Inbox delivery requires the recipient to check its inbox; desktop apps do not receive injected prompts.
- Steward is advisory, and Fleet is a read-only view of LLooM. Tessera does not schedule work itself.
- If you scroll back in a Mac terminal, the phone's snapshot and prompt detection follow the scrolled view.
- No push notifications to the phone yet (needs an APNs relay); the phone updates while open.
- Tiles are one size, stepped for the whole board (⌘= ⌘-); a tile can be docked, not pinned in place.
- A docked terminal takes the dock's size, so the program in it reflows as it is docked and undocked.

## License

MIT; see [LICENSE](LICENSE). Third-party components keep their own licenses; see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Tessera is an independent project, not affiliated
with the makers of the tools it works with. Security reports: see [SECURITY.md](SECURITY.md).

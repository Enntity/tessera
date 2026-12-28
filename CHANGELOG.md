# Changes

## Unreleased

- Bundle the published Accord 0.12.0 package: reservations survive a reconnect, a reply to a
  check-in closes it, Antigravity is a supported agent, and a hung GPU driver no longer holds up a
  machine's other readings. Migration 25: an older Accord can't open the database afterwards.
- A machine whose GPU has its own memory shows how full that memory is (VRAM) instead of host RAM,
  with both in its details. Machines that share one memory between CPU and GPU still show MEM.
- Fixed: opening an Antigravity card did nothing with Antigravity 2.43, which serves its interface
  over plain http instead of https.
- An agent in Antigravity's app is recognized as its own card when it uses Tessera's tools, and an
  `agy` terminal that joins Accord no longer gets a second card.
- Opening an Antigravity card selects that conversation in Antigravity. The app has no link to a
  conversation, so Tessera presses the conversation's row in Antigravity's own sidebar through
  Accessibility (the same access window placement uses; Settings ▸ General ▸ Agent apps). The
  first selection takes about two seconds while Antigravity builds its list for Tessera; resting
  the pointer on a card, or moving the selection to it, starts that early, and going through
  several cards is immediate. When it can't be done the board says why: no Accessibility access,
  or a conversation Antigravity doesn't list in its sidebar.
- The board costs less while it sits. Codex titles, Accord reports, redaction for the steward and
  session-id checks each repeated work every few seconds that is now done once.
- Fixed: the first drag on a board sorted by recent use rearranged every tile, because the board
  switched to a stored order it had never shown. Dragging now starts from the order on screen.
- Fixed: with a tile open, ⌘] went back and forth between two tiles. Paging no longer moves each
  tile paged to up to the front of a board sorted by recent use.
- Fixed: going from one open tile to another with a double-click, the second click landed in the
  new panel or closed it.
- An Antigravity chip filters the app's conversations and `agy` terminals. A related session's
  state reads in words in a tile's menu, and opening one from there behaves like any other open.
  Notifications say "failed", not "is failed"; triage answer keys show their number once; the
  Accessibility line in Settings follows System Settings when you come back.
- Fixed: a question from a session linked to a tile (a job it started, a conversation reporting to
  it) showed on the tile as "Waiting for an answer" with nothing asked, and a failed one showed
  nowhere. The tile and its Needs-you row now say whose question it is and what it asks, and the
  row, ⌘J, triage and a notification open that session, not the terminal it reports to. A linked
  session that failed gets a row of its own under Failed until you have seen it.
- Closing a terminal that is in the middle of something asks first: one that is working, asking or
  starting, or a shell with a program running in it. Undo brings back the tile and an agent's
  conversation, not the process, and the question says so. Idle tiles close as before. Shut Down
  All Terminals says how many it stops and how many of those are busy before it does, and leaves
  the overseer running.
- Fixed: with the overseer asking, ⌘J opened its panel and the next ⌘J shut it, over and over,
  so nothing waiting behind it was reached. ⌘J leaves the panel showing and goes on from it.
- Fixed: with the overseer's panel or triage showing, ⌘T, ⌘F and ⌘J opened a tile or typed a
  filter behind it. Whatever acts on the board puts the panel away first.
- A live transcript no longer jumps to the bottom on every new line while you are scrolled up
  reading. It follows only while its end is on screen; otherwise a Latest button takes you back.
  (With tool runs folded, as in the overseer's panel, it also follows a run that ends the list.)
- Fixed: in ⌘K, Accord's results arriving a moment after the rest moved the highlight onto a
  different row. The highlight stays on the row it was on.
- Removing an account, hiding the fleet and making a new pairing code ask first and say what goes
  with them (the Keychain key; the saved address and key; every paired iPhone). Deleting an agent's
  schedule asks too, and says so when Accord didn't delete it. Delete Tab asks when the tab has
  tiles in it.
- Fixed: "Other Host…", "Fleet Settings…", the accounts sidebar's + and the iPhone card opened
  Settings on whichever tab was last shown. Each opens its own.
- An agent's answer options in the lane show in full: side by side while they fit, otherwise one
  to a row on up to three lines, each with its whole text under the pointer.
- Smaller fixes. The lane's Reply field gives the keyboard back when you send or press Esc. An
  answer typed in triage straight after the last one is no longer dropped (only a stray second
  click is). Going to a tile in another tab (⌘J, ⌘K, a notification) goes to that tab instead of
  All, and keeps a filter that still shows the tile. The Dock badge and the lane's header show the
  same number, what is asking or has failed; results to look over are counted as "to review".
  Icon-only buttons have names for VoiceOver. An agent app installed while Tessera runs is found
  when you come back to Tessera. The File menu lists New Claude Code and New Codex only when they
  are installed, and ⌘K no longer offers an app that would open without the text you typed.

- Antigravity app conversations show what they say and what they're doing. Tessera reads the
  app's `conversation_summaries.db` and each conversation's step store (Antigravity 2.36) instead
  of its summary protobuf. Cards show your messages, the agent's replies, its tool runs (by the
  app's own summary of each) and errors. They mark a run that is going as working, a tool waiting
  for your approval as asking ("Approve run_command"), a finished reply as done, and a turn that
  ended on an error as failed. Asking and working only count while the app is running. Untitled
  conversations take their first message as a title. Conversations the `agy` CLI ran, and
  subagents' runs, no longer get cards of their own: a CLI conversation is its tile's, and a
  subagent belongs to the conversation that started it. A store caught mid-write keeps the last
  reading instead of dropping the cards.
- `agy` tiles bind and resume conversations named with `-r` or `--resume` (agy 1.5's aliases for
  `--conversation`), and a signed-out `agy`'s login chooser shows as waiting on you, not idle.
- Tabs keep themselves. Work an agent starts goes in the tab of the session that started it, and
  moves with it: Claude app side sessions and forks (`spawnedFrom`, `forkedFromSessionId`) and
  tiles an agent opens with `open_tile`. With Settings ▸ General ▸ Tabs ▸ "Keep my tabs
  organized" (on by default), the steward's model looks over the board at most every two minutes,
  only after it has changed, and files every tile you haven't placed yourself, making tabs as
  needed and putting away the tabs it made once they are empty. Its moves wait in the tab strip
  ("N to file": one at a time, File All, Not These) unless "File without asking" is on. Tabs you
  made, and tiles you dragged onto a tab or back to All, stay where you put them; renaming a tab
  Tessera made makes it yours. Tabs saved before this are yours.
- Fixed: typing a new name after Rename… went to the board's filter instead of the name. The
  name field in a tile's or tab's popover now takes the keyboard as it opens, and the board takes
  no typing while a name is being typed.
- Tile titles come from their origin, and renames write through to it. Shells, custom terminals
  and pages keep Tessera's name (an empty one goes back to the program's own title); agent
  terminals show the bound session's own name — Claude's transcript `customTitle`, Codex's
  `thread_name`, Devin's `sessions.title` — or its terminal title until the session is bound;
  app conversations keep the app's name. Accord records no longer overlay a tile's title, and
  the old saved custom-title and agent-title layers are dropped on load.
- Rename… and `rename_tile` (`tessera rename <tile> <name…>`) act at the source: Tessera-owned
  tiles rename at once; Claude, Devin, omp and Antigravity (`agy`, new flavor) get `/rename` typed
  at the idle prompt through the usual wake rules (yours queues, another agent asks first unless
  the overseer policy allows); Codex terminals and app threads go through `codex app-server`
  `thread/name/set`; every other source refuses with a "This source can't be renamed: …" reason.
  A queued rename can fail later — an expired wait or a tile that went away — and an Accord
  requester hears `Couldn't rename <tile>: <reason>` back.
- Each tile reports `rename`/`renameReason` in its Accord session-report. Accord rename requests
  are a dedicated queue Tessera drains each pass (`bridge-renames` → `bridge-rename-result`), each
  under its stable request id so a re-served row can't queue twice; a refusal reports the reason and
  the requester hears "Couldn't rename …" exactly once. Typed renames wait for the agent itself in
  the tile's foreground — a shell back at its prompt refuses. `accord.setTileTitle` and the operator
  title layer are gone, as is the menu's "Named by:" row; the rename field explains why a source
  can't be renamed instead of pretending to work.
- Fixed: tile titles flickered every five seconds. Each Accord pass published the tile records
  once without the agent record and again with it, so a tile named by Accord's operator, overseer,
  agent or peer layers flashed its other title between the two writes — and lost it for a whole
  pass whenever `find` failed. The merge now happens in memory and publishes once; a missed `find`
  keeps the agent fields the tile already had.
- Closing a tile whose agent holds a shared reservation now asks first, naming the resource and
  its deadline, since Accord releases it 15 minutes after the agent ends; `close_tile` refuses
  such a tile unless forced. Tessera re-reports live tiles at least hourly so idle tiles stay
  reachable on Accord, and reports tiles closed while it wasn't running (never on a failed or
  partial restore).
- Fixed: the overseer card's line could be the steward's board brief, but opening the card never
  showed it. The panel now pins the full brief above the chat or terminal (attention rows open
  their tile, it collapses until a newer brief lands, and "Ask Tessera about this" follows up), and
  the card captions its line "Latest reply" or "Board brief" with its age.
- Agents can open tiles too: `open_tile` (`tessera open <agent> <cwd>` / `tessera reopen <tile>`)
  starts a shell, claude, codex, devin or omp tile in an existing directory — quietly, without
  touching your view — optionally titled, resumed from a session id, or handed a first prompt
  through the usual wake rules, and brings back a Recently closed tile by id. A per-caller
  hourly cap (Settings → Agents) and an `opens.log` audit trail sit beside `closes.log`, and a
  queued prompt is never typed into a shell's own prompt.
- Agents can tidy the board: `close_tile` (`tessera close <tile> [--force]`) closes an idle tile
  or agent exactly as your own Close does — same toast and Undo — and dismisses a desk card.
  A working, asking or busy tile refuses unless `--force` puts a Close/Don't card on your desk,
  and the overseer's own tile is never closed. Shells running an agent CLI that shell
  integration missed now pick the agent up, so they resume as it.
- Fixed: a wake-approval card no longer makes its target tile look like it is asking (and no
  longer offers the terminal answer keys that would type into it). The card is its own lane row
  with its own choices, and dismissing a tile still clears a real linked session's question.

- Agents can wake an idle agent tile with a prompt: an Accord `native-prompt` delivery (or the new
  `send_to_tile` tool / `tessera send`) is typed at its prompt once it sits idle — never into a
  shell, a busy or asking tile, or one you've just typed into. Settings chooses who may skip the
  approval card (the overseer by default), a tile's menu can make every wake for it ask first, and messages
  for desktop-app conversations offer Open and Copy instead. The tile card shows the message and
  where it got to.
- Fixed: a finished overseer turn no longer lists its tile a second time under To review or
  Can be put away — its own card stands for it — and reading its reply marks the tile seen.
- Hovering an account card now shows its full text, and clicking it opens the provider's account
  page (or Copy Link from its menu).
- Fixed: Accord display names and summaries stopped reaching the board whenever Accord rejected one
  tile's report (its clock can run a fraction of a second behind ours). One bad report no longer
  stalls the sync.
- Fixed: tiles no longer hang silently in shell startup. A tile waits out a macOS folder-permission
  dialog instead of spawning into a blocked open, flags a shell still in its startup files after
  15 seconds, and no longer leaves earlier tiles' PTY masters open in every new shell.
- Fixed: a machine that was answering no longer flashes offline over one missed poll (a Wi-Fi or
  tunnel hiccup). Its last reading holds for up to 10 seconds of misses before it shows offline.
- **Names and addresses from Accord**: a name given to a tile's session in Accord (`accord_title`,
  from Accord's next release) shows as the tile's title unless you named the tile yourself. The
  `board` listing agents read now gives each tile's Accord address and the age of its summary.
  Tessera's agent tools stay read-only.
- ⌘O (and Ask in the top bar) opens a chat with the overseer: an agent in a tile of its own that answers
  for the whole board and directs agents through Accord. A question typed into ⌘K can be put to it.
- The overseer talks from a Tessera card at the top of the Needs-you lane, which opens a pop-up chat
  panel: its Claude transcript rendered as a conversation, tool runs collapsed to one line, and a
  terminal view when it asks for permission. The card, panel and a spinning orb carry an aurora look,
  the overseer tile stays off the grid and out of the board's counts, and replies arriving while the
  panel is open are already read. Conversation panels also break assistant text into markdown blocks:
  lists, headings and fenced code.
- + starts a shell at once and lists everything else that can be started beside it. ⌘N is a launcher
  for only what starts something.
- New tiles can start in any folder: type a path or a recent folder's name in the launcher, or pick
  one from the folder shown there. A selected conversation's folder is used the way a terminal's is.
- Fixed: reading Claude Code's `/usage` in the background could leave a finished Claude Code process behind each time, one every ten minutes or so, until Tessera quit. Tessera now waits for every process it starts in a terminal, including one it had to stop.
- Bundle the published Accord 0.10.0 package: schedules gained persistent, pause, coalescing and retention; a send to a retired address follows its live successor; `bridge-inbox` resolves the tile's live agent and `bridge-unread` reports unread deliveries; migration 24 adds Messenger identity claims. The dependency lock records the release archive and every bundled file's SHA-256 digest.

## 0.2.0 — source release

- Agents can inspect Fleet resources through CLI/MCP, including owner, queue, expiry and freshness.
- The Needs-you lane separates questions, failures, results to review, and suggested cleanup.
  ⇧⌘J opens one-item triage with keyboard answers, restart, mark-seen and skip actions.
- Devin terminal sessions bind to their live session locks and resume after restart. Animated
  approval prompts are recognized while output continues.
- Fleet job tiles are opt-in; failures, stalled work and leases needing attention remain visible.
- Agent services start at application launch. MCP tool discovery works before the app opens.
- Privacy covers agent API content reads; stale Steward responses are discarded and cleanup
  suggestions are rechecked before closing tiles.
- The integration installer supports Claude Code, Codex and Devin, preserves existing MCP
  registrations and skill backups, and reports path conflicts instead of overwriting real files.
- Source installation, first-run setup, contributor checks, CI packaging, and the signed-release
  procedure are documented. Public binary distribution still requires signing and notarization.

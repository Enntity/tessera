import AppKit
import ApplicationServices
import TesseraKit

/// What the search needs of an accessibility element, so the walk can be tested on a made-up tree.
protocol RowNode {
    var role: String? { get }
    var url: URL? { get }
    var rowChildren: [Self] { get }
}

/// Selects a conversation in an app that has no link to one, by pressing the conversation's row in
/// the app's own list through Accessibility — the click the user would make. Antigravity's rows
/// are links to `/c/<id>` on the page the app serves itself (`AgentApp.conversationRow`).
public enum ConversationRows {
    public enum Outcome: Equatable, Sendable {
        case selected
        /// The app's list is up, and this conversation isn't in it.
        case notListed
        /// The app or its list never came up in time.
        case timedOut
    }

    // MARK: Finding the row

    /// The link to `path` among the app's own pages, and whether any conversation is listed there
    /// yet (the list is built a moment after the app is asked for it). A page the app is browsing
    /// from the web is never walked, and only a link within its page's own server is ever pressed.
    static func find<N: RowNode>(_ path: String, in roots: [N], budget: Int = 20_000) -> (row: N?, listed: Bool) {
        let rows = String(path[...(path.lastIndex(of: "/") ?? path.startIndex)])
        var left = budget, listed = false
        func walk(_ node: N, _ depth: Int, page: URL?) -> N? {
            guard left > 0, depth < 120 else { return nil }
            left -= 1
            var page = page
            let role = node.role
            if role == "AXWebArea" {
                // Before a page loads its area has no address yet, and none of its links count.
                page = node.url
                if let page, !isLocal(page) { return nil }
            } else if role == "AXLink", let url = node.url {
                guard let page, sameServer(url, page) else { return nil }
                if url.path == path { return node }
                if url.path.hasPrefix(rows) { listed = true }
            }
            for child in node.rowChildren { if let hit = walk(child, depth + 1, page: page) { return hit } }
            return nil
        }
        for root in roots { if let hit = walk(root, 0, page: nil) { return (hit, true) } }
        return (nil, listed)
    }

    /// Antigravity serves its own interface at `127.0.0.1:<port>`: over https once, plain http
    /// since 2.43. A preview of a local server can share that address, but not a conversation's id.
    static func isLocal(_ url: URL) -> Bool { ["http", "https"].contains(url.scheme) && url.host == "127.0.0.1" }

    static func sameServer(_ a: URL, _ b: URL) -> Bool { a.scheme == b.scheme && a.host == b.host && a.port == b.port }

    // MARK: Pressing it

    private struct Element: RowNode {
        let ax: AXUIElement
        func value(_ name: String) -> AnyObject? {
            var out: CFTypeRef?
            return AXUIElementCopyAttributeValue(ax, name as CFString, &out) == .success ? out : nil
        }
        var role: String? { value(kAXRoleAttribute) as? String }
        var url: URL? { value(kAXURLAttribute) as? URL }
        var rowChildren: [Element] { (value(kAXChildrenAttribute) as? [AXUIElement] ?? []).map(Element.init) }
    }

    /// Chromium apps build their accessibility tree only when asked to.
    private static let treeSwitch = "AXManualAccessibility" as CFString
    /// How long an app's tree stays on after the last use of it, so going through several of its
    /// conversations is immediate. After that it is switched back off: keeping it costs the app.
    static let keepTree: TimeInterval = 120

    private static let queue = DispatchQueue(label: "tessera.conversation-rows", qos: .userInitiated)
    /// On `queue`: the latest selection asked of each app, and the apps whose tree is held on (with
    /// the switch-off waiting for each, and whether it was off before us).
    private nonisolated(unsafe) static var latest: [String: Int] = [:]
    private nonisolated(unsafe) static var held: [pid_t: (restore: Bool, release: DispatchWorkItem)] = [:]

    /// Gets the app's list ready ahead of a selection (the pointer is on its tile): the tree takes
    /// a couple of seconds to build the first time.
    public static func warm(bundleID: String) {
        guard WindowPlacer.isTrusted else { return }
        queue.async { _ = application(bundleID).map(hold) }
    }

    /// Presses the row that links to `path` in the app `bundleID`, waiting while the app starts and
    /// lists its conversations. A later call for the same app replaces this one. `done` is called
    /// on the main queue unless the call was replaced.
    public static func select(_ path: String, bundleID: String, timeout: TimeInterval = 20,
                              done: (@Sendable (Outcome) -> Void)? = nil) {
        queue.async {
            let turn = (latest[bundleID] ?? 0) + 1
            latest[bundleID] = turn
            attempt(path, bundleID: bundleID, turn: turn, deadline: Date().addingTimeInterval(timeout), unlisted: 0, done: done)
        }
    }

    private static func attempt(_ path: String, bundleID: String, turn: Int, deadline: Date, unlisted: Int,
                                done: (@Sendable (Outcome) -> Void)?) {
        guard latest[bundleID] == turn else { return }
        func finish(_ outcome: Outcome) { if let done { DispatchQueue.main.async { done(outcome) } } }
        var unlisted = unlisted
        if let app = application(bundleID) {
            let found = find(path, in: windows(hold(app)))
            if let row = found.row {
                AXUIElementPerformAction(row.ax, kAXPressAction as CFString)
                if let window = row.value(kAXWindowAttribute) { AXUIElementPerformAction(window as! AXUIElement, kAXRaiseAction as CFString) }
                return finish(.selected)
            }
            // A list that is up may still be filling in: a few more looks, then it isn't there.
            if found.listed {
                unlisted += 1
                if unlisted > 6 { return finish(.notListed) }
            }
        }
        guard Date() < deadline else { return finish(.timedOut) }
        queue.asyncAfter(deadline: .now() + 0.15) {
            attempt(path, bundleID: bundleID, turn: turn, deadline: deadline, unlisted: unlisted, done: done)
        }
    }

    private static func application(_ bundleID: String) -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first { !$0.isTerminated }
    }

    /// The app's accessibility element, with its tree switched on (and due to go off again).
    private static func hold(_ app: NSRunningApplication) -> AXUIElement {
        let pid = app.processIdentifier
        let ax = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(ax, 1)
        var restore = held[pid]?.restore
        if restore == nil {
            var value: CFTypeRef?
            let on = AXUIElementCopyAttributeValue(ax, treeSwitch, &value) == .success && (value as? Bool) == true
            if !on { AXUIElementSetAttributeValue(ax, treeSwitch, kCFBooleanTrue) }
            restore = !on
        }
        held[pid]?.release.cancel()
        let release = DispatchWorkItem {
            if held[pid]?.restore == true { AXUIElementSetAttributeValue(ax, treeSwitch, kCFBooleanFalse) }
            held[pid] = nil
        }
        held[pid] = (restore ?? false, release)
        queue.asyncAfter(deadline: .now() + keepTree, execute: release)
        return ax
    }

    /// The app's windows, the one in front first.
    private static func windows(_ app: AXUIElement) -> [Element] {
        let root = Element(ax: app)
        var out: [Element] = []
        if let focused = root.value(kAXFocusedWindowAttribute) { out.append(Element(ax: focused as! AXUIElement)) }
        for window in root.value(kAXWindowsAttribute) as? [AXUIElement] ?? [] where !out.contains(where: { CFEqual($0.ax, window) }) {
            out.append(Element(ax: window))
        }
        return out
    }
}

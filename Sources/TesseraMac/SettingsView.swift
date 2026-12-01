import CoreImage.CIFilterBuiltins
import SwiftUI
import TesseraHost
import TesseraKit

/// The Settings window's tabs. What leads to Settings picks the one it is about first
/// (`AppModel.settingsTab`): left to itself the window opens on whichever was last shown.
enum SettingsTab: Hashable {
    case accounts, machines, fleet, agents, iPhone, general
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TabView(selection: Bindable(model).settingsTab) {
            ProvidersSettings().tabItem { Label("Accounts", systemImage: "creditcard") }.tag(SettingsTab.accounts)
            MachinesSettings().tabItem { Label("Machines", systemImage: "server.rack") }.tag(SettingsTab.machines)
            FleetSettings().tabItem { Label("Fleet", systemImage: AgentFlavor.lloom.symbol) }.tag(SettingsTab.fleet)
            AgentsSettings().tabItem { Label("Agents", systemImage: AgentFlavor.agentDesk.symbol) }.tag(SettingsTab.agents)
            RemoteSettings().tabItem { Label("iPhone", systemImage: "iphone") }.tag(SettingsTab.iPhone)
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }.tag(SettingsTab.general)
        }
        .frame(width: 620, height: 520)
        // Native controls, in Tessera's type and colors rather than the system's.
        .font(Style.body)
        .tint(Style.control)
        .scrollContentBackground(.hidden)
        .background(Style.deck)
    }
}

private extension Text {
    /// The small print under a setting.
    func note() -> some View { font(Style.ui(.label)).foregroundStyle(Style.dim) }
}

struct ProvidersSettings: View {
    @Environment(AppModel.self) private var model
    @State private var kind: UsageProviderKind = .openrouter
    @State private var name = ""
    @State private var key = ""
    @State private var budget = ""
    @State private var customURL = ""
    @State private var customHeader = ""
    @State private var customPath = ""
    @State private var customTopUp = ""

    var body: some View {
        let usage = model.workspace.usage
        VStack(alignment: .leading, spacing: Style.Space.l) {
            List {
                ForEach(usage.configs) { config in
                    HStack {
                        Image(systemName: config.kind.spec.symbol).frame(width: 20)
                        VStack(alignment: .leading) {
                            Text(config.name)
                            Text(config.kind.spec.keyHint == nil ? "No key needed" : (usage.hasKey(config.id) ? "Key saved in Keychain" : "No key")).note()
                        }
                        Spacer()
                        if let budget = config.monthlyBudget {
                            Text("Budget $\(budget.formatted(.number.precision(.fractionLength(0))))").note()
                        }
                        Button(role: .destructive) { model.removeAccount(config.id, named: config.name) } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless)
                            .named("Remove \(config.name)")
                    }
                }
                .onMove { usage.move(fromOffsets: $0, toOffset: $1) }
            }
            .frame(maxHeight: .infinity)

            HStack {
                Text("Keys are stored in your login Keychain and only sent to the provider they belong to. Drag to reorder.").note()
                Spacer()
                Button("Add Account…") { model.showAddAccount = true }
            }
        }
        .padding(Style.Space.xl)
        .sheet(isPresented: Bindable(model).showAddAccount) { addSheet }
    }

    /// A focused sheet: pick a provider, paste a key, Connect — or Cancel / Esc.
    private var addSheet: some View {
        VStack(alignment: .leading, spacing: Style.Space.l) {
            Text("Connect an Account").font(Style.ui(.title, .semibold))
            Form {
                Picker("Provider", selection: $kind) {
                    ForEach(UsageProviderKind.allCases, id: \.self) { k in Text(k.spec.name).tag(k) }
                }
                Text(kind.spec.help).note()
                TextField("Display name", text: $name, prompt: Text(kind.spec.name))
                if let hint = kind.spec.keyHint {
                    SecureField("Key", text: $key, prompt: Text(hint))
                }
                if kind == .openai || kind == .anthropic || kind == .custom {
                    TextField("Monthly budget (USD)", text: $budget, prompt: Text("optional"))
                }
                if kind == .custom {
                    TextField("Balance URL", text: $customURL, prompt: Text("https://api.example.com/v1/balance"))
                    TextField("Auth header", text: $customHeader, prompt: Text("Authorization"))
                    TextField("JSON path to number", text: $customPath, prompt: Text("data.balance"))
                    TextField("Top-up URL", text: $customTopUp, prompt: Text("https://…/billing"))
                }
            }
            .formStyle(.columns)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { closeSheet() }
                    .keyboardShortcut(.cancelAction)
                Button("Connect") { connect() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(kind.spec.keyHint != nil && kind != .custom && key.isEmpty
                              || !budget.isEmpty && UsageProviderConfig.budget(from: budget) == nil)
            }
        }
        .padding(Style.Space.xxl)
        .frame(width: 520)
    }

    private func closeSheet() {
        model.showAddAccount = false
        name = ""; key = ""; budget = ""; customURL = ""; customHeader = ""; customPath = ""; customTopUp = ""
    }

    private func connect() {
        let config = UsageProviderConfig(kind: kind, name: name.isEmpty ? nil : name, monthlyBudget: UsageProviderConfig.budget(from: budget),
                                         customBalanceURL: customURL.isEmpty ? nil : customURL,
                                         customAuthHeader: customHeader.isEmpty ? nil : customHeader,
                                         customJSONPath: customPath.isEmpty ? nil : customPath,
                                         customTopUpURL: customTopUp.isEmpty ? nil : customTopUp)
        model.workspace.usage.add(config, key: key.isEmpty ? nil : key)
        closeSheet()
    }
}

struct RemoteSettings: View {
    @Environment(AppModel.self) private var model
    @State private var revealCode = false

    var body: some View {
        let server = model.server
        HStack(alignment: .top, spacing: Style.Space.xxl) {
            VStack(alignment: .leading, spacing: Style.Space.l) {
                Toggle("Allow the Tessera iPhone app to connect", isOn: Binding(get: { server.isRunning }, set: { model.setRemote($0) }))
                    .toggleStyle(.switch)
                Text(server.status).note()
                Text("Your iPhone finds this Mac over Bonjour on the same network, or by address over Tailscale/VPN. The connection is encrypted with a key derived from the pairing code; anyone with the code can see and type into your terminals.")
                    .note()
                    .fixedSize(horizontal: false, vertical: true)
                GroupBox("Pairing code") {
                    HStack {
                        Text(revealCode ? server.pairingCode : String(repeating: "•", count: 23))
                            .font(Style.mono(.body))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .textSelection(.enabled)
                        Spacer()
                        Button(revealCode ? "Hide" : "Show") { revealCode.toggle() }
                        Button("New Code") {
                            if model.confirm("Make a new pairing code?", "Every iPhone paired with this Mac stops connecting "
                                             + "until it is paired again with the new code.", button: "New Code") {
                                server.regenerateCode()
                            }
                        }
                    }
                    .padding(Style.Space.xs)
                }
                .disabled(!server.isRunning)
                if !server.isRunning { Text("Enable the phone link to set up pairing.").note() }
                if !server.clientNames.isEmpty {
                    Text("Connected: " + server.clientNames.joined(separator: ", "))
                }
                Spacer()
            }
            VStack(spacing: Style.Space.m) {
                if revealCode, let url = server.pairingURL, let image = QRCode.image(for: url.absoluteString) {
                    Image(nsImage: image).interpolation(.none).resizable().frame(width: 200, height: 200)
                        .padding(Style.Space.gutter).background(.white, in: Style.shape(Style.Radius.m))
                    Text("Scan with the Tessera iPhone app").note()
                } else {
                    Style.shape(Style.Radius.m).fill(Style.glass).frame(width: 220, height: 220)
                        .overlay(Text("Show the code to\ndisplay the QR").multilineTextAlignment(.center).foregroundStyle(Style.dim))
                }
            }
        }
        .padding(Style.Space.xl)
    }
}

enum QRCode {
    static func image(for text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @State private var trusted = WindowPlacer.isTrusted

    var body: some View {
        @Bindable var workspace = model.workspace
        Form {
            Section("Terminals") {
                Toggle("Resume terminal sessions when Tessera opens", isOn: $workspace.resumeOnLaunch)
                    .onChange(of: workspace.resumeOnLaunch) { _, _ in workspace.save() }
                Text("Claude Code, Codex, Devin, Grok, opencode, omp and Antigravity tiles reopen in the same conversation; shells reopen in their last folder. Off: tiles wait, shut down, until you resume them.").note()
            }
            Section("New tiles") {
                HStack {
                    Text("Default folder")
                    Spacer()
                    Text(workspace.defaultDirectory.abbreviatingHome).foregroundStyle(Style.dim)
                    Button("Choose…") { chooseFolder() }
                }
                Text("Where a new tile starts when the selected tile isn't working in a folder of its own. The launcher (⌘N) starts the next one anywhere: pick a folder there, or type its path.").note()
            }
            Section("Tabs") {
                Toggle("Keep my tabs organized", isOn: $workspace.autoTabs)
                    .onChange(of: workspace.autoTabs) { _, _ in workspace.save() }
                Toggle("File without asking", isOn: $workspace.autoTabsApply)
                    .disabled(!workspace.autoTabs)
                    .onChange(of: workspace.autoTabsApply) { _, _ in workspace.save() }
                Text("Sessions an agent starts (side sessions, forks, tiles it opens) always go in the tab of the one that started them, and move with it. With tabs kept organized, the steward's model (Agents) files everything else you haven't placed yourself, making tabs as needed and putting away the ones it made once they are empty. Tabs you made, and tiles you dragged onto a tab or back to All, stay where you put them. Without filing on its own, its moves wait in the tab strip.").note()
            }
            Section("Agent apps") {
                Toggle("Move and resize app windows to match the opened tile", isOn: $workspace.placeNativeWindows)
                    .onChange(of: workspace.placeNativeWindows) { _, _ in workspace.save() }
                Text("Off: bring the app forward and keep its window size and position.").note()
                HStack {
                    Image(systemName: trusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(trusted ? Style.mint : Style.amber)
                    Text(trusted ? "Accessibility access granted"
                         : "Needs Accessibility access to move other apps' windows and to select a conversation in Antigravity")
                    Spacer()
                    if !trusted {
                        Button("Grant…") {
                            WindowPlacer.requestTrust()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { trusted = WindowPlacer.isTrusted }
                        }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    trusted = WindowPlacer.isTrusted
                }
                Stepper("Show sessions active in the last \(Int(workspace.agents.lookback / 3600)) hours",
                        value: Binding(get: { workspace.agents.lookback / 3600 }, set: { workspace.agents.lookback = $0 * 3600 }),
                        in: AgentAppWatcher.lookbackHours, step: 6)
                    .onChange(of: workspace.agents.lookback) { _, _ in workspace.save() }
            }
        }
        .formStyle(.grouped)
        .padding(Style.Space.gutter)
    }

    private func chooseFolder() {
        guard let folder = model.chooseFolder(from: model.workspace.defaultDirectory) else { return }
        model.workspace.defaultDirectory = folder
        model.workspace.save()
    }
}

/// Machines watched in the top bar. Remote hosts are polled over the user's own SSH config.
struct MachinesSettings: View {
    @Environment(AppModel.self) private var model
    @State private var host = ""
    @State private var name = ""

    var body: some View {
        let monitor = model.workspace.machines
        VStack(alignment: .leading, spacing: Style.Space.l) {
            List {
                ForEach(monitor.ordered) { v in
                    HStack {
                        Image(systemName: v.isLocal ? "laptopcomputer" : "server.rack").frame(width: 20)
                        VStack(alignment: .leading) {
                            Text(v.name)
                            Text(v.isLocal ? "This Mac" : (monitor.config(v.id)?.sshHost ?? "") + " · " + (v.message ?? v.status.rawValue))
                                .note().lineLimit(1)
                        }
                        Spacer()
                        if !v.isLocal {
                            Button(role: .destructive) { monitor.remove(id: v.id) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                                .named("Stop watching \(v.name)")
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            HStack {
                Text("Linux hosts reached with your SSH keys (no password prompts). Reports CPU, NVIDIA GPU, memory and temperature.").note()
                Spacer()
                Button("Add Machine…") { model.showAddMachine = true }
            }
        }
        .padding(Style.Space.xl)
        .sheet(isPresented: Bindable(model).showAddMachine) { addSheet(monitor) }
    }

    private func addSheet(_ monitor: MachineMonitor) -> some View {
        let suggestions = monitor.unwatchedHosts
        return VStack(alignment: .leading, spacing: Style.Space.l) {
            Text("Watch a Machine").font(Style.ui(.title, .semibold))
            if !suggestions.isEmpty {
                Text("From your SSH config").note()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(suggestions, id: \.self) { h in
                            Button(h) { host = h }.buttonStyle(.bordered)
                        }
                    }
                }
            }
            Form {
                TextField("SSH host", text: $host, prompt: Text("gpu-box-1 or user@10.0.0.4"))
                TextField("Name", text: $name, prompt: Text(host.isEmpty ? "optional" : host))
            }
            .formStyle(.columns)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { close() }.keyboardShortcut(.cancelAction)
                Button("Add") {
                    monitor.add(host: host, name: name)
                    close()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!MachineConfig.isValidHost(host.trimmingCharacters(in: .whitespaces)))
            }
        }
        .padding(Style.Space.xxl)
        .frame(width: 480)
    }

    private func close() {
        model.showAddMachine = false
        host = ""
        name = ""
    }
}

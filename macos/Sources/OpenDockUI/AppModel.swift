// Zustand der Oberfläche. Alle Daten kommen aus dem gemeinsamen Kern.
import AppKit
import SwiftUI

enum LibrarySection: String, CaseIterable, Identifiable {
    case discover, devices, backups, automation, headless
    var id: String { rawValue }
    var title: String {
        switch self {
        case .discover: "Entdecken"
        case .devices: "Geräte"
        case .backups: "Datensicherungen"
        case .automation: "Regeln & Zeitplan"
        case .headless: "Headless & Docker"
        }
    }
    var symbol: String {
        switch self {
        case .discover: "flag"
        case .devices: "iphone.gen3"
        case .backups: "clock.arrow.circlepath"
        case .automation: "gearshape.2"
        case .headless: "shippingbox"
        }
    }
}

enum DeviceTab: String, CaseIterable, Identifiable {
    case overview, data, tools, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .overview: "Übersicht"
        case .data: "Daten"
        case .tools: "Werkzeuge"
        case .settings: "Einstellungen"
        }
    }
    var symbol: String {
        switch self {
        case .overview: "info.circle"
        case .data: "square"
        case .tools: "wrench.and.screwdriver"
        case .settings: "gearshape"
        }
    }
}

enum DataCategory: String, CaseIterable, Identifiable {
    case photos, messages, contacts, appdata, apps, files
    var id: String { rawValue }
    var title: String {
        switch self {
        case .photos: "Fotos"
        case .messages: "Nachrichten"
        case .contacts: "Kontakte"
        case .appdata: "App-Daten"
        case .apps: "Apps"
        case .files: "Dateisystem"
        }
    }
    var symbol: String {
        switch self {
        case .photos: "camera.macro"
        case .messages: "message.fill"
        case .contacts: "person.crop.circle.fill"
        case .appdata: "arrow.triangle.2.circlepath"
        case .apps: "square.grid.2x2.fill"
        case .files: "folder.fill"
        }
    }
    var color: Color {
        switch self {
        case .photos: .orange
        case .messages: .green
        case .contacts: .blue
        case .appdata: .teal
        case .apps: .indigo
        case .files: .yellow
        }
    }
}

enum DeviceSettingsTab: String, CaseIterable, Identifiable {
    case encryption, location, snapshots, automatic, wifi, rules
    var id: String { rawValue }
    var title: String {
        switch self {
        case .encryption: "Backup-Verschlüsselung"
        case .location: "Backup-Speicherort"
        case .snapshots: "App-Daten-Versionen"
        case .automatic: "Automatische Backups"
        case .wifi: "WLAN-Verbindung"
        case .rules: "Regeln für dieses Gerät"
        }
    }
    var symbol: String {
        switch self {
        case .encryption: "key.fill"
        case .location: "folder"
        case .snapshots: "clock.arrow.circlepath"
        case .automatic: "clock"
        case .wifi: "wifi"
        case .rules: "list.bullet.rectangle"
        }
    }
}

struct JobItem: Identifiable {
    let id = UUID()
    var title: String
    var progress: Double?
    var line: String = ""
    var done = false
    var ok = false
    var message = ""
}

@MainActor
final class AppModel: ObservableObject {
    @Published var state: CoreState?
    @Published var loadError: String?
    @Published var library: LibrarySection = .devices
    @Published var openDevice: String?
    @Published var deviceTab: DeviceTab = .overview
    @Published var dataCategory: DataCategory? = nil
    @Published var settingsTab: DeviceSettingsTab = .encryption
    @Published var apps: [AppItem] = []
    @Published var appsError: String?
    @Published var content: ContentInfo?
    @Published var contentError: String?
    @Published var histories: [HistoryItem] = []
    @Published var versions: [VersionItem] = []
    @Published var versionFiles: [FileItem] = []
    @Published var selectedApp: String?
    @Published var selectedVersion: String?
    @Published var selectedChat: Int?
    @Published var messages: [MessageItem] = []
    @Published var selectedDomain: String?
    @Published var files: [FileItem] = []
    @Published var jobs: [JobItem] = []
    @Published var bannerVisible = true
    @Published var search = ""
    @Published var config: [String: Any] = [:]
    @Published var rules: [RuleItem] = []
    @Published var ruleKinds: [(String, [String: Any])] = []
    @Published var confirmRestore = false
    @Published var showOnboarding = false
    @Published var backupProblem: BackupProblem?
    @Published var onboardingStep: OnboardingStep = .welcome
    @Published var paired: [String: Bool] = [:]
    private var onboardingChecked = false

    init() {
        let env = ProcessInfo.processInfo.environment["OPENDOCK_PAGE"]?.lowercased() ?? ""
        switch env {
        case "discover": library = .discover
        case "backups": library = .backups
        case "automation": library = .automation
        case "headless": library = .headless
        case "devices": library = .devices
        default: break
        }
        if let cat = DataCategory(rawValue: env) {
            deviceTab = .data
            dataCategory = cat
        }
        if env == "tools" { deviceTab = .tools }
        if env == "settings" { deviceTab = .settings }
        if env == "data" { deviceTab = .data }
        // Nur für Bildschirmfotos der Hilfe: OPENDOCK_PREVIEW_PROBLEM=disk_space
        if let k = ProcessInfo.processInfo.environment["OPENDOCK_PREVIEW_PROBLEM"] {
            backupProblem = BackupProblem(udid: "", kind: k,
                message: "Nicht genug freier Speicher am Ablageort (Gerätefehler 105). Das iPhone bricht ein Backup ab, wenn am Ablageort weniger Platz frei ist, als es übertragen möchte. Am Ablageort (~/OpenDock-Backups) sind 155,8 GB frei, auf dem iPhone sind 211,8 GB belegt. Protokoll: /tmp/backup.log",
                candidates: [BackupCandidate(label: "Finder-Backup (macOS)", path: "~/Library/Application Support/MobileSync/Backup", readable: false, last_backup: nil, encrypted: true, same_volume: true)])
        }
        if let n = ProcessInfo.processInfo.environment["OPENDOCK_ONBOARDING_STEP"], let i = Int(n), let s = OnboardingStep(rawValue: i) {
            onboardingStep = s
        }
        autoOpen = !["discover", "backups", "automation", "headless", "devices"].contains(env)
    }

    private var autoOpen = true

    var device: DeviceItem? { state?.devices.first { $0.udid == openDevice } }
    var running: JobItem? { jobs.last { !$0.done } }

    func refresh() async {
        do {
            let s = try await Core.api(CoreState.self, "state")
            state = s
            loadError = nil
            if !onboardingChecked {
                onboardingChecked = true
                showOnboarding = !s.onboarding_done
            }
            for d in s.devices where paired[d.udid] == nil {
                let udid = d.udid
                Task {
                    let r = try? await Core.apiAny("pair-status", udid) as? [String: Any]
                    paired[udid] = r?["paired"] as? Bool ?? false
                }
            }
            if autoOpen, openDevice == nil, s.devices.count == 1 {
                openDevice = s.devices[0].udid
                autoOpen = false
                await loadDevice()
            } else if let o = openDevice, !s.devices.contains(where: { $0.udid == o }) {
                openDevice = nil
            }
        } catch {
            loadError = error.localizedDescription
        }
        await loadConfig()
        if openDevice != nil, content == nil, contentError == nil { await loadDevice() }
        ScreenshotGate.ready = true
    }

    func open(_ d: DeviceItem) {
        openDevice = d.udid
        deviceTab = .overview
        Task { await loadDevice() }
    }

    func close() {
        openDevice = nil
    }

    func loadDevice() async {
        guard let udid = openDevice else { return }
        async let a: [AppItem]? = try? Core.api([AppItem].self, "apps", udid)
        async let h: [HistoryItem]? = try? Core.api([HistoryItem].self, "histories", udid)
        do {
            content = try await Core.api(ContentInfo.self, "content", udid)
            contentError = nil
        } catch {
            content = nil
            contentError = error.localizedDescription
        }
        if let list = await a { apps = list; appsError = nil } else { appsError = "App-Liste nicht verfügbar" }
        histories = await h ?? []
        if selectedApp == nil { selectedApp = histories.first?.bundle }
        await loadVersions()
        if selectedChat == nil, let c = content?.chats.first { await loadMessages(c.id) }
        if selectedDomain == nil, let d = content?.domains.first(where: { $0.name == "HomeDomain" }) ?? content?.domains.first {
            await loadFiles(d.name)
        }
    }

    func loadVersions() async {
        guard let udid = openDevice, let app = selectedApp else { versions = []; return }
        versions = (try? await Core.api([VersionItem].self, "versions", udid, app)) ?? []
        selectedVersion = versions.first?.file
        await loadVersionFiles()
    }

    func loadVersionFiles() async {
        guard let v = selectedVersion else { versionFiles = []; return }
        versionFiles = (try? await Core.api([FileItem].self, "version-files", v)) ?? []
    }

    func loadMessages(_ chat: Int) async {
        guard let udid = openDevice else { return }
        selectedChat = chat
        messages = (try? await Core.api([MessageItem].self, "messages", udid, String(chat))) ?? []
    }

    func loadFiles(_ domain: String) async {
        guard let udid = openDevice else { return }
        selectedDomain = domain
        files = (try? await Core.api([FileItem].self, "files", udid, domain)) ?? []
    }

    // MARK: Aufgaben

    func run(_ title: String, _ args: [String]) {
        jobs.append(JobItem(title: title))
        let index = jobs.count - 1
        Task {
            let (ok, msg, code) = await Core.jobDetailed(args) { p, line in
                Task { @MainActor in
                    if p != nil { self.jobs[index].progress = p }
                    if !line.isEmpty { self.jobs[index].line = line }
                }
            }
            jobs[index].done = true
            jobs[index].ok = ok
            jobs[index].message = msg
            jobs[index].progress = 1
            if !ok, let code, ["disk_space", "pairing", "locked", "password", "connection"].contains(code), args.first == "backup", args.count > 1 {
                var p = BackupProblem(udid: args[1], kind: code, message: msg)
                if code == "disk_space" {
                    p.candidates = (try? await Core.api([BackupCandidate].self, "backup-candidates", args[1])) ?? []
                }
                backupProblem = p
            }
            if ok { await refresh(); await loadDevice() }
        }
    }

    func finishOnboarding() {
        showOnboarding = false
        Task {
            _ = try? await Core.apiAny("finish-onboarding")
            await refresh()
        }
    }

    func startOnboarding() {
        onboardingStep = .welcome
        showOnboarding = true
        Task { _ = try? await Core.apiAny("reset-onboarding") }
    }

    func pair(_ udid: String) {
        jobs.append(JobItem(title: "Koppeln"))
        let index = jobs.count - 1
        Task {
            let (ok, msg) = await Core.job(["pair", udid]) { _, _ in }
            jobs[index].done = true
            jobs[index].ok = ok
            jobs[index].message = ok ? "Gekoppelt" : msg
            paired[udid] = ok
        }
    }

    /// Vorhandenes Backup übernehmen und danach gleich (inkrementell) sichern.
    func importAndBackup(udid: String, from path: String) {
        jobs.append(JobItem(title: "Backup übernehmen"))
        let index = jobs.count - 1
        Task {
            let (ok, msg) = await Core.job(["import-backup", udid, path]) { p, line in
                Task { @MainActor in
                    if p != nil { self.jobs[index].progress = p }
                    if !line.isEmpty { self.jobs[index].line = line }
                }
            }
            jobs[index].done = true
            jobs[index].ok = ok
            jobs[index].message = msg
            if ok { run("Backup", ["backup", udid]) }
        }
    }

    func setScopeForAll(_ value: String) {
        guard !value.isEmpty else { return }
        for d in state?.devices ?? [] {
            let udid = d.udid
            Task { _ = try? await Core.apiAny("set-scope", udid, value) }
        }
    }

    func backup() { if let d = device { run("Backup \(d.name)", ["backup", d.udid]) } }
    func process() { if let d = device { run("App-Daten versionieren", ["process", d.udid]) } }

    func chooseFolder(_ title: String) -> String? {
        let p = NSOpenPanel()
        p.title = title
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.canCreateDirectories = true
        return p.runModal() == .OK ? p.url?.path : nil
    }

    func export(_ kind: String, extra: [String] = []) {
        guard let d = device, let dest = chooseFolder("Zielordner wählen") else { return }
        switch kind {
        case "export-domain": run("Bereich exportieren", [kind, d.udid] + extra + [dest])
        case "export-version": run("App-Daten wiederherstellen", [kind, d.udid] + extra + [dest])
        default: run("Exportieren", [kind, d.udid, dest] + extra)
        }
    }

    func setScope(_ value: String) {
        guard let d = device else { return }
        Task {
            _ = try? await Core.apiAny("set-scope", d.udid, value)
            apps = (try? await Core.api([AppItem].self, "apps", d.udid)) ?? apps
            await refresh()
        }
    }

    func toggleApp(_ bundle: String, _ on: Bool) {
        var list = apps.filter { $0.tracked }.map(\.bundle)
        list.removeAll { $0 == bundle }
        if on { list.append(bundle) }
        setScope(list.isEmpty ? "none" : list.sorted().joined(separator: ","))
    }

    // MARK: Konfiguration (Zeitplan, Geräte, Regeln)

    func loadConfig() async {
        if let c = try? await Core.apiAny("config") as? [String: Any] { config = c }
        if let r = try? await Core.apiAny("rules") as? [[String: Any]] {
            rules = r.map {
                RuleItem(name: $0["name"] as? String ?? "", enabled: $0["enabled"] as? Bool ?? false,
                         devices: $0["devices"] as? [String] ?? [], label: $0["label"] as? String ?? "",
                         action: $0["action"] as? [String: Any] ?? [:])
            }
        }
        if ruleKinds.isEmpty, let k = try? await Core.apiAny("rule-kinds") as? [[String: Any]] {
            ruleKinds = k.map { ($0["label"] as? String ?? "", $0["action"] as? [String: Any] ?? [:]) }
        }
    }

    func saveConfig() {
        var c = config
        c["rules"] = rules.map { ["name": $0.name, "enabled": $0.enabled, "devices": $0.devices, "action": $0.action] as [String: Any] }
        guard let data = try? JSONSerialization.data(withJSONObject: c) else { return }
        Task.detached {
            _ = try? Core.run(["api", "set-config"], input: data)
            await self.loadConfig()
        }
    }

    func schedule<T>(_ key: String, _ fallback: T) -> T {
        ((config["schedule"] as? [String: Any])?[key] as? T) ?? fallback
    }

    func setSchedule(_ key: String, _ value: Any) {
        var s = config["schedule"] as? [String: Any] ?? [:]
        s[key] = value
        config["schedule"] = s
        saveConfig()
    }

    func deviceSetting<T>(_ key: String, _ fallback: T) -> T {
        guard let udid = openDevice,
              let list = config["devices"] as? [[String: Any]],
              let d = list.first(where: { $0["udid"] as? String == udid }) else { return fallback }
        return d[key] as? T ?? fallback
    }

    func setDeviceSetting(_ key: String, _ value: Any) {
        guard let d = device else { return }
        var list = config["devices"] as? [[String: Any]] ?? []
        if let i = list.firstIndex(where: { $0["udid"] as? String == d.udid }) {
            list[i][key] = value
        } else {
            list.append(["udid": d.udid, "name": d.name, key: value])
        }
        config["devices"] = list
        saveConfig()
    }
}

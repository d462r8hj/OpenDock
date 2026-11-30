// Regeln & Zeitplan, Headless & Docker und das Einstellungsfenster.
import SwiftUI

struct AutomationView: View {
    @EnvironmentObject var model: AppModel
    @State private var newKind = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Regeln & Zeitplan").font(.system(size: 24, weight: .semibold))
                Spacer()
                Button("Prüflauf wie der Dienst") { model.run("Prüflauf", ["tick"]) }
                Button("Regeln jetzt ausführen") {
                    if let d = model.state?.devices.first { model.run("Regeln ausführen", ["rules", d.udid]) }
                }.buttonStyle(.borderedProminent)
            }
            Card(padding: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(text: "Zeitplan – gilt für Oberfläche und Headless-Dienst")
                    Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                        GridRow {
                            Text("Sichern alle")
                            Stepper("\(model.schedule("interval_hours", 24)) Stunden", value: Binding(get: { model.schedule("interval_hours", 24) }, set: { model.setSchedule("interval_hours", $0) }), in: 1...720)
                        }
                        GridRow {
                            Text("Zeitfenster")
                            HStack {
                                Stepper("ab \(model.schedule("window_start", 0)) Uhr", value: Binding(get: { model.schedule("window_start", 0) }, set: { model.setSchedule("window_start", $0) }), in: 0...23)
                                Stepper("bis \(model.schedule("window_end", 0)) Uhr", value: Binding(get: { model.schedule("window_end", 0) }, set: { model.setSchedule("window_end", $0) }), in: 0...23)
                                if model.schedule("window_start", 0) == model.schedule("window_end", 0) { Text("(ganztägig)").foregroundStyle(Palette.secondary) }
                            }
                        }
                        GridRow {
                            Text("Auslöser")
                            VStack(alignment: .leading) {
                                Toggle("Nur wenn das Gerät im WLAN ist (USB nicht automatisch)", isOn: Binding(get: { model.schedule("wifi_only", false) }, set: { model.setSchedule("wifi_only", $0) }))
                                Toggle("Nur während das Gerät lädt", isOn: Binding(get: { model.schedule("require_charging", false) }, set: { model.setSchedule("require_charging", $0) }))
                            }
                            .toggleStyle(.checkbox)
                        }
                        GridRow {
                            Text("Nach Geräten suchen alle")
                            Stepper("\(model.schedule("poll_seconds", 120)) Sekunden", value: Binding(get: { model.schedule("poll_seconds", 120) }, set: { model.setSchedule("poll_seconds", $0) }), in: 15...3600, step: 15)
                        }
                    }
                }
            }
            Card(padding: 22) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        SectionLabel(text: "Regeln nach jedem Backup")
                        Picker("", selection: $newKind) {
                            ForEach(Array(model.ruleKinds.enumerated()), id: \.offset) { i, k in Text(k.0).tag(i) }
                        }
                        .labelsHidden().frame(width: 220)
                        Button("Regel hinzufügen") {
                            guard newKind < model.ruleKinds.count else { return }
                            let k = model.ruleKinds[newKind]
                            model.rules.append(RuleItem(name: k.0, enabled: true, devices: [], label: k.0, action: k.1))
                            model.saveConfig()
                        }
                    }
                    Text("Regeln laufen der Reihe nach. Zielordner dürfen Netzlaufwerke oder NAS-Freigaben sein.").foregroundStyle(Palette.secondary).font(.system(size: 12.5))
                    ForEach(Array(model.rules.enumerated()), id: \.offset) { i, _ in RuleEditor(index: i) }
                    if model.rules.isEmpty { Text("Keine Regeln – es wird nur gesichert.").foregroundStyle(Palette.secondary) }
                }
            }
        }
        .padding(.top, 4)
    }
}

struct RuleEditor: View {
    @EnvironmentObject var model: AppModel
    var index: Int

    var rule: RuleItem { model.rules[index] }

    func bind<T>(_ key: String, _ fallback: T) -> Binding<T> {
        Binding(get: { (model.rules[index].action[key] as? T) ?? fallback },
                set: { model.rules[index].action[key] = $0; model.saveConfig() })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Toggle("", isOn: Binding(get: { rule.enabled }, set: { model.rules[index].enabled = $0; model.saveConfig() })).toggleStyle(.checkbox).labelsHidden()
                Badge(text: rule.label)
                TextField("Name", text: Binding(get: { rule.name }, set: { model.rules[index].name = $0 }), onCommit: { model.saveConfig() })
                    .frame(width: 260)
                Picker("", selection: Binding(get: { rule.devices.first ?? "" }, set: { v in model.rules[index].devices = v.isEmpty ? [] : [v]; model.saveConfig() })) {
                    Text("Alle Geräte").tag("")
                    ForEach(model.state?.devices ?? []) { d in Text(d.name).tag(d.udid) }
                }
                .labelsHidden().frame(width: 180)
                Spacer()
                Button { model.rules.remove(at: index); model.saveConfig() } label: { Image(systemName: "trash") }.buttonStyle(.plain)
            }
            HStack(spacing: 10) {
                let a = rule.action
                if a["apps"] != nil { Text("Apps (Muster)"); TextField("", text: bind("apps", "*")).frame(width: 150) }
                if a["domain"] != nil { Text("Bereich"); TextField("", text: bind("domain", "")).frame(width: 140) }
                if a["path"] != nil { Text("Pfad"); TextField("", text: bind("path", "")).frame(width: 140) }
                if a["dest"] != nil {
                    Text("nach")
                    TextField("", text: bind("dest", "")).frame(minWidth: 240)
                    Button("…") { if let p = model.chooseFolder("Zielordner wählen") { model.rules[index].action["dest"] = p; model.saveConfig() } }
                }
                if a["by_month"] != nil { Toggle("nach Monat", isOn: bind("by_month", true)).toggleStyle(.checkbox) }
                if a["keep"] != nil { Stepper("behalten: \(a["keep"] as? Int ?? 7)", value: bind("keep", 7), in: 1...365) }
                if a["keep_last"] != nil {
                    Stepper("mind. \(a["keep_last"] as? Int ?? 30) Versionen", value: bind("keep_last", 30), in: 1...10000)
                    Stepper("und \(a["keep_days"] as? Int ?? 90) Tage behalten", value: bind("keep_days", 90), in: 1...3650)
                }
                if a["command"] != nil { Text("Befehl"); TextField("", text: bind("command", "")).font(.system(.body, design: .monospaced)) }
            }
            .padding(.leading, 30)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(rule.enabled ? 0.05 : 0.02)))
    }
}

struct HeadlessView: View {
    @EnvironmentObject var model: AppModel
    static let compose = """
    services:
      opendock:
        build: { context: .., dockerfile: docker/Dockerfile }
        image: opendock:latest
        restart: unless-stopped
        network_mode: host        # nötig für die WLAN-Erkennung
        volumes:
          - ./data/config:/config
          - ./data/backups:/backups
          - ./data/lockdown:/var/lib/lockdown
          - ./data/export:/export
        command: ["daemon"]
    """
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Headless & Docker").font(.system(size: 24, weight: .semibold))
                Spacer()
                Badge(text: model.state?.daemon.alive == true ? "● Dienst aktiv" : "○ Dienst nicht aktiv")
            }
            Card(padding: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Wie es funktioniert")
                    Text("Der Dienst sucht regelmäßig nach Geräten. Ist ein iPhone im selben WLAN (oder per USB angeschlossen) und das letzte Backup älter als das eingestellte Intervall, sichert er es, legt neue App-Daten-Versionen an und führt deine Regeln aus – genau wie diese Oberfläche.")
                    Text("Konfiguration: \(model.state?.config_path ?? "–")").foregroundStyle(Palette.secondary).font(.system(size: 12))
                }
            }
            HStack(alignment: .top, spacing: 14) {
                Card(padding: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "1 · Einmalig koppeln")
                        Text("iPhone per USB anschließen, „Vertrauen“ bestätigen, koppeln und die WLAN-Verbindung einschalten.")
                        CodeBlock(title: "Terminal", text: "opendock job pair <UDID>\nopendock job wifi <UDID>")
                        SectionLabel(text: "2a · Ohne Container").padding(.top, 8)
                        CodeBlock(title: "Terminal", text: "opendock daemon          # läuft dauerhaft\nopendock daemon --once   # ein Prüflauf\nopendock backup all      # sofort sichern")
                    }
                }
                Card(padding: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "2b · Docker-Container")
                        Text("Enthält OpenDock ohne Oberfläche, die Gerätewerkzeuge und netmuxd für die WLAN-Erkennung.")
                        CodeBlock(title: "docker-compose.yml", text: Self.compose)
                        CodeBlock(title: "Terminal", text: "docker compose up -d --build\ndocker compose logs -f opendock")
                    }
                }
            }
        }
        .padding(.top, 4)
    }
}

struct PreferencesView: View {
    @EnvironmentObject var model: AppModel
    enum Pane: String, CaseIterable, Identifiable {
        case general = "Allgemein", devices = "Geräte", backup = "Datensicherung", licenses = "Lizenzen"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .devices: "iphone.gen3"
            case .backup: "clock.arrow.circlepath"
            case .licenses: "doc.text"
            }
        }
    }
    @State private var pane: Pane = .general

    var licenses: String {
        if let u = Bundle.main.url(forResource: "THIRD_PARTY_LICENSES", withExtension: "md"), let s = try? String(contentsOf: u) { return s }
        return "OpenDock steht unter der GNU GPL 3.0 oder neuer.\n\nMitgelieferte Werkzeuge (im fertigen Programmpaket):\n• libplist, libimobiledevice-glue, libusbmuxd, libimobiledevice – LGPL-2.1-or-later\n• Werkzeuge von libimobiledevice und ideviceinstaller – GPL-2.0-or-later\n• OpenSSL – Apache-2.0\n\nDer vollständige Quelltext liegt dem Paket bei (Ordner „sources“) oder wird mit packaging/fetch-sources.sh geladen."
    }

    var body: some View {
        HStack(spacing: 0) {
            List(Pane.allCases, selection: $pane) { p in
                Label(p.rawValue, systemImage: p.symbol).font(.system(size: 15, weight: .semibold)).tag(p).padding(.vertical, 6)
            }
            .frame(width: 230)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(pane.rawValue).font(.system(size: 24))
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            switch pane {
                            case .general:
                                Text("Ablageordner für Backups und App-Daten").font(.system(size: 13, weight: .semibold))
                                HStack {
                                    Text(model.config["backup_root"] as? String ?? "–").textSelection(.enabled)
                                    Spacer()
                                    Button("Auswählen …") {
                                        if let p = model.chooseFolder("Ablageordner wählen") { model.config["backup_root"] = p; model.saveConfig() }
                                    }
                                }
                                Text("Gerätewerkzeuge").font(.system(size: 13, weight: .semibold)).padding(.top, 8)
                                if let m = model.state?.tools_missing, !m.isEmpty {
                                    Text("Fehlend: \(m.joined(separator: ", ")). Das fertige Programmpaket bringt sie mit.").foregroundStyle(.orange)
                                } else {
                                    Label("Mitgeliefert bzw. gefunden", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                                }
                            case .devices:
                                Toggle("Automatisch nur im WLAN sichern (nicht per USB)", isOn: Binding(get: { model.schedule("wifi_only", false) }, set: { model.setSchedule("wifi_only", $0) }))
                                Toggle("Nur sichern, während das Gerät lädt", isOn: Binding(get: { model.schedule("require_charging", false) }, set: { model.setSchedule("require_charging", $0) }))
                            case .backup:
                                Text("Mindestens behaltene Versionen je App")
                                Stepper("\(model.config["keep_versions"] as? Int ?? 60)", value: Binding(get: { model.config["keep_versions"] as? Int ?? 60 }, set: { model.config["keep_versions"] = $0; model.saveConfig() }), in: 1...10000)
                                Text("Konfiguration: \(model.state?.config_path ?? "–")").foregroundStyle(Palette.secondary).font(.system(size: 12))
                            case .licenses:
                                Text(licenses).font(.system(size: 12.5)).textSelection(.enabled)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
                .padding(24)
            }
        }
        .frame(width: 920, height: 560)
        .background(Palette.window)
    }
}

// Einrichtung beim ersten Start: Werkzeuge prüfen, Ablage wählen, iPhone verbinden und koppeln,
// Automatik festlegen. Aufbau wie das Einstellungsfenster: links die Schritte, rechts der Inhalt.
import SwiftUI

enum OnboardingStep: Int, CaseIterable, Identifiable {
    case welcome, tools, storage, connect, automation, done
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .welcome: "Willkommen"
        case .tools: "Gerätewerkzeuge"
        case .storage: "Ablageort"
        case .connect: "iPhone verbinden"
        case .automation: "Automatik"
        case .done: "Fertig"
        }
    }
    var symbol: String {
        switch self {
        case .welcome: "hand.wave"
        case .tools: "wrench.and.screwdriver"
        case .storage: "folder"
        case .connect: "iphone.gen3.radiowaves.left.and.right"
        case .automation: "clock.arrow.circlepath"
        case .done: "checkmark.seal"
        }
    }
}

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            // Schritte
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 8).fill(Palette.accent).frame(width: 34, height: 34)
                        .overlay(Image(systemName: "iphone.gen3").foregroundStyle(.white).font(.system(size: 18, weight: .semibold)))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("OpenDock").font(.system(size: 17, weight: .bold))
                        Text("Einrichtung").font(.system(size: 12)).foregroundStyle(Palette.secondary)
                    }
                }
                .padding(.bottom, 26)
                ForEach(OnboardingStep.allCases) { s in
                    let sel = model.onboardingStep == s
                    let past = s.rawValue < model.onboardingStep.rawValue
                    let ok = stepOK(s)
                    Button { model.onboardingStep = s } label: {
                        HStack(spacing: 14) {
                            Image(systemName: past ? (ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill") : s.symbol)
                                .font(.system(size: 18)).frame(width: 26)
                                .foregroundStyle(past ? (ok ? Color.green : Color.orange) : (sel ? Palette.accent : Palette.text.opacity(0.75)))
                            Text(s.title).font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.secondary)
                        }
                        .padding(.horizontal, 14).frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 7).fill(sel ? Palette.selection : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button("Einrichtung überspringen") { model.finishOnboarding() }
                    .buttonStyle(.plain).foregroundStyle(Palette.secondary).font(.system(size: 13))
            }
            .padding(.horizontal, 26).padding(.top, 60).padding(.bottom, 24)
            .frame(width: 330)
            .background(Palette.sidebar)

            // Inhalt
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(model.onboardingStep.title).font(.system(size: 28, weight: .regular)).padding(.top, 56)
                        stepContent
                    }
                    .padding(.horizontal, 40).padding(.bottom, 30)
                    .frame(maxWidth: 900, alignment: .leading)
                }
                HStack {
                    if model.onboardingStep != .welcome {
                        Button("Zurück") { model.onboardingStep = OnboardingStep(rawValue: model.onboardingStep.rawValue - 1) ?? .welcome }
                            .controlSize(.large)
                    }
                    Spacer()
                    Text("Schritt \(model.onboardingStep.rawValue + 1) von \(OnboardingStep.allCases.count)").foregroundStyle(Palette.secondary).font(.system(size: 13))
                    if model.onboardingStep == .done {
                        Button("OpenDock öffnen") { model.finishOnboarding() }.buttonStyle(AccentButtonStyle())
                    } else {
                        Button(model.onboardingStep == .welcome ? "Los geht’s" : "Weiter") {
                            model.onboardingStep = OnboardingStep(rawValue: model.onboardingStep.rawValue + 1) ?? .done
                        }
                        .buttonStyle(AccentButtonStyle())
                    }
                }
                .padding(.horizontal, 40).frame(height: 70)
                .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
            }
            .frame(maxWidth: .infinity)
        }
        .task {
            // Während der Einrichtung regelmäßig nach Werkzeugen und Geräten schauen
            while !Task.isCancelled && model.showOnboarding {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if model.onboardingStep == .tools || model.onboardingStep == .connect { await model.refresh() }
            }
        }
    }

    func stepOK(_ s: OnboardingStep) -> Bool {
        switch s {
        case .tools: return (model.state?.tools_missing.isEmpty ?? false) && (model.state?.usb_service ?? false)
        case .connect: return !(model.state?.devices.isEmpty ?? true)
        default: return true
        }
    }

    @ViewBuilder var stepContent: some View {
        switch model.onboardingStep {
        case .welcome: WelcomeStep()
        case .tools: ToolsStep()
        case .storage: StorageStep()
        case .connect: ConnectStep()
        case .automation: AutomationStep()
        case .done: DoneStep()
        }
    }
}

private struct Bullet: View {
    var symbol: String
    var color: Color
    var title: String
    var text: String
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(color).frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(text).font(.system(size: 13)).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct StatusRow: View {
    var ok: Bool
    var title: String
    var detail: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? .green : .orange).font(.system(size: 17))
            Text(title).font(.system(size: 14, weight: .semibold))
            Spacer()
            Text(detail).font(.system(size: 12)).foregroundStyle(Palette.secondary).lineLimit(1).truncationMode(.middle)
        }
        .padding(.vertical, 3)
    }
}

struct WelcomeStep: View {
    var body: some View {
        Text("OpenDock sichert dein iPhone oder iPad – per Kabel oder im WLAN – und bewahrt die Daten deiner Apps laufend in Versionen auf. Alles bleibt auf deinem Rechner oder deinem NAS.")
            .font(.system(size: 15)).foregroundStyle(Palette.text.opacity(0.9))
        Card(padding: 24) {
            VStack(alignment: .leading, spacing: 20) {
                Bullet(symbol: "arrow.triangle.2.circlepath", color: .green, title: "Vollständige Backups", text: "Inkrementell: nach dem ersten Backup werden nur noch Änderungen übertragen.")
                Bullet(symbol: "clock.arrow.circlepath", color: .teal, title: "App-Daten laufend sichern", text: "Für einzelne oder alle Apps entsteht nach jedem Backup eine neue Version, die du jederzeit wiederherstellen kannst.")
                Bullet(symbol: "wifi", color: .cyan, title: "Täglich automatisch im WLAN", text: "Sobald das iPhone im selben Netz ist, sichert OpenDock einmal am Tag – auch ohne geöffnetes Fenster.")
                Bullet(symbol: "gearshape.2", color: .orange, title: "Regeln zur Weiterverarbeitung", text: "Fotos nach Monaten ablegen, Chats und Kontakte exportieren, Kopien auf das NAS legen.")
            }
        }
        Text("Die Einrichtung dauert etwa zwei Minuten. Du brauchst dein iPhone und ein USB-Kabel.")
            .font(.system(size: 13)).foregroundStyle(Palette.secondary)
    }
}

struct ToolsStep: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let tools = model.state?.tools ?? []
        let allFound = !tools.isEmpty && tools.allSatisfy(\.found)
        Text("OpenDock spricht über die freien libimobiledevice-Werkzeuge mit dem Gerät. Das Programmpaket bringt sie mit.")
            .font(.system(size: 15)).foregroundStyle(Palette.text.opacity(0.9))
        Card(padding: 24) {
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(text: "Status")
                ForEach(tools, id: \.name) { t in StatusRow(ok: t.found, title: t.name, detail: t.found ? t.path : "nicht gefunden") }
                StatusRow(ok: model.state?.usb_service ?? false, title: "USB-Verbindungsdienst", detail: (model.state?.usb_service ?? false) ? "bereit" : "fehlt")
            }
        }
        if allFound {
            notice(ok: true, "Alles bereit – die Gerätewerkzeuge wurden gefunden.")
        } else {
            notice(ok: false, "Einige Werkzeuge fehlen. Im fertigen Programmpaket sind sie enthalten. Wenn du OpenDock selbst gebaut hast, installiere sie einmalig oder wähle den Ordner, in dem sie liegen.")
            CodeBlock(title: "Terminal (macOS)", text: "brew install libimobiledevice ideviceinstaller")
            HStack {
                Button("Werkzeug-Ordner wählen …") {
                    if let p = model.chooseFolder("Ordner mit den Gerätewerkzeugen") { model.config["tools_dir"] = p; model.saveConfig(); Task { await model.refresh() } }
                }
                Button("Erneut prüfen") { Task { await model.refresh() } }
            }
        }
    }
}

struct StorageStep: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Text("Hier legt OpenDock Backups und App-Daten-Versionen ab. Ein externes Laufwerk oder eine NAS-Freigabe ist ideal – gleiche Dateien werden nur einmal gespeichert.")
            .font(.system(size: 15)).foregroundStyle(Palette.text.opacity(0.9))
        Card(padding: 24) {
            VStack(alignment: .leading, spacing: 14) {
                SectionLabel(text: "Ablageort")
                HStack(spacing: 14) {
                    Image(systemName: "folder.fill").font(.system(size: 34)).foregroundStyle(Color(red: 0.35, green: 0.7, blue: 1))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("OpenDock-Ablage").font(.system(size: 15, weight: .semibold))
                        Text(model.config["backup_root"] as? String ?? model.state?.backup_root ?? "–").font(.system(size: 12)).foregroundStyle(Palette.secondary).textSelection(.enabled)
                    }
                    Spacer()
                    Button("Auswählen …") {
                        if let p = model.chooseFolder("Ablageort wählen") { model.config["backup_root"] = p; model.saveConfig(); Task { await model.refresh() } }
                    }
                }
                if let free = model.state?.backup_root_free, free > 0 {
                    let used = model.state?.devices.first.map { $0.total_bytes - min($0.free_bytes, $0.total_bytes) } ?? 0
                    Text("Frei am Ablageort: \(Fmt.bytes(free))" + (used > 0 ? " · auf dem iPhone belegt: \(Fmt.bytes(used))" : ""))
                        .font(.system(size: 13)).foregroundStyle(Palette.secondary)
                    if used > free {
                        notice(ok: false, "Für das erste vollständige Backup ist hier wahrscheinlich zu wenig Platz (das iPhone bricht dann mit Fehler 105 ab). Wähle ein größeres Laufwerk – oder übernimm später ein vorhandenes Finder-Backup, dann werden nur Änderungen übertragen.")
                    }
                }
                Divider()
                HStack {
                    Text("App-Daten-Versionen mindestens behalten")
                    Spacer()
                    Stepper("\(model.config["keep_versions"] as? Int ?? 60) je App", value: Binding(get: { model.config["keep_versions"] as? Int ?? 60 }, set: { model.config["keep_versions"] = $0; model.saveConfig() }), in: 1...10000)
                }
            }
        }
    }
}

struct ConnectStep: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let devices = model.state?.devices ?? []
        Text("Verbinde dein iPhone einmal per USB. Danach kann OpenDock es auch im WLAN sichern.")
            .font(.system(size: 15)).foregroundStyle(Palette.text.opacity(0.9))
        HStack(alignment: .top, spacing: 18) {
            Card(padding: 24) {
                VStack(alignment: .leading, spacing: 18) {
                    Bullet(symbol: "cable.connector", color: .blue, title: "1. Per Kabel anschließen", text: "iPhone mit dem USB-Kabel an diesen Rechner anschließen.")
                    Bullet(symbol: "lock.open", color: .green, title: "2. Entsperren", text: "Das iPhone entsperren, damit es den Rechner sieht.")
                    Bullet(symbol: "hand.tap", color: .orange, title: "3. „Vertrauen“ tippen", text: "Auf dem iPhone „Diesem Computer vertrauen?“ bestätigen und den Gerätecode eingeben.")
                }
            }
            .frame(width: 360)
            Card(padding: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel(text: "Gefundene Geräte")
                    if devices.isEmpty {
                        HStack(spacing: 12) {
                            ProgressView().controlSize(.small)
                            Text("Warte auf ein Gerät …").foregroundStyle(Palette.secondary)
                        }
                        .padding(.vertical, 20)
                        if let err = model.state?.device_error { Text(err).font(.system(size: 12)).foregroundStyle(.orange) }
                    }
                    ForEach(devices) { d in
                        HStack(spacing: 14) {
                            PhoneArt(width: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.name).font(.system(size: 15, weight: .semibold))
                                Text("\(d.model) – iOS \(d.ios) – \(d.conn)").font(.system(size: 12)).foregroundStyle(Palette.secondary)
                            }
                            Spacer()
                            if model.paired[d.udid] == true {
                                Label("Gekoppelt", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Button("Koppeln") { model.pair(d.udid) }.buttonStyle(AccentButtonStyle())
                            }
                        }
                    }
                }
            }
        }
    }
}

struct AutomationStep: View {
    @EnvironmentObject var model: AppModel
    @State private var scope = 0
    var body: some View {
        Text("Lege fest, wann und was OpenDock automatisch sichert. Alles lässt sich später unter „Regeln & Zeitplan“ ändern.")
            .font(.system(size: 15)).foregroundStyle(Palette.text.opacity(0.9))
        Card(padding: 24) {
            VStack(alignment: .leading, spacing: 14) {
                SectionLabel(text: "Zeitplan")
                Toggle("Täglich automatisch sichern, sobald das iPhone erreichbar ist", isOn: Binding(get: { model.schedule("interval_hours", 24) == 24 }, set: { model.setSchedule("interval_hours", $0 ? 24 : 168) }))
                Toggle("Nur im WLAN sichern (nicht per USB)", isOn: Binding(get: { model.schedule("wifi_only", false) }, set: { model.setSchedule("wifi_only", $0) }))
                Toggle("Nur während das iPhone lädt", isOn: Binding(get: { model.schedule("require_charging", false) }, set: { model.setSchedule("require_charging", $0) }))
            }
            .toggleStyle(.switch)
        }
        Card(padding: 24) {
            VStack(alignment: .leading, spacing: 14) {
                SectionLabel(text: "App-Daten laufend sichern")
                Picker("", selection: $scope) {
                    Text("Alle Apps").tag(0); Text("Später auswählen").tag(1); Text("Aus").tag(2)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 420)
                .onChange(of: scope) { _, v in model.setScopeForAll(v == 0 ? "all" : (v == 2 ? "none" : "")) }
                Text("Nach jedem Backup entsteht für jede gewählte App eine neue Version, wenn sich etwas geändert hat.")
                    .font(.system(size: 12.5)).foregroundStyle(Palette.secondary)
            }
        }
        if let d = model.state?.devices.first, d.conn != "WLAN" {
            HStack {
                Text("Damit das iPhone im WLAN gefunden wird:").foregroundStyle(Palette.secondary)
                Button("WLAN-Verbindung für \(d.name) einschalten") { model.run("WLAN einschalten", ["wifi", d.udid]) }
            }
        }
    }
}

struct DoneStep: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let d = model.state?.devices.first
        notice(ok: d != nil, d != nil ? "\(d!.name) ist eingerichtet. Das erste Backup dauert je nach Datenmenge eine Weile, danach geht es schnell." : "Noch kein Gerät verbunden. Du kannst dein iPhone jederzeit anschließen – OpenDock erkennt es automatisch.")
        Card(padding: 24) {
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel(text: "Zusammenfassung")
                StatusRow(ok: model.state?.tools_missing.isEmpty ?? false, title: "Gerätewerkzeuge", detail: (model.state?.tools_missing.isEmpty ?? false) ? "bereit" : "fehlen")
                StatusRow(ok: true, title: "Ablageort", detail: model.config["backup_root"] as? String ?? "–")
                StatusRow(ok: d != nil, title: "Gerät", detail: d?.name ?? "noch keins")
                StatusRow(ok: true, title: "Automatik", detail: model.schedule("wifi_only", false) ? "täglich im WLAN" : "täglich (WLAN oder USB)")
            }
        }
        if let d {
            Button("Erstes Backup jetzt starten") {
                model.finishOnboarding()
                model.open(d)
                model.backup()
            }
            .buttonStyle(AccentButtonStyle())
        }
        Text("Tipp: Für Backups ohne geöffnetes Fenster gibt es den Headless-Dienst und den Docker-Container (Seitenleiste → Headless & Docker).")
            .font(.system(size: 12.5)).foregroundStyle(Palette.secondary)
    }
}

func notice(ok: Bool, _ text: String) -> some View {
    HStack(alignment: .top, spacing: 10) {
        Image(systemName: ok ? "checkmark.circle" : "info.circle")
        Text(text).fixedSize(horizontal: false, vertical: true)
    }
    .font(.system(size: 14))
    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
    .background(RoundedRectangle(cornerRadius: 5).fill(ok ? Color(red: 0.0, green: 0.42, blue: 0.0) : Color(red: 0.42, green: 0.32, blue: 0.0)))
}

/// Blauer Hauptknopf, auch wenn das Fenster gerade nicht aktiv ist.
struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 7).fill(Palette.accent.opacity(configuration.isPressed ? 0.75 : 1)))
    }
}

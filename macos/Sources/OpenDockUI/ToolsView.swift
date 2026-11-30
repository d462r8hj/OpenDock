// Werkzeuge und Geräte-Einstellungen.
import SwiftUI

struct ToolsView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: cols, spacing: 12) {
                    ActionCard(symbol: "arrow.triangle.2.circlepath", color: .green, title: "Sichern", subtitle: "Alle auf diesem Gerät gespeicherten Daten sichern") { model.backup() }
                    ActionCard(symbol: "clock.arrow.circlepath", color: .teal, title: "App-Daten versionieren", subtitle: "Aus dem letzten Backup neue App-Daten-Versionen anlegen") { model.process() }
                    ActionCard(symbol: "square.grid.2x2", color: .blue, title: "Apps verwalten", subtitle: "Apps auf diesem Gerät installieren, entfernen und prüfen") { model.deviceTab = .data; model.dataCategory = .apps }
                    ActionCard(symbol: "square.and.arrow.up.on.square", color: .green, title: "Alle Daten exportieren", subtitle: "Regeln jetzt ausführen: Fotos, Chats, Kontakte und App-Daten ablegen") { model.run("Regeln ausführen", ["rules", device.udid]) }
                    ActionCard(symbol: "clock.badge.checkmark", color: .green, title: "Datensicherung wiederherstellen", subtitle: "Stellen Sie ein Backup auf diesem Gerät wieder her") { model.confirmRestore = true }
                    ActionCard(symbol: "magnifyingglass.circle", color: .orange, title: "Speichernutzung", subtitle: "Bereiche und Dateien im Backup durchsuchen") { model.deviceTab = .data; model.dataCategory = .files }
                }
                SectionLabel(text: "Verbindung").padding(.top, 18)
                LazyVGrid(columns: cols, spacing: 12) {
                    ActionCard(symbol: "link", color: .blue, title: "Koppeln", subtitle: "Vertrauensstellung per USB herstellen (einmalig nötig)") { model.run("Koppeln", ["pair", device.udid]) }
                    ActionCard(symbol: "wifi", color: .cyan, title: "WLAN-Verbindung einschalten", subtitle: "Damit tägliche Backups ohne Kabel laufen") { model.run("WLAN einschalten", ["wifi", device.udid]) }
                }
                SectionLabel(text: "Automatik").padding(.top, 18)
                LazyVGrid(columns: cols, spacing: 12) {
                    ActionCard(symbol: "gearshape.2", color: .red, title: "Regeln & Zeitplan", subtitle: "Tägliche Backups im WLAN und Weiterverarbeitung") { model.close(); model.library = .automation }
                    ActionCard(symbol: "shippingbox", color: .cyan, title: "Headless & Docker", subtitle: "Unbeaufsichtigt auf Server, NAS oder Raspberry Pi") { model.close(); model.library = .headless }
                }
            }
            .padding(.horizontal, 26).padding(.bottom, 120)
        }
    }
}

struct DeviceSettingsView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    @State private var password = ""

    func status(_ t: DeviceSettingsTab) -> Bool? {
        switch t {
        case .encryption: device.backup?.encrypted ?? false
        case .location: true
        case .snapshots: device.apps_tracked > 0
        case .automatic: device.auto_backup
        case .wifi: device.conn == "WLAN"
        case .rules: nil
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 30) {
            VStack(spacing: 4) {
                ForEach(DeviceSettingsTab.allCases) { t in
                    let sel = model.settingsTab == t
                    Button { model.settingsTab = t } label: {
                        HStack(spacing: 14) {
                            Image(systemName: t.symbol).font(.system(size: 17)).foregroundStyle(sel ? Palette.accent : Palette.text.opacity(0.75)).frame(width: 24)
                            Text(t.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                            Spacer()
                            if let on = status(t) {
                                Circle().fill(on ? Color.green : .clear).overlay(Circle().stroke(on ? .clear : Palette.secondary)).frame(width: 8, height: 8)
                            }
                        }
                        .padding(.horizontal, 14).frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 7).fill(sel ? Palette.selection : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(width: 330)
            Card(padding: 26) {
                VStack(alignment: .leading, spacing: 16) { pane }
            }
        }
        .padding(.horizontal, 22).padding(.top, 14)
    }

    @ViewBuilder var pane: some View {
        switch model.settingsTab {
        case .encryption:
            Toggle("Backup-Verschlüsselung aktiv (vom Gerät vorgegeben)", isOn: .constant(device.backup?.encrypted ?? false)).toggleStyle(.switch).disabled(true)
            HStack {
                SecureField("Backup-Passwort zum Lesen verschlüsselter Backups", text: $password).frame(width: 340)
                Button("Speichern") { model.setDeviceSetting("backup_password", password); password = "" }
            }
            notice(device.backup?.encrypted == true
                   ? (device.has_password ? "Die Backup-Verschlüsselung ist aktiviert und das Passwort hinterlegt. App-Daten, Fotos und Nachrichten können gelesen werden." : "Das Backup ist verschlüsselt. Hinterlege das Passwort, damit App-Daten versioniert werden können.")
                   : "Die Backups dieses Geräts sind nicht verschlüsselt. Für Gesundheitsdaten und Passwörter empfiehlt sich die Verschlüsselung (am Gerät einschalten).",
                   ok: device.backup?.encrypted == true && device.has_password)
        case .location:
            Text("Backups und App-Daten-Versionen liegen in:")
            HStack {
                Image(systemName: "folder.fill").foregroundStyle(.blue).font(.system(size: 26))
                Text(model.state?.backup_root ?? "–").textSelection(.enabled)
            }
            SettingsLink { Text("Speicherort ändern …") }
        case .snapshots:
            Text("Nach jedem Backup wird für jede gewählte App eine neue Version angelegt, wenn sich etwas geändert hat. Gleiche Dateien belegen keinen zusätzlichen Platz.")
                .foregroundStyle(Palette.secondary)
            Text("\(device.apps_tracked) Apps mit Versionen · \(device.app_versions) Versionen insgesamt")
            Button("Apps auswählen …") { model.deviceTab = .data; model.dataCategory = .appdata }
        case .automatic:
            Toggle("Dieses Gerät täglich automatisch sichern", isOn: Binding(get: { device.auto_backup }, set: { model.setDeviceSetting("auto_backup", $0) }))
                .toggleStyle(.switch)
            Text("Zeitplan, Zeitfenster und Auslöser gelten für alle Geräte.").foregroundStyle(Palette.secondary)
            Button("Regeln & Zeitplan öffnen") { model.close(); model.library = .automation }
            Text("Letztes Ergebnis: \(device.last_result.isEmpty ? "–" : device.last_result)").foregroundStyle(Palette.secondary)
        case .wifi:
            notice(device.conn == "WLAN" ? "Das Gerät ist über WLAN verbunden – tägliche Backups laufen ohne Kabel." : "Schalte die WLAN-Verbindung einmal per USB ein. Danach findet OpenDock (oder der Docker-Dienst) das Gerät im selben Netz.", ok: device.conn == "WLAN")
            Button("WLAN-Verbindung einschalten") { model.run("WLAN einschalten", ["wifi", device.udid]) }
        case .rules:
            Text("Regeln, die nach jedem Backup dieses Geräts laufen:").foregroundStyle(Palette.secondary)
            ForEach(model.rules.filter { $0.devices.isEmpty || $0.devices.contains(device.udid) }, id: \.self) { r in
                HStack { Image(systemName: r.enabled ? "checkmark.circle.fill" : "circle").foregroundStyle(r.enabled ? .green : Palette.secondary); Text(r.name); Badge(text: r.label) }
            }
            Button("Regeln bearbeiten") { model.close(); model.library = .automation }
        }
    }

    func notice(_ text: String, ok: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle" : "exclamationmark.circle")
            Text(text)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 4).fill(ok ? Color(red: 0.0, green: 0.45, blue: 0.0) : Color(red: 0.42, green: 0.32, blue: 0.0)))
    }
}

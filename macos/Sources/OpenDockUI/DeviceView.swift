// Geräteansicht: linke Gerätespalte, Pfadleiste oben und die Bereiche Übersicht, Daten, Werkzeuge, Einstellungen.
import SwiftUI

struct DeviceView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem

    var body: some View {
        HStack(spacing: 0) {
            DevicePanel(device: device).frame(width: 300).background(Palette.sidebar)
            VStack(spacing: 0) {
                DeviceTopBar(device: device).frame(height: 56)
                Group {
                    switch model.deviceTab {
                    case .overview: OverviewView(device: device)
                    case .data: DataView(device: device)
                    case .tools: ToolsView(device: device)
                    case .settings: DeviceSettingsView(device: device)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

struct DevicePanel: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Schließen") { model.close() }
                    .buttonStyle(.plain)
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Palette.selection))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.12)))
            }
            .padding(.top, 14).padding(.trailing, 18)
            ZStack(alignment: .topTrailing) {
                PhoneArt(width: 112).frame(maxWidth: .infinity)
                Menu {
                    Button("Jetzt sichern") { model.backup() }
                    Button("App-Daten versionieren") { model.process() }
                    Button("Backup wiederherstellen …") { model.confirmRestore = true }
                    Divider()
                    Button("Koppeln (USB)") { model.run("Koppeln", ["pair", device.udid]) }
                    Button("WLAN-Verbindung einschalten") { model.run("WLAN einschalten", ["wifi", device.udid]) }
                    Divider()
                    Button("Backup im Finder anzeigen") {
                        if let b = device.backup { NSWorkspace.shared.open(URL(fileURLWithPath: b.dir)) }
                    }
                } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 28)
                    .padding(.trailing, 30)
            }
            .padding(.top, 70)
            Text(device.name).font(.system(size: 18, weight: .semibold)).padding(.top, 26)
            Text("\(device.model) - iOS \(device.ios)").font(.system(size: 13)).foregroundStyle(Palette.secondary).padding(.top, 2)
            DeviceStatusIcons(device: device).padding(.top, 10)
            VStack(spacing: 4) {
                ForEach(DeviceTab.allCases) { t in
                    let sel = model.deviceTab == t
                    Button { model.deviceTab = t; if t == .data { model.dataCategory = nil } } label: {
                        HStack(spacing: 14) {
                            Image(systemName: sel ? t.symbol + ".fill" : t.symbol)
                                .font(.system(size: 18)).foregroundStyle(sel ? Palette.accent : Palette.text.opacity(0.75)).frame(width: 26)
                            Text(t.title).font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.secondary)
                        }
                        .padding(.horizontal, 16).frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 7).fill(sel ? Palette.selection : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20).padding(.top, 44)
            Spacer()
        }
    }
}

struct DeviceTopBar: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 0) {
                Button { model.deviceTab = .overview; model.dataCategory = nil } label: { Image(systemName: "chevron.left").frame(width: 34, height: 28) }
                Divider().frame(height: 18)
                Button { } label: { Image(systemName: "chevron.right").frame(width: 34, height: 28) }.disabled(true)
            }
            .buttonStyle(.plain).foregroundStyle(Palette.secondary)
            .background(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.12)))
            Text(device.name).font(.system(size: 15))
            Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Palette.secondary)
            Text("Jetzt").font(.system(size: 15))
            if model.deviceTab == .data, let c = model.dataCategory {
                Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(Palette.secondary)
                Image(systemName: c.symbol).foregroundStyle(c.color)
                Text(c.title).font(.system(size: 15))
            }
            Spacer()
            TopIcons(placeholder: model.dataCategory == .messages ? "Nachrichten suchen" : "Suchen")
        }
        .padding(.horizontal, 22)
    }
}

// MARK: - Übersicht

struct OverviewView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem

    var rows: [(String, String)] {
        var r: [(String, String)] = [
            ("Status", device.conn == "WLAN" ? "Verbindung über WLAN" : "Verbindung über USB"),
            ("Telefonnummer", device.phone.isEmpty ? "–" : device.phone),
            ("Letzte Datensicherung", Fmt.short(device.last_backup) + ((device.backup?.encrypted ?? false) ? " (Verschlüsselt)" : "")),
            ("Name", device.name),
            ("Modell", device.model),
            ("Betriebssystem", "iOS \(device.ios) (\(device.build))"),
            ("Seriennummer", device.serial),
            ("Gerätekennung (UDID)", device.udid),
            ("Produkttyp", device.product_type),
            ("WLAN-Adresse", device.wifi_mac),
        ]
        // Manche Geräte melden die Farbe nur als Zahlencode – dann weglassen
        if !device.color.isEmpty, !device.color.allSatisfy(\.isNumber) { r.append(("Farbe", device.color)) }
        r.append(("Gesicherte Apps", "\(device.apps_tracked)"))
        r.append(("App-Daten-Versionen", "\(device.app_versions)"))
        r.append(("Automatisches Backup", device.auto_backup ? "täglich" : "aus"))
        r.append(("Letztes Ergebnis", device.last_result.isEmpty ? "–" : device.last_result))
        return r
    }

    var body: some View {
        VStack(spacing: 14) {
            DataIconRow()
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 14) {
                    Card(padding: 24) {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionLabel(text: "Gerätedaten", trailing: "Alle einblenden")
                            VStack(spacing: 7) {
                                ForEach(rows, id: \.0) { k, v in
                                    HStack {
                                        Text(k).font(.system(size: 14))
                                        Spacer()
                                        Text(v).font(.system(size: 14, weight: .semibold)).lineLimit(1).textSelection(.enabled)
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    StorageCard(device: device)
                }
                VStack(spacing: 14) {
                    Card(padding: 24) {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionLabel(text: "Schnelle Aktionen", trailing: "Mehr") { model.deviceTab = .tools }
                            quick("arrow.triangle.2.circlepath", "Sichern") { model.backup() }
                            quick("clock.arrow.circlepath", "App-Daten versionieren") { model.process() }
                            quick("square.grid.2x2", "Apps verwalten") { model.deviceTab = .data; model.dataCategory = .apps }
                            quick("square.and.arrow.up", "Alle Daten exportieren") { model.library = .automation; model.close() }
                            quick("clock.badge.checkmark", "Backup wiederherstellen") { model.confirmRestore = true }
                            quick("wifi", "WLAN einschalten") { model.run("WLAN einschalten", ["wifi", device.udid]) }
                            quick("link", "Koppeln (USB)") { model.run("Koppeln", ["pair", device.udid]) }
                            quick("gearshape.2", "Regeln & Zeitplan") { model.close(); model.library = .automation }
                        }
                    }
                    Card(padding: 24) {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionLabel(text: "Akku", trailing: device.charging ? "Lädt" : nil)
                            HStack(spacing: 14) {
                                Text(device.battery.map { "\($0)%" } ?? "–").font(.system(size: 20, weight: .semibold))
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.18)).frame(width: 80, height: 22)
                                    RoundedRectangle(cornerRadius: 3).fill(Color.green).frame(width: 80 * Double(device.battery ?? 0) / 100, height: 22)
                                }
                                Spacer()
                            }
                        }
                    }
                }
                .frame(width: 340)
            }
        }
        .padding(.horizontal, 26).padding(.bottom, 16)
    }

    func quick(_ s: String, _ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            HStack(spacing: 16) {
                Image(systemName: s).font(.system(size: 18)).foregroundStyle(Palette.text.opacity(0.75)).frame(width: 26)
                Text(t).font(.system(size: 15.5, weight: .semibold))
                Spacer()
            }
            .frame(height: 38).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct StorageCard: View {
    var device: DeviceItem
    var body: some View {
        let total = max(Double(device.total_bytes), 1)
        let used = total - Double(device.free_bytes)
        // Aufteilung nach Kategorien liefert das Gerät nicht – die Anteile sind geschätzt.
        let segs: [(String, Color, Double)] = [
            ("Fotos", .green, used * 0.22), ("Apps", .blue, used * 0.18), ("Dokumente und Daten", .cyan, used * 0.42),
            ("Betriebssystem", Color(white: 0.4), used * 0.08), ("Sonstiges", Color(white: 0.6), used * 0.10),
        ]
        return Card(padding: 24) {
            VStack(alignment: .leading, spacing: 14) {
                SectionLabel(text: "Speicherplatz", trailing: "\(Fmt.bytes(UInt64(used))) von \(Fmt.bytes(device.total_bytes))")
                GeometryReader { g in
                    HStack(spacing: 0) {
                        ForEach(segs, id: \.0) { s in Rectangle().fill(s.1).frame(width: g.size.width * s.2 / total) }
                        Rectangle().fill(Color(red: 0.3, green: 0.36, blue: 0.43))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .frame(height: 22)
                HStack(spacing: 14) {
                    ForEach(segs, id: \.0) { s in
                        HStack(spacing: 5) { Circle().fill(s.1).frame(width: 9, height: 9); Text(s.0).font(.system(size: 12)) }
                    }
                    HStack(spacing: 5) { Circle().fill(Color(red: 0.3, green: 0.36, blue: 0.43)).frame(width: 9, height: 9); Text("Frei").font(.system(size: 12)) }
                }
            }
        }
    }
}

/// Leiste mit den Datenkategorien (oben in Übersicht und Daten).
struct DataIconRow: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 22) {
            ForEach(DataCategory.allCases) { c in
                IconTile(symbol: c.symbol, color: c.color, title: c.title, selected: model.deviceTab == .data && model.dataCategory == c) {
                    model.deviceTab = .data
                    model.dataCategory = c
                }
            }
            IconTile(symbol: "ellipsis", color: Palette.text, title: "Mehr") { model.deviceTab = .tools }
            Spacer()
        }
        .padding(.top, 6)
    }
}

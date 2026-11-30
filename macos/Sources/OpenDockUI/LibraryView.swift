// Startansicht: Seitenleiste mit Entdecken, Geräte, Datensicherungen und Automatik.
import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 0) {
            LibrarySidebar().frame(width: 330)
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    if model.library == .devices || model.library == .backups {
                        HStack(spacing: 2) {
                            Image(systemName: "square.grid.3x2.fill").padding(6).background(RoundedRectangle(cornerRadius: 5).fill(Palette.selection))
                            Image(systemName: "list.bullet").padding(6)
                        }
                        .font(.system(size: 13)).foregroundStyle(Palette.text)
                        .padding(.trailing, 8)
                    }
                    TopIcons()
                }
                .padding(.horizontal, 22).frame(height: 56)
                ScrollView {
                    Group {
                        switch model.library {
                        case .discover: DiscoverView()
                        case .devices: DevicesGrid()
                        case .backups: BackupsGrid()
                        case .automation: AutomationView()
                        case .headless: HeadlessView()
                        }
                    }
                    .padding(.horizontal, 26).padding(.bottom, 120)
                }
            }
        }
    }
}

struct LibrarySidebar: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer().frame(height: 70)
            row(.discover, badge: nil)
            row(.devices, badge: model.state?.devices.count)
            row(.backups, badge: model.state?.backups.count)
            Text("AUTOMATIK").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.section)
                .padding(.top, 24).padding(.bottom, 4).padding(.leading, 8)
            row(.automation, badge: nil)
            row(.headless, badge: nil)
            Spacer()
            HStack(spacing: 8) {
                Circle().fill(model.state?.daemon.alive == true ? Color.green : Color.gray).frame(width: 8, height: 8)
                Text(model.state?.daemon.alive == true ? "Headless-Dienst aktiv" : "Headless-Dienst aus")
                    .font(.system(size: 12)).foregroundStyle(Palette.secondary)
            }
            .padding(.leading, 10).padding(.bottom, 16)
        }
        .padding(.horizontal, 26)
    }

    func row(_ s: LibrarySection, badge: Int?) -> some View {
        let sel = model.library == s
        return Button { model.library = s } label: {
            HStack(spacing: 14) {
                Image(systemName: s.symbol).font(.system(size: 19)).foregroundStyle(sel ? Palette.accent : Palette.text.opacity(0.8)).frame(width: 26)
                Text(s.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
                Spacer()
                if let badge { Badge(text: "\(badge)") }
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.secondary)
            }
            .padding(.horizontal, 14).frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 7).fill(sel ? Palette.selection : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct DevicesGrid: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 300), alignment: .top)], alignment: .leading, spacing: 30) {
            ForEach(model.state?.devices ?? []) { d in
                Button { model.open(d) } label: {
                    VStack(spacing: 10) {
                        PhoneArt(width: 100).padding(.bottom, 26)
                        Text(d.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
                        Text("\(d.model) - iOS \(d.ios)").font(.system(size: 13)).foregroundStyle(Palette.secondary)
                        DeviceStatusIcons(device: d)
                    }
                    .padding(.vertical, 20).frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 30)
        if model.state == nil {
            ProgressView("Geräte werden gesucht …").padding(.top, 80)
        } else if model.state?.devices.isEmpty == true {
            NoDeviceView()
        }
    }
}

struct DiscoverView: View {
    @EnvironmentObject var model: AppModel
    let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    func go(_ tab: DeviceTab, _ cat: DataCategory? = nil) {
        guard let d = model.state?.devices.first else { return }
        model.open(d)
        model.deviceTab = tab
        model.dataCategory = cat
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Schnelle Aktionen")
            LazyVGrid(columns: cols, spacing: 12) {
                ActionCard(symbol: "arrow.triangle.2.circlepath", color: .green, title: "Backup", subtitle: "Erstellen Sie ein neues Backup Ihres Geräts – danach werden App-Daten versioniert.") { model.backup() }
                ActionCard(symbol: "clock.arrow.circlepath", color: .teal, title: "App-Daten laufend sichern", subtitle: "Einzelne oder alle Apps nach jedem Backup als neue Version ablegen.") { go(.data, .appdata) }
            }
            SectionLabel(text: "Medien und Kommunikation").padding(.top, 14)
            LazyVGrid(columns: cols, spacing: 12) {
                ActionCard(symbol: "camera.macro", color: .orange, title: "Fotos", subtitle: "Durchstöbern und exportieren Sie Fotos und Videos.") { go(.data, .photos) }
                ActionCard(symbol: "message.fill", color: .green, title: "Nachrichten", subtitle: "Durchstöbern, suchen und exportieren Sie Nachrichten.") { go(.data, .messages) }
                ActionCard(symbol: "person.crop.circle.fill", color: .blue, title: "Kontakte", subtitle: "Adressbuch ansehen und als vCard exportieren.") { go(.data, .contacts) }
                ActionCard(symbol: "folder.fill", color: .yellow, title: "Dateisystem", subtitle: "Alle Bereiche und Dateien eines Backups durchsuchen.") { go(.data, .files) }
            }
            SectionLabel(text: "Andere Daten").padding(.top, 14)
            LazyVGrid(columns: cols, spacing: 12) {
                ActionCard(symbol: "square.grid.2x2.fill", color: .indigo, title: "App-Verwaltung", subtitle: "Apps installieren, entfernen und Speicherbedarf prüfen.") { go(.data, .apps) }
                ActionCard(symbol: "square.and.arrow.up.on.square", color: .green, title: "Alle Daten exportieren", subtitle: "Regeln legen Fotos, Chats und App-Daten automatisch ab.") { model.library = .automation }
                ActionCard(symbol: "gearshape.2", color: .red, title: "Regeln & Zeitplan", subtitle: "Tägliche Backups im WLAN und Weiterverarbeitung festlegen.") { model.library = .automation }
                ActionCard(symbol: "shippingbox", color: .cyan, title: "Headless & Docker", subtitle: "Unbeaufsichtigt auf Server, NAS oder Raspberry Pi sichern.") { model.library = .headless }
            }
        }
        .padding(.top, 4)
    }
}

struct BackupsGrid: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Rectangle().fill(Palette.line).frame(height: 1)
                Text("OpenDock Backup-Speicherort").font(.system(size: 15, weight: .semibold)).fixedSize()
                Rectangle().fill(Palette.line).frame(height: 1)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230, maximum: 260), alignment: .top)], alignment: .leading, spacing: 30) {
                ForEach(model.state?.backups ?? []) { b in
                    VStack(spacing: 8) {
                        PhoneArt(width: 96, dashed: true).padding(.bottom, 22)
                        Text("Datensicherung - \(Fmt.short(b.last_backup))").font(.system(size: 12.5)).foregroundStyle(Palette.secondary)
                        Text(b.device_name).font(.system(size: 16, weight: .semibold))
                        HStack(spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath")
                            if b.encrypted { Image(systemName: "key.fill") }
                            Image(systemName: "info.circle")
                        }
                        .font(.system(size: 12)).foregroundStyle(Palette.secondary)
                    }
                    .onTapGesture(count: 2) { NSWorkspace.shared.open(URL(fileURLWithPath: b.dir)) }
                }
            }
            if model.state?.backups.isEmpty == true {
                Text("Noch keine Backups im Ablageordner.").foregroundStyle(Palette.secondary)
            }
        }
        .padding(.top, 6)
    }
}

/// Kein Gerät verbunden: kurze Anleitung statt Beispieldaten.
struct NoDeviceView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 18) {
            PhoneArt(width: 84, dashed: true).opacity(0.55).padding(.bottom, 10)
            Text("Kein Gerät verbunden").font(.system(size: 26, weight: .semibold))
            Text("Schließe dein iPhone oder iPad per USB an, entsperre es und tippe auf „Vertrauen“. Bereits gekoppelte Geräte erscheinen hier auch, sobald sie im selben WLAN sind.")
                .multilineTextAlignment(.center).foregroundStyle(Palette.secondary).frame(maxWidth: 540)
            if let known = model.state?.known_devices, !known.isEmpty {
                Text("Bekannt: " + known.map { $0.name.isEmpty ? $0.udid : $0.name }.joined(separator: ", "))
                    .font(.system(size: 12.5)).foregroundStyle(Palette.secondary)
            }
            HStack(spacing: 12) {
                Button("Erneut suchen") { Task { await model.refresh() } }.controlSize(.large)
                Button("Einrichtung öffnen") { model.startOnboarding() }.buttonStyle(AccentButtonStyle())
            }
        }
        .frame(maxWidth: .infinity).padding(.top, 30)
    }
}

// Hilfe, wenn ein Backup fehlschlägt – vor allem bei zu wenig Speicher am Ablageort (Gerätefehler 105 / Status 151).
import SwiftUI

struct BackupProblemView: View {
    @EnvironmentObject var model: AppModel
    var problem: BackupProblem

    var title: String {
        switch problem.kind {
        case "disk_space": "Nicht genug Speicherplatz am Ablageort"
        case "pairing": "Gerät nicht gekoppelt"
        case "locked": "iPhone ist gesperrt"
        case "password": "Backup-Passwort nicht akzeptiert"
        default: "Verbindung abgebrochen"
        }
    }

    /// Meldung ohne den angehängten Protokollpfad
    var text: String { problem.message.components(separatedBy: " Protokoll: ").first ?? problem.message }
    var logPath: String? {
        let parts = problem.message.components(separatedBy: " Protokoll: ")
        return parts.count > 1 ? parts[1] : nil
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { model.backupProblem = nil }
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(systemName: problem.kind == "disk_space" ? "externaldrive.badge.exclamationmark" : "exclamationmark.triangle")
                        .font(.system(size: 30)).foregroundStyle(.orange)
                    Text(title).font(.system(size: 22, weight: .semibold))
                }
                Text(text).font(.system(size: 14)).foregroundStyle(Palette.text.opacity(0.9)).fixedSize(horizontal: false, vertical: true)

                if problem.kind == "disk_space" {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "Lösungen")
                        option(symbol: "externaldrive", title: "Ablageort auf ein größeres Laufwerk legen",
                               text: "Zum Beispiel eine externe SSD oder eine NAS-Freigabe. Danach das Backup erneut starten.") {
                            Button("Ablageort wählen …") {
                                if let p = model.chooseFolder("Neuer Ablageort für Backups") {
                                    model.config["backup_root"] = p
                                    model.saveConfig()
                                    model.backupProblem = nil
                                    Task { await model.refresh(); model.backup() }
                                }
                            }
                            .buttonStyle(AccentButtonStyle())
                        }
                        ForEach(problem.candidates) { c in
                            option(symbol: "clock.arrow.circlepath", title: "\(c.label) übernehmen",
                                   text: c.readable
                                    ? "Vom \(Fmt.short(c.last_backup))\(c.encrypted ? ", verschlüsselt" : ""). \(c.same_volume ? "Wird ohne zusätzlichen Platz übernommen (APFS-Klon)." : "Wird auf das Ablage-Laufwerk kopiert.") Danach sichert OpenDock nur noch Änderungen."
                                    : "Vorhanden, aber macOS erlaubt den Zugriff noch nicht. Gib OpenDock „Festplattenvollzugriff“ und versuche es erneut.") {
                                if c.readable {
                                    Button("Übernehmen und sichern") {
                                        model.backupProblem = nil
                                        model.importAndBackup(udid: problem.udid, from: c.path)
                                    }
                                    .buttonStyle(AccentButtonStyle())
                                } else {
                                    Button("Festplattenvollzugriff öffnen") {
                                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                                    }
                                }
                            }
                        }
                        option(symbol: "photo.on.rectangle", title: "Weniger übertragen",
                               text: "Mit aktivierten iCloud-Fotos sind die Fotos nicht im Backup – das erste Backup wird dann viel kleiner.") { EmptyView() }
                    }
                } else if problem.kind == "pairing" {
                    Button("Erneut koppeln") { model.backupProblem = nil; model.pair(problem.udid) }.buttonStyle(AccentButtonStyle())
                }

                HStack {
                    if let logPath {
                        Button("Protokoll anzeigen") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: logPath)]) }
                    }
                    Spacer()
                    Button("Schließen") { model.backupProblem = nil }.keyboardShortcut(.cancelAction)
                }
            }
            .padding(28)
            .frame(width: 680)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.window))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.1)))
            .shadow(color: .black.opacity(0.5), radius: 30)
        }
    }

    func option<A: View>(symbol: String, title: String, text: String, @ViewBuilder action: () -> A) -> some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(Palette.accent).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14.5, weight: .semibold))
                Text(text).font(.system(size: 12.5)).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            action()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 6).fill(Palette.card))
    }
}

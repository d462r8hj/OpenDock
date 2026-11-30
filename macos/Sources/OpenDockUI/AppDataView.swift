// Laufende App-Daten-Sicherung, App-Verwaltung und Dateisystem.
import SwiftUI

extension ContactItem: Identifiable { var id: String { display + phones.joined() + emails.joined() } }
extension FileItem: Identifiable { var id: String { path } }

struct AppDataView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem

    var scopeMode: Int {
        if model.apps.isEmpty { return 0 }
        let tracked = model.apps.filter(\.tracked).count
        return tracked == model.apps.count ? 0 : (tracked == 0 ? 2 : 1)
    }

    var bundles: [String] {
        var s = Set(model.apps.map(\.bundle))
        s.formUnion(model.content?.bundles ?? [])
        s.formUnion(model.histories.map(\.bundle))
        return s.sorted()
    }

    func name(_ b: String) -> String { model.apps.first { $0.bundle == b }?.name ?? String(b.split(separator: ".").last ?? "") }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Text("Umfang").font(.system(size: 13, weight: .semibold))
                Picker("", selection: Binding(get: { scopeMode }, set: { v in
                    model.setScope(v == 0 ? "all" : (v == 2 ? "none" : model.apps.filter(\.tracked).map(\.bundle).joined(separator: ",")))
                })) {
                    Text("Alle Apps").tag(0); Text("Ausgewählte Apps").tag(1); Text("Aus").tag(2)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 360)
                Spacer()
                Text("\(device.app_versions) Versionen gespeichert").foregroundStyle(Palette.secondary)
                Button("Version aus letztem Backup") { model.process() }
                Button("Jetzt sichern") { model.backup() }.buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 22).frame(height: 52)
            Rectangle().fill(Palette.line).frame(height: 1)
            HStack(spacing: 0) {
                List(selection: Binding(get: { model.selectedApp }, set: { v in
                    model.selectedApp = v
                    Task { await model.loadVersions() }
                })) {
                    ForEach(bundles, id: \.self) { b in
                        let tracked = model.apps.first { $0.bundle == b }?.tracked ?? (scopeMode == 0)
                        HStack(spacing: 10) {
                            Toggle("", isOn: Binding(get: { tracked }, set: { model.toggleApp(b, $0) })).toggleStyle(.checkbox).labelsHidden()
                            AppGlyph(name: name(b), size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(name(b)).font(.system(size: 13.5, weight: .semibold))
                                Text(b).font(.system(size: 11)).foregroundStyle(Palette.secondary)
                            }
                            Spacer()
                            if let h = model.histories.first(where: { $0.bundle == b }) { Badge(text: "\(h.versions)") }
                        }
                        .padding(.vertical, 3)
                        .tag(b)
                    }
                }
                .scrollContentBackground(.hidden)
                .frame(width: 360)
                Rectangle().fill(Palette.line).frame(width: 1)
                VersionsPane(device: device, name: model.selectedApp.map(name) ?? "")
            }
        }
    }
}

struct VersionsPane: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    var name: String
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let app = model.selectedApp {
                    HStack(spacing: 14) {
                        AppGlyph(name: name, size: 44)
                        VStack(alignment: .leading) {
                            Text(name).font(.system(size: 19, weight: .semibold))
                            Text(app).foregroundStyle(Palette.secondary)
                        }
                        Spacer()
                        if let v = model.selectedVersion {
                            Button("In Ordner wiederherstellen …") { model.export("export-version", extra: [v]) }.buttonStyle(.borderedProminent)
                        }
                    }
                    if model.versions.isEmpty {
                        Text("Für diese App gibt es noch keine Version. Sie entsteht beim nächsten Backup, sofern die App im Umfang ist.")
                            .foregroundStyle(Palette.secondary)
                    } else {
                        Card {
                            VStack(alignment: .leading, spacing: 8) {
                                SectionLabel(text: "Datenmenge je Version")
                                let maxB = Double(model.versions.map(\.total_bytes).max() ?? 1)
                                HStack(alignment: .bottom, spacing: 5) {
                                    ForEach(model.versions.prefix(30).reversed()) { v in
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(v.file == model.selectedVersion ? Palette.accent : Palette.accent.opacity(0.35))
                                            .frame(width: 22, height: max(4, 60 * Double(v.total_bytes) / maxB))
                                    }
                                }
                                .frame(height: 62, alignment: .bottom)
                            }
                        }
                        Card(padding: 8) {
                            Table(model.versions, selection: Binding(get: { model.selectedVersion }, set: { v in
                                model.selectedVersion = v
                                Task { await model.loadVersionFiles() }
                            })) {
                                TableColumn("Version") { v in Text(Fmt.short(v.created)) }
                                TableColumn("Dateien") { v in Text("\(v.files)") }
                                TableColumn("Größe") { v in Text(Fmt.bytes(v.total_bytes)) }
                                TableColumn("Änderungen") { v in
                                    HStack(spacing: 6) {
                                        Text("+\(v.added)").foregroundStyle(.green)
                                        Text("~\(v.changed)").foregroundStyle(.orange)
                                        Text("−\(v.removed)").foregroundStyle(.red)
                                    }
                                }
                            }
                            .scrollContentBackground(.hidden)
                            .frame(height: 260)
                        }
                        Card {
                            VStack(alignment: .leading, spacing: 6) {
                                SectionLabel(text: "Inhalt der gewählten Version")
                                ForEach(model.versionFiles.prefix(200)) { f in
                                    HStack {
                                        Image(systemName: "doc").foregroundStyle(Palette.secondary)
                                        Text(f.path).font(.system(size: 12.5))
                                        Spacer()
                                        Text(Fmt.bytes(f.size)).font(.system(size: 12)).foregroundStyle(Palette.secondary)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    Text("Wähle links eine App.").foregroundStyle(Palette.secondary)
                }
            }
            .padding(22)
        }
    }
}

struct AppGlyph: View {
    var name: String
    var size: CGFloat
    var body: some View {
        let colors: [Color] = [.blue, .teal, .indigo, .orange, .green, .pink, .red, .yellow, .purple]
        let h = name.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
        RoundedRectangle(cornerRadius: size * 0.24)
            .fill(LinearGradient(colors: [colors[h % colors.count], colors[h % colors.count].opacity(0.7)], startPoint: .top, endPoint: .bottom))
            .frame(width: size, height: size)
            .overlay(Text(String(name.prefix(1)).uppercased()).font(.system(size: size * 0.48, weight: .semibold)).foregroundStyle(.white))
    }
}

struct AppsView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    var body: some View {
        VStack(spacing: 0) {
            if let e = model.appsError, model.apps.isEmpty {
                ContentHint(text: e)
            } else {
                Table(model.apps.filter { model.search.isEmpty || $0.name.localizedCaseInsensitiveContains(model.search) }) {
                    TableColumn("App") { a in
                        HStack(spacing: 10) {
                            AppGlyph(name: a.name, size: 26)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(a.name).fontWeight(.semibold)
                                Text(a.bundle).font(.system(size: 11)).foregroundStyle(Palette.secondary)
                            }
                        }
                    }
                    .width(min: 240)
                    TableColumn("Version") { a in Text(a.version) }
                    TableColumn("App-Größe") { a in Text(Fmt.bytes(a.app_bytes)) }
                    TableColumn("Daten") { a in Text(Fmt.bytes(a.data_bytes)) }
                    TableColumn("Laufend sichern") { a in
                        Toggle("", isOn: Binding(get: { a.tracked }, set: { model.toggleApp(a.bundle, $0) })).toggleStyle(.checkbox).labelsHidden()
                    }
                    TableColumn("") { a in
                        Button("Entfernen") { model.run("\(a.name) entfernen", ["uninstall", device.udid, a.bundle]) }.controlSize(.small)
                    }
                }
                .scrollContentBackground(.hidden)
            }
            BottomBar {
                Text("\(model.apps.count) Apps")
            } trailing: {
                Button {
                    let p = NSOpenPanel()
                    p.allowedContentTypes = [.init(filenameExtension: "ipa")!]
                    if p.runModal() == .OK, let u = p.url { model.run("App installieren", ["install", device.udid, u.path]) }
                } label: { Label("App installieren …", systemImage: "plus.app") }
            }
        }
    }
}

struct FilesView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    var body: some View {
        VStack(spacing: 0) {
            if let err = model.contentError {
                ContentHint(text: err)
            } else {
                HStack(spacing: 0) {
                    List(selection: Binding(get: { model.selectedDomain }, set: { v in if let v { Task { await model.loadFiles(v) } } })) {
                        ForEach(model.content?.domains ?? []) { d in
                            HStack {
                                Image(systemName: "folder.fill").foregroundStyle(.blue)
                                Text(d.name).lineLimit(1)
                                Spacer()
                                Text("\(d.count)").foregroundStyle(Palette.secondary).font(.system(size: 12))
                            }
                            .tag(d.name)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .frame(width: 360)
                    Rectangle().fill(Palette.line).frame(width: 1)
                    Table(model.files) {
                        TableColumn("Pfad") { f in HStack { Image(systemName: "doc"); Text(f.path) } }
                        TableColumn("Größe") { f in Text(Fmt.bytes(f.size)) }.width(110)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            BottomBar {
                Text("\(model.files.count) Dateien in \(model.selectedDomain ?? "–")")
            } trailing: {
                ExportButton { if let d = model.selectedDomain { model.export("export-domain", extra: [d]) } }
            }
        }
    }
}

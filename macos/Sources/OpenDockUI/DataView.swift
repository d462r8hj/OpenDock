// Datenbereiche: Nachrichten, Fotos, Kontakte, App-Daten (laufend), Apps, Dateisystem.
import SwiftUI

struct DataView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    var body: some View {
        if let c = model.dataCategory {
            switch c {
            case .messages: MessagesView(device: device)
            case .photos: PhotosView(device: device)
            case .contacts: ContactsView()
            case .appdata: AppDataView(device: device)
            case .apps: AppsView(device: device)
            case .files: FilesView(device: device)
            }
        } else {
            VStack(spacing: 30) {
                DataIconRow().padding(.horizontal, 26)
                Spacer()
                Image(systemName: "externaldrive.badge.timemachine").font(.system(size: 54)).foregroundStyle(Palette.accent)
                Text("Daten").font(.system(size: 30, weight: .bold))
                Text("OpenDock zeigt Inhalte aus dem letzten Backup an oder erstellt zuerst ein neues, schrittweises Backup.")
                    .multilineTextAlignment(.center).foregroundStyle(Palette.secondary).frame(maxWidth: 560)
                VStack(spacing: 12) {
                    choice("arrow.up.forward.circle", "Vom letzten Backup anzeigen", "Backup-Datum: \(Fmt.short(device.backup?.last_backup))") { model.dataCategory = .messages }
                    choice("iphone.radiowaves.left.and.right", "Daten vom Gerät laden", "Schrittweises Backup") { model.backup() }
                }
                .frame(width: 600)
                Spacer()
            }
        }
    }

    func choice(_ s: String, _ t: String, _ sub: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            HStack(spacing: 18) {
                Image(systemName: s).font(.system(size: 28)).foregroundStyle(Palette.accent)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t).font(.system(size: 15, weight: .semibold))
                    Text(sub).font(.system(size: 14)).foregroundStyle(Palette.accent)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 18)).foregroundStyle(Palette.secondary)
            }
            .padding(18).background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.55)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct BottomBar<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 18) {
            Image(systemName: "info.circle").foregroundStyle(Palette.secondary)
            leading.font(.system(size: 14)).foregroundStyle(Palette.text.opacity(0.85))
            Spacer()
            trailing
        }
        .padding(.horizontal, 26).frame(height: 50)
        .background(Palette.window)
        .overlay(alignment: .top) { Rectangle().fill(Palette.line).frame(height: 1) }
    }
}

struct ExportButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { Image(systemName: "rectangle.portrait.and.arrow.right"); Text("Exportieren") }
                .font(.system(size: 15))
        }
        .buttonStyle(.plain)
    }
}

// MARK: Nachrichten

struct MessagesView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    @State private var filter = ""

    var body: some View {
        let chats = (model.content?.chats ?? []).filter {
            filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter)
        }
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Dienste").foregroundStyle(Palette.secondary)
                Picker("", selection: .constant(0)) { Text("Alle").tag(0); Text("SMS").tag(1); Text("iMessage").tag(2) }
                    .labelsHidden().frame(width: 180)
                Spacer()
            }
            .padding(.horizontal, 20).frame(height: 50)
            Rectangle().fill(Palette.line).frame(height: 1)
            if let err = model.contentError {
                ContentHint(text: err)
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        HStack { Text("Unterhaltung (nach Datum)").font(.system(size: 13, weight: .semibold)); Spacer(); Image(systemName: "chevron.down").font(.system(size: 10)) }
                            .padding(.horizontal, 16).frame(height: 34)
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(chats) { c in
                                    ChatRow(chat: c, selected: model.selectedChat == c.id) { Task { await model.loadMessages(c.id) } }
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(Palette.secondary)
                            TextField("Suchen", text: $filter).textFieldStyle(.plain)
                        }
                        .padding(8).background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06))).padding(12)
                    }
                    .frame(width: 360)
                    Rectangle().fill(Palette.line).frame(width: 1)
                    VStack(spacing: 0) {
                        HStack { Text("Nachricht").font(.system(size: 13, weight: .semibold)); Spacer() }
                            .padding(.horizontal, 20).frame(height: 34)
                        ScrollView {
                            VStack(spacing: 10) {
                                ForEach(Array(model.messages.enumerated()), id: \.offset) { _, m in MessageBubble(m: m) }
                            }
                            .padding(20)
                        }
                    }
                }
            }
            BottomBar {
                Text("\(model.content?.chats.count ?? 0) Unterhaltungen – \(model.messages.count) Nachrichten im gewählten Chat")
            } trailing: {
                ExportButton { model.export("export-messages") }
            }
        }
    }
}

struct ChatRow: View {
    var chat: ChatItem
    var selected: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Avatar(name: chat.title, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(chat.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Spacer()
                        Text(Fmt.day(chat.last)).font(.system(size: 13))
                    }
                    Text("\(chat.count) Nachrichten").font(.system(size: 13)).lineLimit(1).opacity(0.85)
                }
            }
            .padding(.horizontal, 10).frame(height: 62)
            .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Palette.accent : .clear))
            .overlay(alignment: .bottom) { if !selected { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 62) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct Avatar: View {
    var name: String
    var size: CGFloat
    var body: some View {
        let initials = name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined()
        Circle().fill(Color(white: 0.85)).frame(width: size, height: size)
            .overlay {
                if initials.isEmpty || initials.first?.isNumber == true || initials.first == "+" {
                    Image(systemName: "person.fill").font(.system(size: size * 0.55)).foregroundStyle(Color(white: 0.55)).offset(y: size * 0.08)
                } else {
                    Text(initials.uppercased()).font(.system(size: size * 0.38, weight: .medium)).foregroundStyle(Color(white: 0.4))
                }
            }
            .clipShape(Circle())
    }
}

struct MessageBubble: View {
    var m: MessageItem
    var body: some View {
        VStack(alignment: m.from_me ? .trailing : .leading, spacing: 3) {
            Text(Fmt.short(m.date)).font(.system(size: 11)).foregroundStyle(Palette.secondary)
            if !m.from_me, !m.sender.isEmpty { Text(m.sender).font(.system(size: 11)).foregroundStyle(Palette.secondary) }
            Text(m.text).font(.system(size: 14)).textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 14).fill(m.from_me ? Palette.accent : Color(white: 0.3)))
                .frame(maxWidth: 560, alignment: m.from_me ? .trailing : .leading)
        }
        .frame(maxWidth: .infinity, alignment: m.from_me ? .trailing : .leading)
    }
}

struct ContentHint: View {
    var text: String
    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "externaldrive.badge.questionmark").font(.system(size: 40)).foregroundStyle(Palette.secondary)
            Text(text).foregroundStyle(Palette.secondary).multilineTextAlignment(.center).frame(maxWidth: 520)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: Fotos

struct PhotosView: View {
    @EnvironmentObject var model: AppModel
    var device: DeviceItem
    @State private var byMonth = true
    @State private var thumbs: [String: NSImage] = [:]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130, maximum: 160), spacing: 6)], spacing: 6) {
                    ForEach(model.content?.photos ?? [], id: \.path) { p in
                        ZStack {
                            Rectangle().fill(Palette.card)
                            if let img = thumbs[p.path] {
                                Image(nsImage: img).resizable().scaledToFill()
                            } else {
                                Text(p.name.split(separator: ".").last.map(String.init)?.uppercased() ?? "").font(.system(size: 12)).foregroundStyle(Palette.secondary)
                            }
                        }
                        .aspectRatio(1, contentMode: .fill).clipped()
                        .help("\(p.name)\n\(Fmt.bytes(p.size))")
                        .task { await loadThumb(p) }
                    }
                }
                .padding(20)
            }
            if let err = model.contentError { ContentHint(text: err) }
            BottomBar {
                Text("\(model.content?.photo_count ?? 0) Fotos und Videos")
            } trailing: {
                Toggle("nach Monat ordnen", isOn: $byMonth).toggleStyle(.checkbox)
                ExportButton { model.export("export-photos", extra: [byMonth ? "1" : "0"]) }
            }
        }
    }

    func loadThumb(_ p: PhotoItem) async {
        guard thumbs[p.path] == nil else { return }
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("opendock-thumbs/\(device.udid)")
        let dest = cache.appendingPathComponent(p.path.replacingOccurrences(of: "/", with: "_"))
        if !FileManager.default.fileExists(atPath: dest.path) {
            _ = try? await Core.apiAny("extract", device.udid, p.domain, p.path, dest.path)
        }
        // NSImage kann JPEG, PNG und HEIC direkt anzeigen.
        if let img = NSImage(contentsOf: dest) { thumbs[p.path] = img }
    }
}

// MARK: Kontakte

struct ContactsView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            Table(model.content?.contacts.filter { model.search.isEmpty || $0.display.localizedCaseInsensitiveContains(model.search) } ?? []) {
                TableColumn("Name") { c in HStack { Avatar(name: c.display, size: 24); Text(c.display).fontWeight(.semibold) } }
                TableColumn("Organisation") { c in Text(c.org) }
                TableColumn("Telefon") { c in Text(c.phones.joined(separator: ", ")) }
                TableColumn("E-Mail") { c in Text(c.emails.joined(separator: ", ")) }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.window)
            BottomBar {
                Text("\(model.content?.contacts.count ?? 0) Kontakte")
            } trailing: {
                ExportButton { model.export("export-contacts") }
            }
        }
    }
}

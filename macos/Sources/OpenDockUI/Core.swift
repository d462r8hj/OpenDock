// Verbindung zum gemeinsamen OpenDock-Kern (Rust) über `opendock api …` und `opendock job …`.
import Foundation

struct DaemonInfo: Codable { var alive: Bool; var message: String }

struct BackupItem: Codable, Identifiable, Hashable {
    var udid: String
    var dir: String
    var device_name: String
    var product_type: String
    var ios: String
    var last_backup: String?
    var encrypted: Bool
    var size_bytes: UInt64
    var id: String { udid }
}

struct DeviceItem: Codable, Identifiable, Hashable {
    var udid: String
    var conn: String
    var name: String
    var model: String
    var product_type: String
    var ios: String
    var build: String
    var serial: String
    var phone: String
    var wifi_mac: String
    var color: String
    var battery: Int?
    var charging: Bool
    var total_bytes: UInt64
    var free_bytes: UInt64
    var auto_backup: Bool
    var has_password: Bool
    var last_backup: String?
    var last_result: String
    var backup: BackupItem?
    var app_versions: Int
    var apps_tracked: Int
    var id: String { udid }
}

struct ScheduleInfo: Codable, Hashable {
    var interval_hours: Int
    var window_start: Int
    var window_end: Int
    var wifi_only: Bool
    var require_charging: Bool
    var poll_seconds: Int
}

struct ToolStatus: Codable, Hashable { var name: String; var found: Bool; var path: String }
struct KnownDevice: Codable, Hashable { var udid: String; var name: String }

struct CoreState: Codable {
    var onboarding_done: Bool
    var tools_missing: [String]
    var tools: [ToolStatus]
    var usb_service: Bool
    var known_devices: [KnownDevice]
    var device_error: String?
    var config_path: String
    var backup_root: String
    var backup_root_free: UInt64?
    var daemon: DaemonInfo
    var schedule: ScheduleInfo
    var devices: [DeviceItem]
    var backups: [BackupItem]
}

struct AppItem: Codable, Identifiable, Hashable {
    var bundle: String
    var name: String
    var version: String
    var app_bytes: UInt64
    var data_bytes: UInt64
    var tracked: Bool
    var id: String { bundle }
}

struct DomainItem: Codable, Identifiable, Hashable { var name: String; var count: Int; var id: String { name } }
struct ChatItem: Codable, Identifiable, Hashable { var id: Int; var title: String; var count: Int; var last: String? }
struct MessageItem: Codable, Hashable { var date: String?; var from_me: Bool; var sender: String; var text: String }
struct ContactItem: Codable, Hashable {
    var first: String; var last: String; var org: String; var phones: [String]; var emails: [String]
    var display: String {
        let n = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? org : n
    }
}
struct PhotoItem: Codable, Hashable { var domain: String; var path: String; var name: String; var size: UInt64; var mtime: Int64 }
struct ContentInfo: Codable {
    var domains: [DomainItem]
    var bundles: [String]
    var chats: [ChatItem]
    var contacts: [ContactItem]
    var photos: [PhotoItem]
    var photo_count: Int
}
struct HistoryItem: Codable, Identifiable, Hashable {
    var bundle: String; var versions: Int; var last: String?; var last_bytes: UInt64
    var id: String { bundle }
}
struct VersionItem: Codable, Identifiable, Hashable {
    var file: String; var created: String; var files: Int; var total_bytes: UInt64
    var added: Int; var changed: Int; var removed: Int
    var id: String { file }
}
struct FileItem: Codable, Hashable { var path: String; var size: UInt64 }

/// Vorhandenes Backup (Finder/iTunes), das übernommen werden kann.
struct BackupCandidate: Codable, Hashable, Identifiable {
    var label: String
    var path: String
    var readable: Bool
    var last_backup: String?
    var encrypted: Bool
    var same_volume: Bool
    var id: String { path }
}

/// Fehlgeschlagenes Backup mit Lösungsvorschlägen.
struct BackupProblem: Identifiable {
    let id = UUID()
    var udid: String
    var kind: String
    var message: String
    var candidates: [BackupCandidate] = []
}

/// Regel wie im Kern; die Aktion bleibt ein freies JSON-Objekt.
struct RuleItem: Hashable {
    var name: String
    var enabled: Bool
    var devices: [String]
    var label: String
    var action: [String: Any]
    static func == (a: RuleItem, b: RuleItem) -> Bool { a.name == b.name && a.label == b.label && a.enabled == b.enabled }
    func hash(into h: inout Hasher) { h.combine(name); h.combine(label) }
}

enum CoreError: Error, LocalizedError {
    case failed(String)
    var errorDescription: String? { if case .failed(let s) = self { return s }; return nil }
}

enum Core {
    /// Pfad zum Kernprogramm: vom Starter übergeben, im Programmpaket oder daneben.
    static var path: String {
        if let p = ProcessInfo.processInfo.environment["OPENDOCK_CORE"], FileManager.default.isExecutableFile(atPath: p) { return p }
        if let r = Bundle.main.resourceURL?.appendingPathComponent("bin/opendock").path,
           FileManager.default.isExecutableFile(atPath: r) { return r }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        for c in ["opendock", "../../../debug/opendock", "../../../release/opendock"] {
            let p = exe.appendingPathComponent(c).standardized.path
            if FileManager.default.isExecutableFile(atPath: p) { return p }
        }
        return "opendock"
    }

    static func run(_ args: [String], input: Data? = nil) throws -> Data {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let out = Pipe(), err = Pipe(), inp = Pipe()
        p.standardOutput = out
        p.standardError = err
        if input != nil { p.standardInput = inp }
        try p.run()
        if let input {
            inp.fileHandleForWriting.write(input)
            try? inp.fileHandleForWriting.close()
        }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        let edata = err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            let msg = String(data: edata, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw CoreError.failed(msg.isEmpty ? "Kern beendet mit \(p.terminationStatus)" : msg)
        }
        return data
    }

    static func api<T: Decodable>(_ type: T.Type, _ args: String...) async throws -> T {
        try await Task.detached {
            let d = try run(["api"] + args)
            return try JSONDecoder().decode(T.self, from: d)
        }.value
    }

    static func apiAny(_ args: String...) async throws -> Any {
        try await Task.detached {
            try JSONSerialization.jsonObject(with: try run(["api"] + args))
        }.value
    }

    /// Startet eine lange Aufgabe und meldet Fortschritt (0…1) und Zeilen.
    /// Ergebnis: (ok, Meldung). Die Fehlerart steht in `lastCode`.
    static func job(_ args: [String], progress: @escaping @Sendable (Double?, String) -> Void) async -> (Bool, String) {
        let r = await jobDetailed(args, progress: progress)
        return (r.0, r.1)
    }

    /// Ergebnis: (ok, Meldung, Fehlerart wie „disk_space“).
    static func jobDetailed(_ args: [String], progress: @escaping @Sendable (Double?, String) -> Void) async -> (Bool, String, String?) {
        await Task.detached { () -> (Bool, String, String?) in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = ["job"] + args
            let out = Pipe()
            p.standardOutput = out
            p.standardError = Pipe()
            do { try p.run() } catch { return (false, error.localizedDescription, nil) }
            var result: (Bool, String, String?) = (false, "Aufgabe ohne Ergebnis beendet", nil)
            var buffer = Data()
            let h = out.fileHandleForReading
            while true {
                let chunk = h.availableData
                if chunk.isEmpty { break }
                buffer.append(chunk)
                while let nl = buffer.firstIndex(of: 0x0A) {
                    let line = buffer.subdata(in: buffer.startIndex..<nl)
                    buffer.removeSubrange(buffer.startIndex...nl)
                    guard let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
                    if obj["type"] as? String == "done" {
                        result = (obj["ok"] as? Bool ?? false, obj["message"] as? String ?? "", obj["code"] as? String)
                    } else {
                        progress(obj["progress"] as? Double, obj["line"] as? String ?? "")
                    }
                }
            }
            p.waitUntilExit()
            return result
        }.value
    }
}

// MARK: - Formatierung

enum Fmt {
    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
    static func short(_ s: String?) -> String {
        guard let d = date(s) else { return "–" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "dd.MM.yy, HH:mm"
        return f.string(from: d)
    }
    static func day(_ s: String?) -> String {
        guard let d = date(s) else { return "" }
        let f = DateFormatter()
        f.dateFormat = "dd.MM.yy"
        return f.string(from: d)
    }
    static func bytes(_ b: UInt64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .decimal
        return f.string(fromByteCount: Int64(b))
    }
}

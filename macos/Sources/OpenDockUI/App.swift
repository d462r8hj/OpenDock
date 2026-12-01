// OpenDock – native macOS-Oberfläche. Copyright (C) 2026 OpenDock-Mitwirkende. GPL-3.0-or-later.
import AppKit
import SwiftUI

/// Wird gesetzt, sobald der erste Zustand vom Kern geladen ist.
enum ScreenshotGate { nonisolated(unsafe) static var ready = false }

final class AppDelegate: NSObject, NSApplicationDelegate {
    var screenshotPath: String? {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--screenshot") else { return nil }
        return i + 1 < a.count ? a[i + 1] : "screenshot.png"
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--export-icon") {
            let ok = AppIcon.exportPNG(to: i + 1 < a.count ? a[i + 1] : "AppIcon.png")
            exit(ok ? 0 : 1)
        }
        // Mit --screenshot: Fenster zeigen, aber anderen Programmen nicht den Fokus nehmen.
        NSApp.setActivationPolicy(screenshotPath == nil ? .regular : .accessory)
        // Symbol fürs Dock – auch ohne Programmpaket (z. B. direkt nach `cargo build`)
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") == nil, let icon = AppIcon.image() {
            NSApp.applicationIconImage = icon
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let path = screenshotPath {
            capture(to: path, attempt: 0)
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Wartet etwa 120 Bilder (≈2 s plus Ladezeit), zeichnet das Fenster in ein Bild und beendet sich.
    private func capture(to path: String, attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 3.0 : 0.5)) {
            // Warten, bis die Gerätesuche fertig ist (höchstens ≈15 s), damit das Bild echte Inhalte zeigt.
            if !ScreenshotGate.ready && attempt < 24 { self.capture(to: path, attempt: attempt + 1); return }
            guard let window = NSApp.windows.first(where: { $0.contentView != nil && $0.isVisible }) ?? NSApp.windows.first,
                  let view = window.contentView else {
                if attempt < 40 { self.capture(to: path, attempt: attempt + 1) } else { exit(1) }
                return
            }
            view.layoutSubtreeIfNeeded()
            view.display()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
            view.cacheDisplay(in: view.bounds, to: rep)
            let url = URL(fileURLWithPath: path)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
            }
            exit(0)
        }
    }
}

@main
struct OpenDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("OpenDock") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 1100, minHeight: 700)
                .preferredColorScheme(.dark)
                .task { await model.refresh() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Gerät") {
                Button("Jetzt sichern") { model.backup() }.keyboardShortcut("b")
                Button("App-Daten aus letztem Backup versionieren") { model.process() }
                Divider()
                Button("Aktualisieren") { Task { await model.refresh() } }.keyboardShortcut("r")
                Button("Einrichtung erneut starten …") { model.startOnboarding() }
            }
        }
        Settings {
            PreferencesView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            Group {
                if model.showOnboarding {
                    OnboardingView()
                } else if model.openDevice != nil, let d = model.device {
                    DeviceView(device: d)
                } else {
                    LibraryView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if !model.showOnboarding && (model.openDevice == nil || model.deviceTab == .overview) {
                    BottomBanner().padding(.horizontal, 22).padding(.bottom, 14)
                }
            }
            StatusBar()
        }
        .background(Palette.window)
        .overlay { if let p = model.backupProblem { BackupProblemView(problem: p) } }
        .ignoresSafeArea()
        .alert("Backup wiederherstellen?", isPresented: $model.confirmRestore) {
            Button("Wiederherstellen", role: .destructive) {
                if let d = model.device { model.run("Wiederherstellung", ["restore", d.udid]) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das Gerät wird mit dem letzten Backup überschrieben und startet neu. „Mein iPhone suchen“ muss ausgeschaltet sein.")
        }
    }
}

/// Gelber Hinweis unten (fehlende Werkzeuge oder USB-Dienst).
struct BottomBanner: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if model.bannerVisible, let s = model.state, !s.tools_missing.isEmpty || !s.usb_service {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "info.circle").foregroundStyle(.yellow)
                VStack(alignment: .leading, spacing: 6) {
                    Text(!s.tools_missing.isEmpty
                         ? "Die Gerätewerkzeuge fehlen (\(s.tools_missing.joined(separator: ", "))). Das fertige Programmpaket bringt sie mit; beim Selbstbauen: brew install libimobiledevice ideviceinstaller"
                         : "Der Dienst für USB-Verbindungen fehlt. Bitte die Einrichtung öffnen.")
                        .foregroundStyle(.white)
                    Button("Einrichtung öffnen →") { model.startOnboarding() }
                    .buttonStyle(.plain).foregroundStyle(Palette.accent)
                }
                .font(.system(size: 13))
                Spacer()
                Button { model.bannerVisible = false } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.yellow)
                }.buttonStyle(.plain)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(red: 0.42, green: 0.32, blue: 0.0)))
        }
    }
}

/// Fortschritt der laufenden Aufgabe.
struct StatusBar: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if let j = model.running {
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text(j.title).font(.system(size: 12, weight: .semibold))
                if let p = j.progress { ProgressView(value: p).frame(width: 220) }
                Text(j.line).font(.system(size: 12)).foregroundStyle(Palette.secondary).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 18).frame(height: 32)
            .background(Palette.sidebar)
        } else if let j = model.jobs.last {
            HStack {
                Image(systemName: j.ok ? "checkmark.circle.fill" : "xmark.octagon.fill").foregroundStyle(j.ok ? .green : .red)
                Text("\(j.title): \(j.message)").font(.system(size: 12)).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 18).frame(height: 32)
            .background(Palette.sidebar)
        }
    }
}

/// Symbole rechts oben (wie in der Titelleiste des Originals).
struct TopIcons: View {
    @EnvironmentObject var model: AppModel
    var placeholder = "Suchen"
    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.secondary)
                TextField(placeholder, text: $model.search).textFieldStyle(.plain)
            }
            .padding(.horizontal, 8).frame(width: 190, height: 28)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
            Button { model.backup() } label: { Image(systemName: "arrow.up.arrow.down") }.help("Jetzt sichern")
            Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }.help("Aktualisieren")
            SettingsLink { Image(systemName: "gearshape") }.help("Einstellungen")
            Button { NSWorkspace.shared.open(URL(fileURLWithPath: model.state?.backup_root ?? NSHomeDirectory())) } label: {
                Image(systemName: "questionmark.circle")
            }.help("Ablageordner öffnen")
        }
        .buttonStyle(.plain)
        .font(.system(size: 18))
        .foregroundStyle(Palette.text.opacity(0.85))
    }
}

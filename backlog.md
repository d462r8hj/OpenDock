# Backlog – Builds und Tests je Betriebssystem

Diese Liste ist für die Arbeit mit Claude (Claude Code) direkt auf dem jeweiligen Rechner gedacht:
Repository klonen, Claude im Projektordner starten und sagen
**„Arbeite die Aufgaben für <System> aus backlog.md ab“**. Erledigtes bitte abhaken und
committen, damit die anderen Rechner den Stand sehen.

```sh
git clone git@github.com:d462r8hj/OpenDock.git && cd OpenDock
```

## Stand (1. Dezember 2026)

| Teil | Gebaut | Getestet |
|---|---|---|
| Rust-Kern (`src/`): Backups, App-Daten-Versionen, Regeln, Dienst, JSON-Schnittstelle | ✅ macOS | ✅ mit nachgebauten Backups (`tools/make_fake_backup.py`), ❌ echtes iPhone |
| macOS-Oberfläche (`macos/`, SwiftUI) | ✅ | ✅ Bildschirmfotos, ❌ echtes iPhone |
| Linux-Oberfläche (`linux/`, Qt 6 + Kirigami) | ❌ | ❌ |
| Windows-Oberfläche (`windows/OpenDock`, WinUI 3) | ✅ 8.12.2026 | ✅ Start und Navigation mit Test-Backup, ❌ echtes iPhone |
| Pakete (DMG, PKGBUILD, Flatpak, Windows-ZIP) | ❌ | ❌ |
| Docker-Container (`docker/`) | ❌ | ❌ |

Wichtig für alle Systeme:
- Der Kern wird immer mit `cargo build` gebaut; `OPENDOCK_SKIP_UI=1` überspringt die
  SwiftUI-Oberfläche (nur auf macOS relevant).
- Die Oberflächen sprechen ausschließlich über `opendock api …` / `opendock job …` mit dem Kern.
  Schnittstellenänderungen immer in `src/api.rs` **und** allen drei Oberflächen nachziehen.
- Kein Beispielmodus: Ohne Gerät zeigt jede Oberfläche die Einrichtung bzw. „Kein Gerät verbunden“.
- Testen ohne iPhone: `python3 tools/make_fake_backup.py <ordner>/backups` erzeugt ein
  Test-Backup; danach `OPENDOCK_BACKUPS=<ordner> opendock process <UDID>`.

---

## 📌 Nächstes Mal auf dem Mac (nach `git pull`)

Sag Claude im Projektordner: **„Arbeite den Abschnitt ‚Nächstes Mal auf dem Mac‘ aus backlog.md ab.“**

Vorbereitung:
```sh
git pull
brew install libimobiledevice ideviceinstaller
```
Auf dem Mac muss Git mit dem Konto `d462r8hj` pushen dürfen (eigener SSH-Schlüssel bzw. `gh auth login`).

- [ ] **N1 DMG aus dem Release prüfen:** `OpenDock-macOS-arm64.dmg` von der
      [Release-Seite](https://github.com/d462r8hj/OpenDock/releases/latest) im Browser laden (damit die
      Gatekeeper-Sperre greift), installieren, „Dennoch öffnen“. Anleitung im README korrigieren, falls sie abweicht.
- [ ] **N2 Ohne Homebrew prüfen:** auf einem Mac oder Benutzerkonto ohne Homebrew starten (siehe M4).
- [ ] **N3 Oberfläche ansehen:** Einrichtung, „Kein Gerät verbunden“ und mit Test-Backup
      (`tools/make_fake_backup.py`) alle Seiten.
- [ ] **N4 Echtes iPhone:** M1 → M2 → M3. Das ist der wichtigste offene Test für **alle** Systeme.
- [ ] **N5 Ältere und Intel-Macs:** Das CI-DMG läuft nur auf Apple-Chips ab macOS 15
      (Homebrew-Bibliotheken des Bau-Rechners). `Info.plist` nennt noch 14.0. Mit M5 beheben.
- [ ] **N6 Signieren und beglaubigen** (M7, Apple-Developer-ID nötig). Zertifikate nie ins Repository legen;
      für die CI als GitHub-Secrets hinterlegen.
- [ ] **N7 Neue Version veröffentlichen**, wenn etwas geändert wurde: Version in `Cargo.toml`,
      `linux/CMakeLists.txt`, `packaging/arch/PKGBUILD` und `linux/org.opendock.OpenDock.metainfo.xml`
      anheben, `packaging/release-notes.md` anpassen, dann `git tag v0.2.1 && git push origin main v0.2.1`.
      GitHub Actions baut alle Pakete und legt das Release an.

---

## 🍎 macOS

Voraussetzungen: Xcode oder Command Line Tools, Rust, Homebrew (nur auf dem Bau-Rechner).

- [ ] **M0 Fehler 151 beim ersten Backup:** Ursache ist Gerätefehler 105 („zu wenig Platz am
      Ablageort“; 256 − 105 = 151). OpenDock erklärt das jetzt und bietet Ablageort wechseln bzw.
      Finder-Backup übernehmen an (APFS-Klon, danach nur Änderungen). Am Test-Mac bestätigt: nur 15 GB
      frei bei ca. 63 GB Daten auf dem iPhone (libimobiledevice 1.4.0, iOS 27.2.1). Bitte erneut testen; das
      Protokoll liegt unter `<Ablageort>/logs/`. Für die Übernahme braucht OpenDock
      „Festplattenvollzugriff“.
- [x] **M1a Gerät finden und per USB koppeln** – funktioniert (Rückmeldung 1. Dezember 2026).
- [ ] **M1 Echtes iPhone testen:** `brew install libimobiledevice ideviceinstaller`, iPhone per USB
      anschließen, Einrichtung durchlaufen, `opendock list`, erstes Backup über die Oberfläche,
      danach `opendock versions <UDID>`. Fehler in `src/device.rs` (Ausgabeformate der Werkzeuge) beheben.
- [ ] **M2 Verschlüsseltes Backup:** Backup-Passwort in den Geräteeinstellungen hinterlegen, prüfen,
      dass App-Daten, Nachrichten und Fotos gelesen werden (`src/crypto.rs`, `src/backup.rs`).
- [ ] **M3 WLAN:** WLAN-Verbindung einschalten (Werkzeuge → „WLAN-Verbindung einschalten“; benötigt
      `pymobiledevice3`), Kabel ziehen, `idevice_id -n` und `opendock daemon --once` prüfen.
- [ ] **M4 Programmpaket:** `packaging/macos/bundle.sh` laufen lassen. Prüfen: App startet auf einem
      Mac **ohne** Homebrew, `otool -L` aller Dateien in `Contents/Resources/tools` und
      `Contents/Frameworks` zeigt keine `/opt/homebrew`-Pfade, Dock-Symbol erscheint.
- [ ] **M5 Bibliotheken aus dem Quelltext bauen** statt aus Homebrew, mit
      `MACOSX_DEPLOYMENT_TARGET=14.0` und als Universal-Binary (arm64 + x86_64), damit das Paket auf
      älteren Macs und Intel-Macs läuft. Ergebnis in `bundle.sh` einbauen.
- [ ] **M6 .pkg für MDM-Verteilung:** zusätzlich zum DMG mit `pkgbuild`/`productbuild` erzeugen;
      optional LaunchAgent für `opendock daemon` installieren (`~/Library/LaunchAgents/org.opendock.daemon.plist`).
- [ ] **M7 Signieren und Beglaubigen** mit eigener Developer-ID (`codesign --options runtime`,
      `notarytool`), statt Ad-hoc-Signatur.

## 🐧 Linux (Arch/Omarchy, KDE)

Voraussetzungen: `sudo pacman -S rust cmake extra-cmake-modules qt6-base qt6-declarative kirigami qqc2-desktop-style libimobiledevice usbmuxd` (`ideviceinstaller` liegt im AUR; das OpenDock-Paket baut es selbst mit)

- [ ] **L1 Kern bauen und testen:** `cargo build --release && cargo test`.
- [ ] **L2 Oberfläche bauen:** `cmake -S linux -B linux/build && cmake --build linux/build`.
      Erwartbar: kleinere QML-/Kirigami-Fehler (Oberfläche wurde noch nie gebaut). Beheben, bis
      `OPENDOCK_CORE=$PWD/target/release/opendock ./linux/build/opendock-qt` startet.
- [ ] **L3 Bildschirmfoto prüfen:** `./target/release/opendock --screenshot /tmp/od.png` (Starter findet
      `linux/build/opendock-qt`), Bild ansehen und mit `macos/`-Oberfläche bzw. den Vorlagen vergleichen.
      Einrichtung (`OnboardingPage.qml`) und „Kein Gerät verbunden“ testen.
- [ ] **L4 Unter Omarchy/Hyprland** (Wayland, ohne KDE-Stil) und unter KDE Plasma ansehen;
      Farben/Abstände bei Bedarf anpassen.
- [ ] **L5 Echtes iPhone:** `sudo systemctl enable --now usbmuxd`, koppeln, Backup, App-Daten-Versionen,
      Regeln. Benutzerdienst testen: `systemctl --user enable --now opendock.service`.
- [ ] **L6 Arch-Paket:** `cd packaging/arch && makepkg -si`; prüfen, dass Desktop-Eintrag und
      Symbol im Startmenü erscheinen.
- [ ] **L7 Flatpak:** `flatpak-builder --user --install --force-clean build-dir packaging/flatpak/org.opendock.OpenDock.yml`.
      Git-Tags der Bibliotheken prüfen/aktualisieren (Versionen sind Schätzungen), USB-Zugriff über
      `/run/usbmuxd` testen. Für Flathub: `flatpak-cargo-generator` → `cargo-sources.json`, `--share=network` entfernen.
- [ ] **L8 Docker:** `cd docker && docker compose up -d --build`. Prüfen: netmuxd startet mit den
      Parametern aus `entrypoint.sh`, Gerät wird im WLAN gefunden (Kopplungsdatei in `data/lockdown`),
      tägliches Backup läuft (`docker compose logs -f`).

- [ ] **L9 Kürzel und Bedienung nach KDE-/GNOME-Richtlinien** (Issue #3): Strg+Q beenden, Strg+, Einstellungen,
      Strg+F suchen, Strg+W Fenster schließen, F5 aktualisieren, F1 Hilfe, Strg+1…9 Bereiche wie unter Windows
      (Windows-Kürzel siehe PR #5, `windows/OpenDock`). Kürzel dürfen beim Tippen in Feldern nicht greifen.
      Menü: unter KDE Hamburger- bzw. Menüleiste nach Kirigami-Art, Einstellungen als eigene Seite.
- [ ] **L10 Barrierefreiheit und Anzeige:** mit Orca (GNOME) und unter KDE durchgehen (Namen von Listenzeilen,
      Schaltflächen, Fortschritt), nur Tastatur, HiDPI und gebrochene Skalierung, hoher Kontrast, hell/dunkel
      und Akzentfarbe vom Desktop, Wayland und X11.
- [ ] **L11 Dateidialoge und Mitteilungen** über die XDG-Portale (auch im Flatpak), Backup-fertig-Meldungen
      als Desktop-Benachrichtigung (D-Bus).
- [ ] **L12 Entscheidung GNOME/KDE:** Kirigami-Oberfläche unter GNOME ansehen. Wenn sie dort fremd wirkt:
      zweite Oberfläche mit GTK 4 + libadwaita (`gtk4-rs`, Kern direkt als Rust-Crate) vorschlagen, wie bei
      Recipe-Journal und Kintree geplant. Entscheidung hier und in Issue #3 festhalten.

## 🪟 Windows 10/11

Voraussetzungen: Rust (MSVC) mit Visual-Studio-C++-Buildtools, .NET-8-SDK, App „Apple-Geräte“ aus dem Microsoft Store.

- [ ] **W1 Kern bauen und testen:** `cargo build --release; cargo test`. Pfade/Prozessaufrufe in
      `src/device.rs` und `src/rules.rs` (RunCommand über `cmd /C`) prüfen.
- [x] **W2 Oberfläche bauen:** `dotnet build windows\OpenDock -c Release -p:Platform=x64`.
      Erwartbar: XAML-/C#-Fehler (noch nie gebaut). Beheben, bis `OpenDockUI.exe` startet.
- [x] **W3 App-Symbol (9.12.2026):** `windows\tools\make-ico.ps1` erzeugt `Assets\app.ico` (16–256 px) und
      `logo.png`; als `<ApplicationIcon>`, im Fenster (`AppWindow.SetIcon`), in der Titelleiste und unter
      „Installierte Apps“ (MSI `ARPPRODUCTICON`).
- [x] **W3b Windows-Feinschliff (9.12.2026):** folgt dem Farbschema von Windows (hell, dunkel, hoher Kontrast)
      statt fest dunkler Farben; Titelleiste im Fenster; Tastenkürzel F5/Strg+R, Strg+B, Strg+1…4, Strg+,,
      Esc, F1 (Übersicht); Leerzustand „Kein iPhone verbunden“ mit Anleitung; neue Geräte erscheinen von
      selbst (Abfrage alle 5 s); Screenreader-Namen für Listeneinträge, Überschriften, Häkchen; Telefon-
      Abbildungen sind für Screenreader ausgeblendet; nur eine Aufgabe gleichzeitig.
      Offen: Durchgang mit der Sprachausgabe und echtem hohen Kontrast; „Entf“ hat noch nichts zu löschen.
- [x] **W4 Bildschirmfoto (9.12.2026):** `opendock.exe --screenshot C:\temp\od.png` muss ein Bild schreiben, ohne
      den Fokus zu stehlen (`ShowInBackground` in `MainWindow.xaml.cs`). Einrichtung und
      „Kein Gerät verbunden“ prüfen. Für Tests: `OPENDOCK_PAGE` (devices, backups, automation, headless,
      overview, messages, appdata) und `OPENDOCK_THEME=Light|Dark`.
- [ ] **W5 Gerätewerkzeuge:** passenden Windows-Build von libimobiledevice finden (die Adresse in
      `windows\bundle.ps1` ist eine Schätzung), Ausgabeformate gegen `src/device.rs` prüfen.
- [ ] **W6 Echtes iPhone:** koppeln, Backup, App-Daten-Versionen, Wiederherstellen in Ordner.
      Store-Link für „Apple-Geräte“ in `Onboarding.cs` prüfen.
- [~] **W7 Paket:** MSI-Installer (`windows\make-msi.ps1`) gebaut, geprüft und am 9.12.2026 auf Windows 11
      installiert (Programme, Startmenü, „Installierte Apps“ mit Symbol, App startet). Offen: frisches Windows ohne Entwicklungswerkzeuge, Deinstallation. Ursprünglich: `powershell -ExecutionPolicy Bypass -File windows\bundle.ps1` → ZIP auf einem
      frischen Windows testen. Optional MSIX oder Installer (Inno Setup/WiX) ergänzen.
- [ ] **W8 Headless:** `opendock.exe daemon` als geplante Aufgabe oder Dienst einrichten und dokumentieren.

## 🔁 Übergreifend

- [ ] **X1 CI:** GitHub Actions mit drei Jobs (macos-latest, ubuntu/arch-Container, windows-latest),
      die Kern, Oberfläche und Pakete bauen und `cargo test` laufen lassen.
- [ ] **X2 Einzelne App-Daten aufs Gerät zurückspielen** (bisher nur in Ordner bzw. ganzes Backup).
- [ ] **X3 Direkte Protokoll-Bibliothek prüfen** (Rust, z. B. `idevice`), um ohne externe Werkzeuge
      auszukommen.
- [ ] **X4 Fotovorschau unter Linux und Windows** (macOS zeigt bereits Vorschaubilder inkl. HEIC).

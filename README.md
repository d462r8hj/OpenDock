# OpenDock – freie Geräteverwaltung für iPhone und iPad

OpenDock ist freie Software (GPL-3.0-or-later) für **Linux, Windows und macOS**.
Es sichert iPhones und iPads, bewahrt **App-Daten laufend in Versionen** auf und
kann als **Headless-Dienst oder Docker-Container** täglich automatisch sichern,
sobald das Gerät im WLAN ist – und die Daten danach nach Regeln weiterverarbeiten.

## ⬇️ Download

**Alle Dateien:** [neueste Version auf der Release-Seite](https://github.com/d462r8hj/OpenDock/releases/latest)

| Dein System | Download |
|---|---|
| 🐧 Linux (die meisten Rechner) | [AppImage, x86_64](https://github.com/d462r8hj/OpenDock/releases/latest/download/OpenDock-x86_64.AppImage) |
| 🐧 Linux mit Flatpak | [Flatpak, x86_64](https://github.com/d462r8hj/OpenDock/releases/latest/download/OpenDock-x86_64.flatpak) · [Flatpak, ARM64](https://github.com/d462r8hj/OpenDock/releases/latest/download/OpenDock-aarch64.flatpak) |
| 🐧 Arch Linux / Omarchy | [Arch-Paket](https://github.com/d462r8hj/OpenDock/releases/latest/download/OpenDock-arch-x86_64.pkg.tar.zst) |
| 🍎 macOS 15 oder neuer, Apple-Chip | [DMG](https://github.com/d462r8hj/OpenDock/releases/latest/download/OpenDock-macOS-arm64.dmg) |
| 🪟 Windows | noch kein fertiges Paket |

> **Stand:** Getestet wurde noch **nicht mit einem echten iPhone**. Verlass dich noch nicht
> allein auf OpenDock, sondern behalte eine zweite Sicherung.

### Linux – am einfachsten (ein Befehl)

Terminal öffnen, einfügen, Enter:

```sh
curl -fsSL https://github.com/d462r8hj/OpenDock/releases/latest/download/install.sh | sh
```

Das Skript installiert bei Bedarf den USB-Dienst `usbmuxd` (fragt nach deinem Passwort), lädt
das AppImage, prüft die Prüfsumme und legt **OpenDock** ins Anwendungsmenü.
Aktualisieren: Befehl erneut ausführen. Entfernen:
`curl -fsSL https://github.com/d462r8hj/OpenDock/releases/latest/download/install.sh | sh -s -- --uninstall`

### Linux – ohne Terminal

**AppImage:** herunterladen → Rechtsklick → *Eigenschaften* → *Als Programm ausführen* erlauben → Doppelklick.
Läuft ab Ubuntu 22.04, Linux Mint 21, Debian 12 und auf neueren Distributionen.

**Flatpak:** herunterladen → Doppelklick → in *Software* bzw. *Discover* auf *Installieren*.
Voraussetzung ist eingerichtetes Flatpak ([Anleitung](https://flathub.org/setup)); die
KDE-Laufzeit wird von Flathub nachgeladen. Im Terminal: `flatpak install --user OpenDock-x86_64.flatpak`.
Die Datei aktualisiert sich nicht von selbst. Das Flatpak darf nur in deinen persönlichen Ordner
schreiben; für ein externes Laufwerk:
`flatpak override --user --filesystem=/run/media org.opendock.OpenDock`

**Arch / Omarchy:** `sudo pacman -U OpenDock-arch-x86_64.pkg.tar.zst`

**Für AppImage und Flatpak** muss `usbmuxd` auf dem Rechner installiert sein:
Ubuntu/Debian/Mint `sudo apt install usbmuxd` · Fedora `sudo dnf install usbmuxd` ·
Arch `sudo pacman -S usbmuxd`

Danach: iPhone anschließen, entsperren, **„Vertrauen“** tippen. Wird es nicht erkannt,
OpenDock bei angeschlossenem iPhone neu starten.

**Dienst ohne Fenster:** AppImage `~/.local/bin/OpenDock.AppImage daemon`, Flatpak
`flatpak run org.opendock.OpenDock daemon`. Die fertige systemd-Einheit bringt nur das Arch-Paket mit.

### macOS

DMG öffnen und OpenDock nach *Programme* ziehen. Die App ist noch nicht von Apple beglaubigt:
nach dem ersten Startversuch unter *Systemeinstellungen → Datenschutz & Sicherheit* auf
**„Dennoch öffnen“** klicken.

## Funktionen

| Bereich | Was es kann |
|---|---|
| Übersicht | Modell, iOS, Akku, Speicher, Seriennummer, Koppeln, WLAN-Verbindung einschalten |
| Sicherungen | Inkrementelles Vollbackup, Wiederherstellen aufs Gerät, verschlüsselte Backups (mit Passwort) |
| App-Daten (laufend) | Für alle oder ausgewählte Apps nach jedem Backup eine neue Version, nur wenn sich etwas geändert hat. Inhalte werden per SHA-256 dedupliziert. Jede Version lässt sich in einen Ordner wiederherstellen. |
| Apps | Installierte Apps mit Größen, .ipa installieren, Apps entfernen |
| Fotos, Nachrichten, Kontakte | Aus dem Backup ansehen; Export als Dateien, CSV und vCard |
| Dateisystem | Alle Bereiche (Domains) und Dateien des Backups durchsuchen und exportieren |
| Automatik & Regeln | Zeitplan (Intervall, Zeitfenster, nur WLAN, nur beim Laden) und Regeln nach jedem Backup |
| Headless & Docker | Derselbe Ablauf ohne Oberfläche |

### Regeln nach jedem Backup
App-Daten spiegeln (Muster wie `org.example.*`) · Fotos exportieren (nach Monat) ·
Nachrichten als CSV · Kontakte als vCard · Dateien nach Bereich/Pfad-Muster ·
Backup datiert archivieren · alte Versionen aufräumen · eigenen Befehl ausführen
(mit `OPENDOCK_UDID`, `OPENDOCK_DEVICE`, `OPENDOCK_BACKUP`, `OPENDOCK_APPDATA`).

## Aufbau: ein Kern, drei native Oberflächen

| System | Oberfläche | Ordner | Paket (Werkzeuge + Lizenzen inklusive) |
|---|---|---|---|
| macOS | SwiftUI | `macos/` – wird von `cargo build` mitgebaut | `packaging/macos/bundle.sh` → `OpenDock.app` als DMG |
| Linux (KDE, Omarchy, Hyprland, GNOME …) | Qt 6 + Kirigami | `linux/` (CMake) | Arch/Omarchy: `packaging/arch/PKGBUILD` (`makepkg -si`), sonst Flatpak `packaging/flatpak/` |
| Windows | WinUI 3 | `windows/OpenDock/` (.NET 8) | `windows/bundle.ps1` → ZIP, `windows/make-msi.ps1` → MSI-Installer (WiX 5; beide ohne Gerätewerkzeuge) |

Der Kern (`opendock`, Rust) erledigt alles Fachliche – Backups, App-Daten-Versionen,
Regeln, Headless-Dienst – und gibt den Oberflächen die Daten als JSON (`opendock api …`,
`opendock job …`). Alle Oberflächen und der Docker-Dienst teilen dieselbe `config.json`.
`opendock` ohne Argumente startet die passende Oberfläche.

## Gerätewerkzeuge und Lizenzen

Die Pakete bringen die freien **libimobiledevice**-Werkzeuge mit, samt Lizenztexten und
Quelltext (siehe `THIRD_PARTY_LICENSES.md`). Nicht mitgeliefert werden können:

- **Windows:** Apples USB-Treiber (App „Apple-Geräte“ aus dem Microsoft Store oder iTunes) –
  OpenDock erkennt, wenn er fehlt, und sagt Bescheid.
- **Linux:** der Systemdienst `usbmuxd` (das Arch-Paket zieht ihn als Abhängigkeit nach;
  beim Flatpak aus der Distribution installieren).

Selbst bauen ohne Paket: macOS `brew install libimobiledevice ideviceinstaller`,
Debian/Ubuntu `sudo apt install libimobiledevice-utils ideviceinstaller usbmuxd`.
Beim ersten Start führt eine Einrichtung durch Werkzeug-Prüfung, Ablageort, Koppeln des iPhones und Automatik (später über „Gerät → Einrichtung erneut starten“). Ohne Gerät zeigt OpenDock nur eine kurze Anleitung – keine Beispieldaten.

## Bauen

```sh
cargo build --release                      # Kern (+ auf macOS die SwiftUI-Oberfläche)
OPENDOCK_SKIP_UI=1 cargo build --release   # nur Kern/Dienst
cmake -S linux -B linux/build && cmake --build linux/build    # Linux-Oberfläche
dotnet build windows/OpenDock -c Release -p:Platform=x64      # Windows-Oberfläche
```

## Kommandozeile

```
opendock                         Oberfläche
opendock daemon [--once]         Headless-Dienst
opendock list                    Geräte (USB und WLAN)
opendock backup <udid|all>       Backup + App-Daten-Versionen + Regeln
opendock process <udid>          nur App-Daten-Versionen + Regeln
opendock versions <udid> [app]   Versionen anzeigen
opendock export <version.json> <ziel>
opendock config
```

Konfiguration: `OPENDOCK_CONFIG` (Ordner), Ablage: `OPENDOCK_BACKUPS`.
Oberfläche und Dienst teilen sich dieselbe `config.json`.

## Docker (Backups im WLAN)

1. iPhone einmal per USB an einem Rechner koppeln (`idevicepair pair`) und
   „Mit diesem iPhone über WLAN verbinden“ einschalten (Finder/iTunes oder
   `pymobiledevice3 lockdown wifi-connections --state on`).
2. Die Kopplungsdatei `<UDID>.plist` (Linux: `/var/lib/lockdown`, macOS:
   `/var/db/lockdown`, Windows: `%ProgramData%\Apple\Lockdown`) nach
   `docker/data/lockdown/` kopieren.
3. Starten:
   ```sh
   cd docker
   docker compose up -d --build
   docker compose logs -f opendock
   ```
4. In `docker/data/config/config.json` Zeitplan und Regeln anpassen; Exportziele
   sollten unter `/export` liegen (z. B. eine NAS-Freigabe einbinden).

Der Container nutzt `netmuxd`, um Geräte im WLAN zu finden, und braucht dafür
`network_mode: host`.

## Datenablage

```
<Ablage>/backups/<UDID>/                 Gerätebackup (Standardformat)
<Ablage>/appdata/<UDID>/apps/<App>/*.json  App-Daten-Versionen
<Ablage>/appdata/<UDID>/store/           deduplizierte Inhalte
<Ablage>/state.json                      letzte Sicherungen, Dienststatus
```

## Grenzen dieser Version

- Getestet wurde ohne echtes Gerät (mit nachgebauten Backups, siehe `tools/`).
- macOS-, Windows- und Linux-Oberfläche sind gebaut und angesehen (Linux mit einem Test-Backup und
  nachgestellten Gerätewerkzeugen).
- Das Windows-ZIP (siehe [Releases](https://github.com/d462r8hj/OpenDock/releases)) enthält die
  libimobiledevice-Werkzeuge nicht: in den Ordner `tools` neben `OpenDockUI.exe` legen oder in den PATH.
- App-Daten werden in Ordner wiederhergestellt; das Zurückspielen einzelner
  App-Daten direkt aufs Gerät ist noch nicht eingebaut (ganze Backups schon).
- Vorschaubilder für Fotos (auch HEIC) zeigt die macOS-Oberfläche; Linux und Windows listen Fotos nur.

## Weiterarbeit

Offene Build- und Testaufgaben je Betriebssystem stehen in `backlog.md`.

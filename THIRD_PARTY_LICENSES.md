# Mitgelieferte Fremdsoftware

OpenDock selbst steht unter der **GNU General Public License 3.0 oder neuer** (Datei `LICENSE`).
Damit OpenDock ohne Zusatzinstallation mit iPhone und iPad sprechen kann, liefern die fertigen
Pakete die folgenden freien Programme mit. Sie bleiben eigenständige Programme bzw. dynamisch
gebundene Bibliotheken und behalten ihre eigenen Lizenzen.

| Komponente | Lizenz | Quelltext |
|---|---|---|
| libplist | LGPL-2.1-or-later | https://github.com/libimobiledevice/libplist |
| libtatsu | LGPL-2.1-or-later | https://github.com/libimobiledevice/libtatsu |
| libimobiledevice-glue | LGPL-2.1-or-later | https://github.com/libimobiledevice/libimobiledevice-glue |
| libusbmuxd (+ iproxy) | LGPL-2.1-or-later (Werkzeuge GPL-2.0-or-later) | https://github.com/libimobiledevice/libusbmuxd |
| libimobiledevice (idevice_id, ideviceinfo, idevicebackup2, idevicepair) | LGPL-2.1-or-later (Werkzeuge GPL-2.0-or-later) | https://github.com/libimobiledevice/libimobiledevice |
| ideviceinstaller | GPL-2.0-or-later | https://github.com/libimobiledevice/ideviceinstaller |
| libzip (für ideviceinstaller) | BSD-3-Clause | https://libzip.org |
| OpenSSL 3 | Apache-2.0 | https://www.openssl.org |
| netmuxd (nur Docker-Abbild) | MIT | https://github.com/jkcoxson/netmuxd |
| SQLite (im Kern eingebaut) | Public Domain | https://sqlite.org |
| Rust-Bibliotheken des Kerns | MIT / Apache-2.0 | siehe `Cargo.lock`, Quelltext über crates.io |

Alle genannten Lizenzen sind mit der GPL-3.0 vereinbar.

## So erfüllen die Pakete die Lizenzpflichten

* **Lizenztexte:** Jedes Paket enthält diese Datei, `LICENSE` und die Original-Lizenzdateien
  der Bibliotheken (Ordner `licenses/`).
* **Quelltext:** `packaging/fetch-sources.sh` lädt genau die Quelltext-Archive der
  mitgelieferten Versionen herunter und legt sie neben das Paket (Ordner `sources/`). Die
  Release-Skripte (`packaging/macos/bundle.sh`, `windows/bundle.ps1`) rufen es automatisch auf,
  sodass Programm und Quelltext gemeinsam verteilt werden (GPL §6a / LGPL §6).
  Das Windows-ZIP enthält die Gerätewerkzeuge standardmäßig nicht; nur mit `-ToolsZip` kommen sie samt Quelltext hinzu.
* **Austauschbarkeit (LGPL):** Die Bibliotheken liegen als eigene dynamische Bibliotheken bzw.
  Programme im Paket und können durch eigene Builds ersetzt werden.
* **Nicht mitgeliefert:** Apples USB-Treiber für Windows („Apple Mobile Device Support“) ist
  nicht frei verteilbar. OpenDock erkennt, wenn er fehlt, und verweist auf die App
  „Apple-Geräte“ bzw. iTunes. Unter macOS und Linux wird kein solcher Treiber benötigt
  (Linux: Systemdienst `usbmuxd` aus der Distribution).
* **Linux-Pakete:** Das Arch-/Omarchy-Paket nutzt die Bibliotheken der Distribution (deren
  Lizenzen liegen unter `/usr/share/licenses`) und baut nur `ideviceinstaller` selbst mit.
  Flatpak und AppImage bauen die Gerätewerkzeuge aus dem Quelltext.

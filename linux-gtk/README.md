# OpenDock – GTK 4 / libadwaita

Native Linux-Oberfläche für OpenDock. Sie spricht wie die Qt-Oberfläche über
`opendock api …` und `opendock job …` mit dem Kern (siehe `src/api.rs`).

```bash
cargo build --release              # im Hauptordner: Kern `opendock`
cd linux-gtk && cargo build --release
../target/release/opendock         # startet opendock-gtk
```

Benötigt GTK ≥ 4.14 und libadwaita ≥ 1.5 (Entwicklerpakete zum Bauen).

Testmodus: `opendock-gtk --screenshot bild.png`; `OPENDOCK_PAGE` wählt die Seite
(`discover`, `devices`, `backups`, `automation`, `headless`, `onboarding`,
`overview`, `messages`, `appdata`, `tools`, `settings`).

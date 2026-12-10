# Design-Gap: OpenDock

Dieses Dokument gleicht OpenDock mit dem gemeinsamen Designsystem ab (`~/Projects/DesignSystem`, Quelle `tokens/tokens.json`, Übersicht `out/TOKENS.md`). Stand 09.12.2026. Es beschreibt nur, was sich ändern müsste; am Code ist noch nichts umgebaut.

**Akzent-Set:** `standard` (Blau).

> Hinweis: Laut `PROJEKTE.md` ist OpenDock „Rust + egui“. Das stimmt nicht mehr. Der Rust-Teil ist Kern und Daemon ohne egui. Die Oberflächen sind SwiftUI (`macos/`), WinUI 3 (`windows/`) und **Qt/QML mit Kirigami** (`linux/`), nicht GTK.

## Ist-Stand

| Bereich | Heute | Designsystem |
|---|---|---|
| Oberflächen | SwiftUI (macOS), WinUI 3, Qt/QML + Kirigami (Linux) | SwiftUI, WinUI 3, **GTK 4/libadwaita** |
| Erscheinung | **nur dunkel**, fest erzwungen: `.preferredColorScheme(.dark)` (Swift), `RequestedTheme="Dark"` (WinUI) | hell, dunkel und „Kontrast erhöhen“, folgt dem System |
| Farben | Eigene dunkle Palette im Stil einer Geräteverwaltung: `window #1B2129`, `card #2A323C`, `secondary`, `section`, Akzent `#2985FF`. In Swift 36 × `Color(red:…)`, in WinUI/QML feste Hex-Werte (`#1E242C`, `#F29F52`, `#5A8CD9` …) | Tokens; dunkel: `canvas #0F172A`, `card #1E293B`, `accent #3B82F6` |
| Schrift | Swift: **131 Stellen** mit `.system(size:)` (11–28 pt); WinUI: FontSize 12–28 fest; QML `pixelSize 26` | Systemtextstile bzw. `Ds…TextBlockStyle` / `.ds-*` |
| Radien | Swift 3, 4, 5, 6, 7, 8, 12, 14; WinUI 6; QML 5–24 | 6/8/12 |
| Tiefe | 5 Verläufe, 4 Schatten (u. a. Geräte-Illustration, Hintergrundbild) | flach; Illustrationen sind die Ausnahme (siehe unten) |
| Abschnittstitel | Großbuchstaben, 12 pt medium (`SectionLabel`) | `headline` bzw. `subheadline` in `textSecondary`, keine Versalien |
| Symbole | SF Symbols (Swift), Segoe (WinUI), Kirigami/Breeze (QML) | `DS.Icon`, `DsIcon…`, Adwaita-Namen |

## Was sich ändern müsste

### SwiftUI (`macos/`)
1. `Theme.swift` (`Palette`) durch `DesignSystem.swift` ersetzen. `Palette.*` auf `DS.Color.*` abbilden: `window` wird `canvas` bzw. `systemBackground`, `card` wird `card`, `selection` wird `DS.Color.selection`, `section` wird `textSecondary`.
2. `.preferredColorScheme(.dark)` entfernen und **Hellmodus** einführen. Das ist der größte Posten: Alle Ansichten müssen hell geprüft werden.
3. Die 131 festen Schriftgrößen auf `DS.Font.*` umstellen. Den Anfang machen die Bausteine `SectionLabel`, `Card`, `ActionCard`, `IconTile`, `Badge` und `CodeBlock`.
4. Radien auf 6/8/12 bringen. Schatten und Verläufe außerhalb von `PhoneArt`/`Wallpaper` entfernen.
5. Werte wie Speicherplatz, Akkustand und Backup-Größe mit `.dsValue()` darstellen.

### WinUI 3 (`windows/`)
1. Erst die Zweige `windows-polish` und `release-build` mergen.
2. `RequestedTheme="Dark"` entfernen und `DesignSystem.xaml` einbinden. Die Brushes `CardBrush`, `WindowBrush` und `SectionBrush` durch `DsCardBrush`, `DsCanvasBrush` und `DsTextSecondaryBrush` ersetzen.
3. Feste Schriftgrößen auf `Ds…TextBlockStyle` und Radien auf `DsRadius…` umstellen.

### Linux: Qt/QML → GTK 4
- Das Zielbild sieht GTK 4/libadwaita vor. Die QML-Oberfläche (7 Seiten, C++-Brücke `linux/src/core.cpp`) wäre ein Neubau, entweder mit gtk-rs direkt auf dem Rust-Kern oder in C mit derselben Brücke. Dabei `out/gtk/*.css` und die Adwaita-Symbole nutzen.
- Bis dahin bekommt QML nur die Token-Farben, falls überhaupt. Für QML gibt es noch keine generierte Ausgabe.

## Ausnahme Illustrationen
`PhoneArt` und `Wallpaper` sind schematische Geräteillustrationen und keine Oberflächenfarben. Sie dürfen Verläufe und Schatten behalten. Sie sollten aber in beiden Erscheinungen funktionieren, und ihr Rahmen (heute `Color(white: 0.12/0.45)`) sollte `fill`/`border` nutzen.

## Reihenfolge
1. Windows-Zweige mergen.
2. SwiftUI und WinUI gleichzeitig umstellen. Beide sind heute nur dunkel, also lohnt sich ein gemeinsamer Durchgang „Hellmodus + Tokens“.
3. Den GTK-Neubau für Linux entscheiden (siehe Frage).

## Offene Fragen
- Soll OpenDock bewusst dunkel bleiben (Werkzeug-Anmutung wie iMazing) oder wie alle Apps dem System folgen? Das Designsystem sieht „folgt dem System“ vor.
- GTK-Neubau oder QML vorerst behalten? Falls QML bleibt: Soll der Generator eine QML-Ausgabe (`Theme.qml`, wie bei GiroCrab) bekommen?

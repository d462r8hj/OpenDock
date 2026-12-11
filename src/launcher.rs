//! Startet die native Oberfläche des jeweiligen Systems.
//!   macOS:   OpenDockUI (SwiftUI)
//!   Linux:   opendock-gtk (GTK 4 / libadwaita), sonst opendock-qt (Qt 6 / Kirigami)
//!   Windows: OpenDockUI.exe (WinUI 3)
//! Die Oberfläche bekommt über OPENDOCK_CORE den Pfad dieses Programms.

use std::path::PathBuf;

fn candidates() -> Vec<PathBuf> {
    let mut v = vec![];
    if let Ok(p) = std::env::var("OPENDOCK_UI") {
        v.push(PathBuf::from(p));
    }
    let exe = std::env::current_exe().ok();
    let dir = exe.as_ref().and_then(|e| e.parent().map(|p| p.to_path_buf()));
    if cfg!(target_os = "macos") {
        if let Some(d) = &dir {
            // im Programmpaket: Contents/Resources/bin/opendock → Contents/MacOS/OpenDockUI
            v.push(d.join("../../MacOS/OpenDockUI"));
            v.push(d.join("OpenDockUI"));
        }
        if let Some(p) = option_env!("OPENDOCK_MAC_UI") {
            v.push(PathBuf::from(p));
        }
    } else if cfg!(windows) {
        if let Some(d) = &dir {
            // Achtung: Windows unterscheidet keine Groß-/Kleinschreibung – daher „OpenDockUI.exe“.
            v.push(d.join("OpenDockUI.exe"));
            v.push(d.join("ui").join("OpenDockUI.exe"));
        }
    } else {
        if let Some(d) = &dir {
            v.push(d.join("opendock-gtk"));
            v.push(d.join("../lib/opendock/opendock-gtk"));
            v.push(d.join("../linux-gtk/target/release/opendock-gtk"));
        }
        v.push(PathBuf::from("/usr/bin/opendock-gtk"));
        v.push(PathBuf::from("/app/bin/opendock-gtk"));
        if let Some(d) = &dir {
            v.push(d.join("opendock-qt"));
            v.push(d.join("../lib/opendock/opendock-qt"));
            v.push(d.join("../linux/build/opendock-qt"));
        }
        v.push(PathBuf::from("/usr/bin/opendock-qt"));
        v.push(PathBuf::from("/app/bin/opendock-qt"));
    }
    v
}

pub fn run(args: &[String]) -> i32 {
    let Some(ui) = candidates().into_iter().find(|p| p.is_file()) else {
        eprintln!(
            "Die Oberfläche wurde nicht gefunden.\n\
             macOS: wird mit `cargo build` automatisch gebaut (Swift nötig).\n\
             Linux: im Ordner linux-gtk/ mit `cargo build --release` bauen (GTK 4 + libadwaita).\n\
             Windows: im Ordner windows/ mit `dotnet build` bauen.\n\
             Ohne Oberfläche: `opendock --help`."
        );
        return 2;
    };
    let core = std::env::current_exe().unwrap_or_default();
    match std::process::Command::new(&ui).args(args).env("OPENDOCK_CORE", core).status() {
        Ok(s) => s.code().unwrap_or(1),
        Err(e) => {
            eprintln!("Oberfläche {} konnte nicht starten: {e}", ui.display());
            1
        }
    }
}

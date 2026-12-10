//! Baut auf macOS die SwiftUI-Oberfläche (macos/) gleich mit, damit `cargo build`
//! ein vollständiges Programm ergibt. Auf Linux und Windows werden die Oberflächen
//! mit ihren eigenen Werkzeugen gebaut (siehe linux/ und windows/).
//! Abschalten: OPENDOCK_SKIP_UI=1.

use std::path::PathBuf;
use std::process::Command;

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-changed=macos/Package.swift");
    println!("cargo:rerun-if-changed=macos/Sources");
    println!("cargo:rerun-if-env-changed=OPENDOCK_SKIP_UI");
    let target_os = std::env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    if target_os != "macos" || std::env::var("OPENDOCK_SKIP_UI").is_ok() {
        return;
    }
    let manifest = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").unwrap());
    let pkg = manifest.join("macos");
    if !pkg.join("Package.swift").exists() {
        return;
    }
    // OUT_DIR liegt unter target/<profil>/build/…; die Tiefe darunter hängt von der Cargo-Version ab.
    let out = PathBuf::from(std::env::var("OUT_DIR").unwrap());
    let profile_dir = out
        .ancestors()
        .find(|p| p.file_name().is_some_and(|n| n == "build"))
        .and_then(|p| p.parent())
        .expect("Cargo-Ausgabeordner nicht erkannt")
        .to_path_buf();
    let scratch = profile_dir.join("swift-ui");
    let release = std::env::var("PROFILE").map(|p| p == "release").unwrap_or(false);
    let conf = if release { "release" } else { "debug" };
    let status = Command::new("xcrun")
        .args(["swift", "build", "-c", conf, "--product", "OpenDockUI", "--package-path"])
        .arg(&pkg)
        .arg("--scratch-path")
        .arg(&scratch)
        // Umgebung von Cargo nicht an den Swift-Compiler weiterreichen
        .env_remove("CARGO_TARGET_DIR")
        .env_remove("RUSTFLAGS")
        .status();
    match status {
        Ok(s) if s.success() => {
            let bin = scratch.join(conf).join("OpenDockUI");
            println!("cargo:rustc-env=OPENDOCK_MAC_UI={}", bin.display());
        }
        Ok(s) => panic!("SwiftUI-Oberfläche konnte nicht gebaut werden ({s}). Mit OPENDOCK_SKIP_UI=1 nur den Kern bauen."),
        Err(e) => panic!("Swift nicht gefunden ({e}). Xcode oder die Command Line Tools installieren, oder OPENDOCK_SKIP_UI=1 setzen."),
    }
}

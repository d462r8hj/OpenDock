#!/bin/sh
# OpenDock für Linux installieren – für Einsteiger.
#   curl -fsSL https://github.com/d462r8hj/OpenDock/releases/latest/download/install.sh | sh
# Installiert (falls nötig) den USB-Dienst usbmuxd, lädt das AppImage, prüft die
# Prüfsumme und legt einen Eintrag im Anwendungsmenü an. Entfernen: sh install.sh --uninstall
set -eu

BASE=${OPENDOCK_RELEASE_URL:-https://github.com/d462r8hj/OpenDock/releases/latest/download}
APP=OpenDock-x86_64.AppImage
BIN=$HOME/.local/bin/OpenDock.AppImage
DATA=${XDG_DATA_HOME:-$HOME/.local/share}
DESKTOP=$DATA/applications/org.opendock.OpenDock.desktop
ICON=$DATA/icons/hicolor/512x512/apps/org.opendock.OpenDock.png

say() { printf '\n==> %s\n' "$1"; }
fail() { printf '\nFehler: %s\n' "$1" >&2; exit 1; }

main() {
    if [ "${1:-}" = "--uninstall" ]; then
        rm -f "$BIN" "$DESKTOP" "$ICON"
        say "OpenDock wurde entfernt. Deine Backups (~/OpenDock-Backups) bleiben erhalten."
        return
    fi

    [ "$(uname -m)" = x86_64 ] || fail "Das AppImage gibt es nur für x86_64. Bitte das Flatpak (aarch64) verwenden."
    command -v curl >/dev/null || fail "Bitte zuerst curl installieren."

    if ! command -v usbmuxd >/dev/null && [ ! -x /usr/sbin/usbmuxd ]; then
        say "Für die USB-Verbindung zum iPhone fehlt „usbmuxd“. Es wird jetzt installiert (Passwort nötig)."
        if command -v apt-get >/dev/null; then sudo apt-get install -y usbmuxd </dev/tty
        elif command -v dnf >/dev/null; then sudo dnf install -y usbmuxd </dev/tty
        elif command -v pacman >/dev/null; then sudo pacman -S --needed --noconfirm usbmuxd </dev/tty
        elif command -v zypper >/dev/null; then sudo zypper install -y usbmuxd </dev/tty
        else say "Bitte das Paket „usbmuxd“ selbst installieren."
        fi || say "usbmuxd konnte nicht installiert werden – bitte später nachholen."
    fi

    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    say "OpenDock wird heruntergeladen …"
    curl -fL --progress-bar -o "$tmp/$APP" "$BASE/$APP"
    curl -fsSL -o "$tmp/SHA256SUMS" "$BASE/SHA256SUMS"
    say "Prüfsumme wird geprüft …"
    (cd "$tmp" && grep " $APP\$" SHA256SUMS | sha256sum -c -) || fail "Prüfsumme stimmt nicht."

    mkdir -p "$(dirname "$BIN")" "$(dirname "$DESKTOP")" "$(dirname "$ICON")"
    install -m755 "$tmp/$APP" "$BIN"
    (cd "$tmp" && "$BIN" --appimage-extract usr/share/icons/hicolor/512x512/apps/org.opendock.OpenDock.png >/dev/null &&
        cp squashfs-root/usr/share/icons/hicolor/512x512/apps/org.opendock.OpenDock.png "$ICON") || true
    cat > "$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=OpenDock
Comment=Backups für iPhone und iPad
Exec="$BIN"
Icon=org.opendock.OpenDock
Categories=Utility;System;
StartupWMClass=opendock-qt
EOF
    command -v update-desktop-database >/dev/null && update-desktop-database "$DATA/applications" 2>/dev/null || true

    say "Fertig! Starte „OpenDock“ aus dem Anwendungsmenü. Dann iPhone anschließen, entsperren und „Vertrauen“ tippen."
    if ! command -v fusermount3 >/dev/null && ! command -v fusermount >/dev/null; then
        say "Hinweis: Falls OpenDock nicht startet, bitte das Paket „fuse3“ installieren."
    fi
}

# Erst am Ende ausführen, damit ein abgebrochener Download nichts Halbes startet.
main "$@"

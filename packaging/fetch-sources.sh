#!/bin/sh
# Lädt die Quelltext-Archive der mitgelieferten Gerätewerkzeuge (für die Lizenzpflichten).
# Aufruf: packaging/fetch-sources.sh <zielordner>
# Versionen: aus Homebrew (macOS) übernommen, sonst die Standardwerte unten; per Umgebung änderbar.
set -eu
DEST="${1:-dist/sources}"
mkdir -p "$DEST"

ver() { # ver <formel> <standard>
    if command -v brew >/dev/null 2>&1; then
        v=$(brew list --versions "$1" 2>/dev/null | awk '{print $2}' | sed 's/_[0-9]*$//')
        [ -n "$v" ] && { echo "$v"; return; }
    fi
    echo "$2"
}

LIBPLIST=${LIBPLIST:-$(ver libplist 2.7.0)}
GLUE=${GLUE:-$(ver libimobiledevice-glue 1.3.1)}
LIBUSBMUXD=${LIBUSBMUXD:-$(ver libusbmuxd 2.1.1)}
LIBIMOBILEDEVICE=${LIBIMOBILEDEVICE:-$(ver libimobiledevice 1.4.0)}
IDEVICEINSTALLER=${IDEVICEINSTALLER:-$(ver ideviceinstaller 1.2.0)}

fetch() { # fetch <projekt> <version>
    url="https://github.com/libimobiledevice/$1/archive/refs/tags/$2.tar.gz"
    out="$DEST/$1-$2.tar.gz"
    [ -f "$out" ] && return
    echo "Lade $1 $2"
    curl -fsSL "$url" -o "$out" || {
        # manche Projekte taggen mit führendem „v“ oder liefern nur Release-Archive
        curl -fsSL "https://github.com/libimobiledevice/$1/releases/download/$2/$1-$2.tar.bz2" -o "${out%.tar.gz}.tar.bz2" ||
        echo "Warnung: Quelltext für $1 $2 nicht gefunden – bitte von https://github.com/libimobiledevice/$1 ergänzen" >&2
    }
}

fetch libplist "$LIBPLIST"
fetch libtatsu "${LIBTATSU:-$(ver libtatsu 1.1.1)}"
fetch libimobiledevice-glue "$GLUE"
fetch libusbmuxd "$LIBUSBMUXD"
fetch libimobiledevice "$LIBIMOBILEDEVICE"
fetch ideviceinstaller "$IDEVICEINSTALLER"

cat > "$DEST/README.txt" <<EOF
Quelltext der mit OpenDock verteilten Gerätewerkzeuge.
libplist $LIBPLIST, libimobiledevice-glue $GLUE, libusbmuxd $LIBUSBMUXD,
libimobiledevice $LIBIMOBILEDEVICE, ideviceinstaller $IDEVICEINSTALLER.
OpenDock selbst: Quelltext dieses Projekts (GPL-3.0-or-later).
EOF
echo "Quelltexte liegen in $DEST"

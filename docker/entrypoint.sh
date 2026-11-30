#!/bin/sh
# Startet netmuxd (Geräte im WLAN) und danach den OpenDock-Dienst.
set -e

if [ "${OPENDOCK_NETMUXD:-1}" = "1" ]; then
    echo "netmuxd startet (Kopplungsdaten: /var/lib/lockdown)"
    netmuxd --disable-unix --host 127.0.0.1 --plist-storage /var/lib/lockdown &
    sleep 2
fi

if [ ! -f /config/config.json ]; then
    echo "Erste Ausführung: Standardkonfiguration wird in /config angelegt"
fi

if [ -z "$(ls -A /var/lib/lockdown 2>/dev/null)" ]; then
    echo "Hinweis: /var/lib/lockdown ist leer. Bitte die Kopplungsdatei <UDID>.plist"
    echo "eines gekoppelten Rechners dorthin kopieren (siehe README)."
fi

exec opendock "$@"

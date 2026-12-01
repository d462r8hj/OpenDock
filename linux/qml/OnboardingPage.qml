// Einrichtung beim ersten Start (Linux/Kirigami): Werkzeuge, Ablageort, iPhone verbinden, Automatik.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

RowLayout {
    id: ob
    property int step: 0
    readonly property var steps: [["Willkommen", "user-welcome"], ["Gerätewerkzeuge", "tools"], ["Ablageort", "folder"],
                                  ["iPhone verbinden", "smartphone"], ["Automatik", "view-history"], ["Fertig", "checkmark"]]
    property var cfg: core.api(["config"])
    spacing: 0

    function save() { core.api(["set-config"], JSON.stringify(cfg)); cfg = core.api(["config"]); root.refresh() }
    function finish() { core.api(["finish-onboarding"]); root.onboarding = false; root.refresh() }

    Timer { interval: 3000; repeat: true; running: ob.step === 1 || ob.step === 3; onTriggered: root.refresh() }

    // Schritte links
    Rectangle {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        Layout.fillHeight: true
        color: Kirigami.Theme.alternateBackgroundColor
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing * 2
            Kirigami.Heading { text: "OpenDock einrichten"; level: 2; Layout.bottomMargin: Kirigami.Units.gridUnit }
            Repeater {
                model: ob.steps
                delegate: Controls.ItemDelegate {
                    Layout.fillWidth: true
                    text: modelData[0]
                    icon.name: index < ob.step ? "checkmark" : modelData[1]
                    highlighted: index === ob.step
                    font.bold: true
                    onClicked: ob.step = index
                }
            }
            Item { Layout.fillHeight: true }
            Controls.Button { text: "Einrichtung überspringen"; flat: true; onClicked: ob.finish() }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.margins: Kirigami.Units.gridUnit * 2
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Heading { text: ob.steps[ob.step][0]; level: 1 }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: ob.step

            ColumnLayout {
                Controls.Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "OpenDock sichert dein iPhone oder iPad – per Kabel oder im WLAN – und bewahrt die Daten deiner Apps laufend in Versionen auf. Alles bleibt auf deinem Rechner oder NAS." }
                Kirigami.Card {
                    Layout.fillWidth: true
                    contentItem: Kirigami.FormLayout {
                        Controls.Label { Kirigami.FormData.label: "Vollständige Backups:"; text: "nach dem ersten nur noch Änderungen" }
                        Controls.Label { Kirigami.FormData.label: "App-Daten laufend:"; text: "pro App eine neue Version nach jedem Backup" }
                        Controls.Label { Kirigami.FormData.label: "Täglich im WLAN:"; text: "auch ohne geöffnetes Fenster (Dienst oder Docker)" }
                        Controls.Label { Kirigami.FormData.label: "Regeln:"; text: "Fotos, Chats, Kontakte und App-Daten automatisch ablegen" }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                Controls.Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "OpenDock nutzt die freien libimobiledevice-Werkzeuge und den Systemdienst usbmuxd. Flatpak und AppImage bringen die Werkzeuge mit; usbmuxd kommt aus deiner Distribution." }
                Repeater {
                    model: root.appState.tools || []
                    delegate: Controls.Label { text: (modelData.found ? "✔ " : "✖ ") + modelData.name + (modelData.found ? "  –  " + modelData.path : "  –  nicht gefunden") }
                }
                Controls.Label { text: (root.appState.usb_service ? "✔ " : "✖ ") + "USB-Dienst usbmuxd" + (root.appState.usb_service ? " läuft" : " läuft nicht") }
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: (root.appState.tools_missing || []).length > 0 || !root.appState.usb_service
                    type: Kirigami.MessageType.Warning
                    text: "usbmuxd einmalig im Terminal installieren:\nUbuntu/Debian/Mint:  sudo apt install usbmuxd\nFedora:  sudo dnf install usbmuxd\nArch/Omarchy:  sudo pacman -S usbmuxd\nDanach iPhone anschließen und OpenDock neu starten."
                }
                RowLayout {
                    Controls.Button { text: "Werkzeug-Ordner wählen …"; onClicked: { const d = core.chooseFolder("Ordner mit den Gerätewerkzeugen"); if (d) { ob.cfg.tools_dir = d; ob.save() } } }
                    Controls.Button { text: "Erneut prüfen"; icon.name: "view-refresh"; onClicked: root.refresh() }
                }
                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                Controls.Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "Hier legt OpenDock Backups und App-Daten-Versionen ab. Ein externes Laufwerk oder eine NAS-Freigabe ist ideal." }
                RowLayout {
                    Kirigami.Icon { source: "folder"; implicitWidth: Kirigami.Units.iconSizes.large; implicitHeight: implicitWidth }
                    Controls.Label { text: ob.cfg.backup_root || ""; Layout.fillWidth: true; elide: Text.ElideMiddle }
                    Controls.Button { text: "Auswählen …"; onClicked: { const d = core.chooseFolder("Ablageort wählen"); if (d) { ob.cfg.backup_root = d; ob.save() } } }
                }
                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                Controls.Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "1. iPhone per USB anschließen   2. Entsperren   3. Auf dem iPhone „Vertrauen“ tippen und den Gerätecode eingeben." }
                Controls.BusyIndicator { visible: root.devices.length === 0 }
                Controls.Label { visible: root.devices.length === 0; text: "Warte auf ein Gerät …"; opacity: 0.7 }
                Repeater {
                    model: root.devices
                    delegate: RowLayout {
                        Kirigami.Icon { source: "smartphone"; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                        Controls.Label { text: modelData.name + "  –  " + modelData.model + ", iOS " + modelData.ios; Layout.fillWidth: true }
                        Controls.Button { text: "Koppeln"; onClicked: root.run("Koppeln", ["pair", modelData.udid]) }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Controls.CheckBox { Kirigami.FormData.label: "Zeitplan:"; text: "Täglich automatisch sichern"; checked: ob.cfg.schedule.interval_hours === 24; onToggled: { ob.cfg.schedule.interval_hours = checked ? 24 : 168; ob.save() } }
                    Controls.CheckBox { text: "Nur im WLAN (nicht per USB)"; checked: ob.cfg.schedule.wifi_only; onToggled: { ob.cfg.schedule.wifi_only = checked; ob.save() } }
                    Controls.CheckBox { text: "Nur während das iPhone lädt"; checked: ob.cfg.schedule.require_charging; onToggled: { ob.cfg.schedule.require_charging = checked; ob.save() } }
                    Controls.ComboBox {
                        Kirigami.FormData.label: "App-Daten laufend sichern:"
                        model: ["Alle Apps", "Später auswählen", "Aus"]
                        onActivated: (i) => { if (i !== 1) root.devices.forEach(d => core.api(["set-scope", d.udid, i === 0 ? "all" : "none"])) }
                    }
                    Controls.Button {
                        visible: root.devices.length > 0
                        text: "WLAN-Verbindung einschalten"
                        onClicked: root.run("WLAN einschalten", ["wifi", root.devices[0].udid])
                    }
                }
                Item { Layout.fillHeight: true }
            }

            ColumnLayout {
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: true
                    type: root.devices.length > 0 ? Kirigami.MessageType.Positive : Kirigami.MessageType.Information
                    text: root.devices.length > 0 ? root.devices[0].name + " ist eingerichtet." : "Noch kein Gerät verbunden – OpenDock erkennt es, sobald du es anschließt."
                }
                Controls.Label { Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.7; text: "Für Backups ohne geöffnetes Fenster: systemctl --user enable --now opendock.service" }
                Controls.Button {
                    visible: root.devices.length > 0
                    text: "Erstes Backup jetzt starten"
                    icon.name: "document-save"
                    onClicked: { ob.finish(); root.run("Backup", ["backup", root.devices[0].udid]) }
                }
                Item { Layout.fillHeight: true }
            }
        }

        RowLayout {
            Controls.Button { text: "Zurück"; visible: ob.step > 0; onClicked: ob.step-- }
            Item { Layout.fillWidth: true }
            Controls.Label { text: "Schritt " + (ob.step + 1) + " von " + ob.steps.length; opacity: 0.6 }
            Controls.Button {
                text: ob.step === ob.steps.length - 1 ? "OpenDock öffnen" : (ob.step === 0 ? "Los geht’s" : "Weiter")
                highlighted: true
                onClicked: ob.step === ob.steps.length - 1 ? ob.finish() : ob.step++
            }
        }
    }
}

// Headless-Dienst und Docker-Container.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.ScrollView {
    id: hl
    ColumnLayout {
        width: hl.width - Kirigami.Units.gridUnit * 2
        x: Kirigami.Units.gridUnit
        spacing: Kirigami.Units.largeSpacing
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit
            visible: true
            type: root.appState.daemon && root.appState.daemon.alive ? Kirigami.MessageType.Positive : Kirigami.MessageType.Information
            text: root.appState.daemon && root.appState.daemon.alive ? "Der Headless-Dienst läuft." : "Der Headless-Dienst läuft gerade nicht."
        }
        Controls.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "Der Dienst sucht regelmäßig nach Geräten. Ist ein iPhone im selben WLAN und das letzte Backup älter als das Intervall, sichert er es, legt App-Daten-Versionen an und führt die Regeln aus."
        }
        Kirigami.Heading { level: 3; text: "Als systemd-Dienst (Benutzer)" }
        Controls.TextArea {
            Layout.fillWidth: true
            readOnly: true
            font.family: "monospace"
            text: "systemctl --user enable --now opendock.service\njournalctl --user -fu opendock"
        }
        Kirigami.Heading { level: 3; text: "Als Docker-Container" }
        Controls.TextArea {
            Layout.fillWidth: true
            readOnly: true
            font.family: "monospace"
            text: "cd docker\ndocker compose up -d --build\ndocker compose logs -f opendock"
        }
        Controls.Button { text: "Prüflauf wie der Dienst"; icon.name: "system-run"; onClicked: root.run("Prüflauf", ["tick"]) }
    }
}

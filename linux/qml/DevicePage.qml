// Geräteansicht: linke Gerätespalte, rechts Übersicht, Daten, Werkzeuge und Einstellungen.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

RowLayout {
    id: page
    property var device: ({})
    property int tab: startPage === "messages" || startPage === "appdata" ? 1 : (startPage === "tools" ? 2 : (startPage === "settings" ? 3 : 0))
    spacing: 0

    // Linke Gerätespalte
    Rectangle {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        Layout.fillHeight: true
        color: Kirigami.Theme.alternateBackgroundColor
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing * 2
            spacing: Kirigami.Units.smallSpacing
            PhoneArt { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Kirigami.Units.gridUnit * 2 }
            Kirigami.Heading { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Kirigami.Units.largeSpacing; level: 2; text: device.name || "" }
            Controls.Label { Layout.alignment: Qt.AlignHCenter; text: (device.model || "") + " - iOS " + (device.ios || ""); opacity: 0.6 }
            Controls.Label { Layout.alignment: Qt.AlignHCenter; text: (device.battery !== null && device.battery !== undefined ? device.battery + " % " : "") + "· " + (device.conn || ""); opacity: 0.6 }
            Item { Layout.preferredHeight: Kirigami.Units.gridUnit * 2 }
            Repeater {
                model: [["Übersicht", "documentinfo"], ["Daten", "folder"], ["Werkzeuge", "tools"], ["Einstellungen", "configure"]]
                delegate: Controls.ItemDelegate {
                    Layout.fillWidth: true
                    text: modelData[0]
                    icon.name: modelData[1]
                    highlighted: page.tab === index
                    font.bold: true
                    onClicked: page.tab = index
                }
            }
            Item { Layout.fillHeight: true }
        }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: page.tab

        // Übersicht
        Controls.ScrollView {
            RowLayout {
                width: parent ? parent.width - Kirigami.Units.gridUnit * 2 : 0
                x: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.largeSpacing
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    Kirigami.Card {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.gridUnit
                        header: Kirigami.Heading { level: 4; text: "GERÄTEDATEN"; opacity: 0.7; padding: Kirigami.Units.largeSpacing }
                        contentItem: Kirigami.FormLayout {
                            Controls.Label { Kirigami.FormData.label: "Status"; text: "Verbindung über " + device.conn; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "Telefonnummer"; text: device.phone || "–"; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "Letzte Datensicherung"; text: (device.last_backup || "–").replace("T", " ").slice(0, 16); font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "Modell"; text: device.model || ""; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "Betriebssystem"; text: "iOS " + device.ios + " (" + device.build + ")"; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "Seriennummer"; text: device.serial || ""; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "Gerätekennung (UDID)"; text: device.udid || ""; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "WLAN-Adresse"; text: device.wifi_mac || ""; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "App-Daten-Versionen"; text: device.app_versions + " (" + device.apps_tracked + " Apps)"; font.bold: true }
                            Controls.Label { Kirigami.FormData.label: "Letztes Ergebnis"; text: device.last_result || "–"; font.bold: true }
                        }
                    }
                    Kirigami.Card {
                        Layout.fillWidth: true
                        header: Kirigami.Heading { level: 4; text: "SPEICHERPLATZ"; opacity: 0.7; padding: Kirigami.Units.largeSpacing }
                        contentItem: ColumnLayout {
                            Controls.ProgressBar { Layout.fillWidth: true; from: 0; to: Math.max(device.total_bytes || 1, 1); value: (device.total_bytes || 0) - (device.free_bytes || 0) }
                            Controls.Label { text: ((device.total_bytes - device.free_bytes) / 1e9).toFixed(1) + " GB von " + (device.total_bytes / 1e9).toFixed(0) + " GB belegt" }
                        }
                    }
                }
                Kirigami.Card {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 18
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: Kirigami.Units.gridUnit
                    header: Kirigami.Heading { level: 4; text: "SCHNELLE AKTIONEN"; opacity: 0.7; padding: Kirigami.Units.largeSpacing }
                    contentItem: ColumnLayout {
                        Controls.ItemDelegate { Layout.fillWidth: true; text: "Sichern"; icon.name: "document-save"; onClicked: root.run("Backup", ["backup", device.udid]) }
                        Controls.ItemDelegate { Layout.fillWidth: true; text: "App-Daten versionieren"; icon.name: "view-history"; onClicked: root.run("App-Daten", ["process", device.udid]) }
                        Controls.ItemDelegate { Layout.fillWidth: true; text: "Apps verwalten"; icon.name: "applications-all"; onClicked: page.tab = 1 }
                        Controls.ItemDelegate { Layout.fillWidth: true; text: "Alle Daten exportieren"; icon.name: "document-export"; onClicked: root.run("Regeln", ["rules", device.udid]) }
                        Controls.ItemDelegate { Layout.fillWidth: true; text: "Backup wiederherstellen"; icon.name: "edit-undo"; onClicked: restoreDialog.open() }
                        Controls.ItemDelegate { Layout.fillWidth: true; text: "WLAN einschalten"; icon.name: "network-wireless"; onClicked: root.run("WLAN", ["wifi", device.udid]) }
                        Controls.ItemDelegate { Layout.fillWidth: true; text: "Koppeln (USB)"; icon.name: "network-connect"; onClicked: root.run("Koppeln", ["pair", device.udid]) }
                    }
                }
            }
        }

        DataPages { device: page.device; startTab: startPage === "appdata" ? 1 : 0 }

        // Werkzeuge
        Controls.ScrollView {
            id: toolsView
            contentWidth: availableWidth
            GridLayout {
                width: toolsView.availableWidth - Kirigami.Units.gridUnit * 2
                x: Kirigami.Units.gridUnit
                columns: width > 620 ? 2 : 1
                uniformCellWidths: true
                Repeater {
                    model: [
                        ["Sichern", "Alle Daten des Geräts sichern", "document-save", ["backup"]],
                        ["App-Daten versionieren", "Aus dem letzten Backup neue Versionen anlegen", "view-history", ["process"]],
                        ["Alle Daten exportieren", "Regeln jetzt ausführen", "document-export", ["rules"]],
                        ["Koppeln", "Vertrauensstellung per USB herstellen", "network-connect", ["pair"]],
                        ["WLAN-Verbindung einschalten", "Für tägliche Backups ohne Kabel", "network-wireless", ["wifi"]]
                    ]
                    delegate: Kirigami.AbstractCard {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.largeSpacing
                        contentItem: RowLayout {
                            Kirigami.Icon { source: modelData[2]; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                            ColumnLayout {
                                Kirigami.Heading { level: 4; text: modelData[0] }
                                Controls.Label { text: modelData[1]; opacity: 0.7 }
                            }
                        }
                        onClicked: root.run(modelData[0], modelData[3].concat([device.udid]))
                    }
                }
            }
        }

        // Einstellungen
        Kirigami.FormLayout {
            Controls.Switch {
                Kirigami.FormData.label: "Automatische Backups:"
                text: "täglich sichern"
                checked: !!device.auto_backup
                onToggled: {
                    const cfg = core.api(["config"])
                    const d = (cfg.devices || []).find(x => x.udid === device.udid)
                    if (d) d.auto_backup = checked
                    core.api(["set-config"], JSON.stringify(cfg))
                    root.refresh()
                }
            }
            Controls.Label { Kirigami.FormData.label: "Backup-Verschlüsselung:"; text: device.backup && device.backup.encrypted ? "aktiv" : "aus" }
            Kirigami.PasswordField {
                id: pw
                Kirigami.FormData.label: "Backup-Passwort:"
                onAccepted: {
                    const cfg = core.api(["config"])
                    const d = (cfg.devices || []).find(x => x.udid === device.udid)
                    if (d) d.backup_password = text
                    core.api(["set-config"], JSON.stringify(cfg))
                    text = ""
                    root.refresh()
                }
            }
            Controls.Label { Kirigami.FormData.label: "Speicherort:"; text: root.appState.backup_root || "" }
        }
    }

    Kirigami.PromptDialog {
        id: restoreDialog
        title: "Backup wiederherstellen?"
        subtitle: "Das Gerät wird mit dem letzten Backup überschrieben und startet neu."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: root.run("Wiederherstellung", ["restore", device.udid])
    }
}

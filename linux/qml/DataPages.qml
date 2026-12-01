// Daten: Nachrichten, App-Daten (laufend), Kontakte, Apps, Dateisystem.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: dataView
    property var device: ({})
    property int startTab: 0
    property var content: ({})
    property var apps: []
    property var histories: []
    property var versions: []
    property var messages: []
    property string app: ""
    spacing: 0

    function load() {
        if (!device || !device.udid) return
        const c = core.api(["content", device.udid]); content = c.error ? {} : c
        const a = core.api(["apps", device.udid]); apps = a.error ? [] : a
        const h = core.api(["histories", device.udid]); histories = h.error ? [] : h
        if (histories.length > 0) selectApp(histories[0].bundle)
        if ((content.chats || []).length > 0) messages = core.api(["messages", device.udid, String(content.chats[0].id)])
    }
    function selectApp(b) { app = b; const v = core.api(["versions", device.udid, b]); versions = v.error ? [] : v }
    Component.onCompleted: load()
    onDeviceChanged: load()

    Controls.TabBar {
        id: tabs
        Layout.fillWidth: true
        currentIndex: dataView.startTab
        Controls.TabButton { text: "Nachrichten"; icon.name: "mail-message" }
        Controls.TabButton { text: "App-Daten (laufend)"; icon.name: "view-history" }
        Controls.TabButton { text: "Kontakte"; icon.name: "contact-new" }
        Controls.TabButton { text: "Apps"; icon.name: "applications-all" }
        Controls.TabButton { text: "Dateisystem"; icon.name: "folder" }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: tabs.currentIndex

        // Nachrichten
        RowLayout {
            spacing: 0
            ListView {
                Layout.preferredWidth: Kirigami.Units.gridUnit * 20
                Layout.fillHeight: true
                clip: true
                model: content.chats || []
                delegate: Controls.ItemDelegate {
                    width: ListView.view.width
                    contentItem: RowLayout {
                        Avatar { name: modelData.title; implicitWidth: Kirigami.Units.iconSizes.large; implicitHeight: implicitWidth }
                        ColumnLayout {
                            Controls.Label { text: modelData.title; font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
                            Controls.Label { text: modelData.count + " Nachrichten"; opacity: 0.7 }
                        }
                    }
                    onClicked: dataView.messages = core.api(["messages", device.udid, String(modelData.id)])
                }
            }
            Kirigami.Separator { Layout.fillHeight: true }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: Kirigami.Units.smallSpacing
                model: dataView.messages
                delegate: Item {
                    width: ListView.view.width
                    height: bubble.height + Kirigami.Units.smallSpacing
                    Rectangle {
                        id: bubble
                        anchors.right: modelData.from_me ? parent.right : undefined
                        anchors.left: modelData.from_me ? undefined : parent.left
                        anchors.margins: Kirigami.Units.largeSpacing
                        width: Math.min(txt.implicitWidth + 24, parent.width * 0.65)
                        height: txt.implicitHeight + 14
                        radius: 14
                        color: modelData.from_me ? Kirigami.Theme.highlightColor : Kirigami.Theme.alternateBackgroundColor
                        Controls.Label { id: txt; anchors.centerIn: parent; width: parent.width - 24; text: modelData.text; wrapMode: Text.Wrap; color: modelData.from_me ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor }
                    }
                }
            }
        }

        // App-Daten (laufend)
        RowLayout {
            spacing: 0
            ColumnLayout {
                Layout.fillWidth: false
                Layout.preferredWidth: Kirigami.Units.gridUnit * 20
                Layout.maximumWidth: Kirigami.Units.gridUnit * 20
                Layout.fillHeight: true
                RowLayout {
                    Layout.margins: Kirigami.Units.smallSpacing
                    Controls.Button { text: "Alle Apps"; onClicked: { core.api(["set-scope", device.udid, "all"]); dataView.load() } }
                    Controls.Button { text: "Keine"; onClicked: { core.api(["set-scope", device.udid, "none"]); dataView.load() } }
                    Controls.Button { text: "Jetzt sichern"; icon.name: "document-save"; onClicked: root.run("Backup", ["backup", device.udid]) }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: dataView.apps
                    delegate: Controls.CheckDelegate {
                        width: ListView.view.width
                        text: modelData.name + "\n" + modelData.bundle
                        checked: modelData.tracked
                        highlighted: dataView.app === modelData.bundle
                        onClicked: {
                            const list = dataView.apps.filter(a => a.bundle === modelData.bundle ? checked : a.tracked).map(a => a.bundle)
                            core.api(["set-scope", device.udid, list.length ? list.join(",") : "none"])
                            dataView.selectApp(modelData.bundle)
                        }
                    }
                }
            }
            Kirigami.Separator { Layout.fillHeight: true }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: Kirigami.Units.largeSpacing
                Kirigami.Heading { level: 2; text: dataView.app }
                Controls.Label { visible: dataView.versions.length === 0; text: "Noch keine Version – sie entsteht beim nächsten Backup."; opacity: 0.7 }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: dataView.versions
                    delegate: Controls.ItemDelegate {
                        width: ListView.view.width
                        text: modelData.created.replace("T", " ").slice(0, 16) + "   ·   " + modelData.files + " Dateien   ·   " + (modelData.total_bytes / 1e6).toFixed(1) + " MB   ·   +" + modelData.added + " ~" + modelData.changed + " −" + modelData.removed
                        onClicked: {
                            const dest = core.chooseFolder("Zielordner für die App-Daten")
                            if (dest) root.run("App-Daten wiederherstellen", ["export-version", device.udid, modelData.file, dest])
                        }
                    }
                }
            }
        }

        // Kontakte
        ListView {
            clip: true
            model: content.contacts || []
            delegate: Controls.ItemDelegate {
                width: ListView.view.width
                contentItem: RowLayout {
                    Avatar { name: (modelData.first + " " + modelData.last).trim() || modelData.org; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                    Controls.Label { text: ((modelData.first + " " + modelData.last).trim() || modelData.org); font.bold: true; Layout.preferredWidth: 240 }
                    Controls.Label { text: modelData.phones.join(", "); Layout.preferredWidth: 200 }
                    Controls.Label { text: modelData.emails.join(", "); opacity: 0.7 }
                }
            }
        }

        // Apps
        ListView {
            clip: true
            model: dataView.apps
            delegate: Controls.ItemDelegate {
                width: ListView.view.width
                contentItem: RowLayout {
                    Controls.Label { text: modelData.name; font.bold: true; Layout.preferredWidth: 260 }
                    Controls.Label { text: modelData.version; Layout.preferredWidth: 90 }
                    Controls.Label { text: (modelData.data_bytes / 1e6).toFixed(0) + " MB Daten"; Layout.fillWidth: true }
                    Controls.Button { text: "Entfernen"; onClicked: root.run("App entfernen", ["uninstall", device.udid, modelData.bundle]) }
                }
            }
        }

        // Dateisystem
        ListView {
            clip: true
            model: content.domains || []
            delegate: Controls.ItemDelegate {
                width: ListView.view.width
                text: modelData.name + "  (" + modelData.count + " Dateien)"
                icon.name: "folder"
                onClicked: {
                    const dest = core.chooseFolder("Bereich exportieren nach …")
                    if (dest) root.run("Bereich exportieren", ["export-domain", device.udid, modelData.name, dest])
                }
            }
        }
    }
}

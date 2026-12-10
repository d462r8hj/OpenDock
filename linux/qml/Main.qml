// OpenDock – Hauptfenster (Kirigami). Seitenleiste wie in der macOS-Oberfläche.
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.ApplicationWindow {
    id: root
    title: "OpenDock"
    width: 1440
    height: 900
    minimumWidth: 1000
    minimumHeight: 640

    property var appState: ({})
    property var devices: appState.devices || []
    property string section: "devices"
    property var openDevice: null
    property var running: null
    property string lastResult: ""
    property bool onboarding: false
    property bool onboardingChecked: false

    function refresh() {
        const s = core.api(["state"])
        if (s.error) { lastResult = s.error; return }
        appState = s
        if (!onboardingChecked) { onboardingChecked = true; onboarding = !s.onboarding_done }
        if (openDevice) openDevice = devices.find(d => d.udid === openDevice.udid) || null
        else if (devices.length === 1 && ["", "overview", "messages", "appdata", "tools", "settings"].indexOf(startPage) >= 0) openDevice = devices[0]
    }
    function run(title, args) { core.job(title, args) }

    Connections {
        target: core
        function onJobStarted(title) { root.running = { title: title, progress: -1, line: "" } }
        function onJobProgress(title, p, line) { root.running = { title: title, progress: p, line: line } }
        function onJobDone(title, ok, message) { root.running = null; root.lastResult = (ok ? "✔ " : "✖ ") + title + ": " + message; root.refresh() }
    }

    Component.onCompleted: {
        if (["discover", "backups", "automation", "headless"].indexOf(startPage) >= 0) section = startPage
        refresh()
    }

    globalDrawer: Kirigami.GlobalDrawer {
        modal: false
        collapsible: true
        width: Kirigami.Units.gridUnit * 15
        isMenu: false
        actions: [
            Kirigami.Action { text: "Entdecken"; icon.name: "flag"; checked: section === "discover" && !openDevice; onTriggered: { openDevice = null; section = "discover" } },
            Kirigami.Action { text: "Geräte (" + devices.length + ")"; icon.name: "smartphone"; checked: section === "devices" && !openDevice; onTriggered: { openDevice = null; section = "devices" } },
            Kirigami.Action { text: "Datensicherungen (" + (appState.backups || []).length + ")"; icon.name: "backup"; checked: section === "backups" && !openDevice; onTriggered: { openDevice = null; section = "backups" } },
            Kirigami.Action { separator: true; text: "Automatik" },
            Kirigami.Action { text: "Regeln & Zeitplan"; icon.name: "configure"; checked: section === "automation" && !openDevice; onTriggered: { openDevice = null; section = "automation" } },
            Kirigami.Action { text: "Headless & Docker"; icon.name: "server-database"; checked: section === "headless" && !openDevice; onTriggered: { openDevice = null; section = "headless" } }
        ]
    }

    pageStack.initialPage: Kirigami.Page {
        id: page
        title: openDevice ? openDevice.name : ({ discover: "Entdecken", devices: "Geräte", backups: "Datensicherungen", automation: "Regeln & Zeitplan", headless: "Headless & Docker" })[section]
        padding: 0
        actions: [
            Kirigami.Action { text: "Jetzt sichern"; icon.name: "document-save"; enabled: !!openDevice || devices.length > 0; onTriggered: run("Backup", ["backup", (openDevice || devices[0]).udid]) },
            Kirigami.Action { text: "Aktualisieren"; icon.name: "view-refresh"; onTriggered: refresh() },
            Kirigami.Action { text: "Schließen"; icon.name: "go-previous"; visible: !!openDevice; onTriggered: openDevice = null }
        ]

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: onboarding ? onboardingComp : openDevice ? deviceComp : (section === "automation" ? automationComp : (section === "headless" ? headlessComp : (section === "discover" ? discoverComp : gridComp)))
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                visible: !onboarding && (((appState.tools_missing || []).length > 0) || appState.usb_service === false || (appState.devices !== undefined && devices.length === 0))
                type: (appState.tools_missing || []).length > 0 ? Kirigami.MessageType.Warning : Kirigami.MessageType.Information
                text: (appState.tools_missing || []).length > 0
                      ? "Die Gerätewerkzeuge fehlen. Das Paket bringt sie mit (Flatpak/AUR); sonst libimobiledevice, usbmuxd und ideviceinstaller installieren."
                      : (appState.usb_service === false ? "Der USB-Dienst usbmuxd läuft nicht – bitte über die Einrichtung prüfen."
                         : "Kein Gerät verbunden. iPhone per USB anschließen, entsperren und „Vertrauen“ tippen.")
                actions: [ Kirigami.Action { text: "Einrichtung öffnen"; onTriggered: { root.onboarding = true; core.api(["reset-onboarding"]) } } ]
                showCloseButton: true
            }

            Controls.ToolBar {
                Layout.fillWidth: true
                visible: !!running || lastResult !== ""
                RowLayout {
                    anchors.fill: parent
                    Controls.BusyIndicator { visible: !!running; implicitHeight: Kirigami.Units.iconSizes.small; implicitWidth: implicitHeight }
                    Controls.Label { text: running ? running.title : lastResult; elide: Text.ElideRight; Layout.fillWidth: !running }
                    Controls.ProgressBar { visible: !!running && running.progress >= 0; value: running ? running.progress : 0; Layout.preferredWidth: 220 }
                    Controls.Label { visible: !!running; text: running ? running.line : ""; opacity: 0.7; elide: Text.ElideRight; Layout.fillWidth: true }
                }
            }
        }
    }

    Component { id: deviceComp; DevicePage { device: openDevice } }
    Component { id: automationComp; AutomationPage {} }
    Component { id: onboardingComp; OnboardingPage {} }
    Component { id: headlessComp; HeadlessPage {} }

    Component {
        id: gridComp
        Controls.ScrollView {
            id: gridView
            contentWidth: availableWidth
            GridLayout {
                width: gridView.availableWidth
                columns: Math.max(1, Math.floor(width / 280))
                columnSpacing: Kirigami.Units.largeSpacing * 2
                rowSpacing: Kirigami.Units.largeSpacing * 2
                anchors.margins: Kirigami.Units.gridUnit * 2
                Repeater {
                    model: section === "backups" ? (appState.backups || []) : devices
                    delegate: Controls.AbstractButton {
                        Layout.preferredWidth: 260
                        Layout.preferredHeight: 360
                        onClicked: { if (section !== "backups") openDevice = modelData; else core.openPath(modelData.dir) }
                        contentItem: ColumnLayout {
                            spacing: Kirigami.Units.smallSpacing
                            PhoneArt { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: Kirigami.Units.gridUnit; dashed: section === "backups" }
                            Controls.Label { visible: section === "backups"; Layout.alignment: Qt.AlignHCenter; text: "Datensicherung - " + (modelData.last_backup || "").slice(0, 10); opacity: 0.6 }
                            Kirigami.Heading { Layout.alignment: Qt.AlignHCenter; level: 3; text: modelData.name || modelData.device_name }
                            Controls.Label { visible: section !== "backups"; Layout.alignment: Qt.AlignHCenter; text: (modelData.model || "") + " - iOS " + modelData.ios; opacity: 0.6 }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: discoverComp
        Controls.ScrollView {
            id: discoverView
            contentWidth: availableWidth
            ColumnLayout {
                width: discoverView.availableWidth - Kirigami.Units.gridUnit * 2
                x: Kirigami.Units.gridUnit
                spacing: Kirigami.Units.largeSpacing
                Repeater {
                    model: [
                        { h: "SCHNELLE AKTIONEN", t: "Backup", d: "Neues Backup erstellen – danach werden App-Daten versioniert.", i: "document-save" },
                        { h: "", t: "App-Daten laufend sichern", d: "Einzelne oder alle Apps nach jedem Backup als neue Version ablegen.", i: "view-history" },
                        { h: "MEDIEN UND KOMMUNIKATION", t: "Fotos", d: "Fotos und Videos durchstöbern und exportieren.", i: "folder-pictures" },
                        { h: "", t: "Nachrichten", d: "Nachrichten durchstöbern und als CSV exportieren.", i: "mail-message" },
                        { h: "", t: "Kontakte", d: "Adressbuch als vCard exportieren.", i: "contact-new" },
                        { h: "ANDERE DATEN", t: "Regeln & Zeitplan", d: "Tägliche Backups im WLAN und Weiterverarbeitung.", i: "configure" },
                        { h: "", t: "Headless & Docker", d: "Unbeaufsichtigt auf Server, NAS oder Raspberry Pi sichern.", i: "server-database" }
                    ]
                    delegate: ColumnLayout {
                        Layout.fillWidth: true
                        Controls.Label { visible: modelData.h !== ""; text: modelData.h; opacity: 0.6; Layout.topMargin: Kirigami.Units.largeSpacing }
                        Kirigami.AbstractCard {
                            Layout.fillWidth: true
                            contentItem: RowLayout {
                                Kirigami.Icon { source: modelData.i; implicitWidth: Kirigami.Units.iconSizes.medium; implicitHeight: implicitWidth }
                                ColumnLayout {
                                    Kirigami.Heading { level: 4; text: modelData.t }
                                    Controls.Label { text: modelData.d; opacity: 0.7 }
                                }
                            }
                            onClicked: {
                                if (modelData.t.indexOf("Regeln") === 0) section = "automation"
                                else if (modelData.t.indexOf("Headless") === 0) section = "headless"
                                else if (devices.length > 0) openDevice = devices[0]
                            }
                        }
                    }
                }
            }
        }
    }
}

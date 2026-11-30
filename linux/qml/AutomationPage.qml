// Regeln & Zeitplan (gilt für Oberfläche und Headless-Dienst).
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Controls.ScrollView {
    id: auto
    property var cfg: core.api(["config"])
    property var kinds: core.api(["rule-kinds"])
    function save() { core.api(["set-config"], JSON.stringify(cfg)); cfg = core.api(["config"]) }

    ColumnLayout {
        width: auto.width - Kirigami.Units.gridUnit * 2
        x: Kirigami.Units.gridUnit
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Heading { text: "Zeitplan"; level: 2; Layout.topMargin: Kirigami.Units.gridUnit }
        Kirigami.FormLayout {
            Layout.fillWidth: true
            Controls.SpinBox { Kirigami.FormData.label: "Sichern alle (Stunden):"; from: 1; to: 720; value: auto.cfg.schedule.interval_hours; onValueModified: { auto.cfg.schedule.interval_hours = value; auto.save() } }
            Controls.SpinBox { Kirigami.FormData.label: "Zeitfenster ab (Uhr):"; from: 0; to: 23; value: auto.cfg.schedule.window_start; onValueModified: { auto.cfg.schedule.window_start = value; auto.save() } }
            Controls.SpinBox { Kirigami.FormData.label: "bis (Uhr, gleich = ganztägig):"; from: 0; to: 23; value: auto.cfg.schedule.window_end; onValueModified: { auto.cfg.schedule.window_end = value; auto.save() } }
            Controls.CheckBox { Kirigami.FormData.label: "Auslöser:"; text: "Nur im WLAN (USB nicht automatisch)"; checked: auto.cfg.schedule.wifi_only; onToggled: { auto.cfg.schedule.wifi_only = checked; auto.save() } }
            Controls.CheckBox { text: "Nur während das Gerät lädt"; checked: auto.cfg.schedule.require_charging; onToggled: { auto.cfg.schedule.require_charging = checked; auto.save() } }
        }

        RowLayout {
            Kirigami.Heading { text: "Regeln nach jedem Backup"; level: 2; Layout.fillWidth: true }
            Controls.ComboBox { id: kind; model: (auto.kinds || []).map(k => k.label) }
            Controls.Button {
                text: "Regel hinzufügen"
                icon.name: "list-add"
                onClicked: {
                    const k = auto.kinds[kind.currentIndex]
                    auto.cfg.rules.push({ name: k.label, enabled: true, devices: [], action: k.action })
                    auto.save()
                }
            }
        }
        Repeater {
            model: auto.cfg.rules || []
            delegate: Kirigami.Card {
                Layout.fillWidth: true
                contentItem: ColumnLayout {
                    RowLayout {
                        Controls.CheckBox { checked: modelData.enabled; onToggled: { auto.cfg.rules[index].enabled = checked; auto.save() } }
                        Controls.TextField { text: modelData.name; Layout.preferredWidth: 280; onEditingFinished: { auto.cfg.rules[index].name = text; auto.save() } }
                        Controls.Label { text: modelData.action.type; opacity: 0.6; Layout.fillWidth: true }
                        Controls.ToolButton { icon.name: "edit-delete"; onClicked: { auto.cfg.rules.splice(index, 1); auto.save() } }
                    }
                    RowLayout {
                        visible: modelData.action.dest !== undefined
                        Controls.Label { text: "Ziel:" }
                        Controls.TextField { Layout.fillWidth: true; text: modelData.action.dest || ""; onEditingFinished: { auto.cfg.rules[index].action.dest = text; auto.save() } }
                        Controls.Button { text: "…"; onClicked: { const d = core.chooseFolder("Zielordner"); if (d) { auto.cfg.rules[index].action.dest = d; auto.save() } } }
                    }
                    RowLayout {
                        visible: modelData.action.command !== undefined
                        Controls.Label { text: "Befehl:" }
                        Controls.TextField { Layout.fillWidth: true; font.family: "monospace"; text: modelData.action.command || ""; onEditingFinished: { auto.cfg.rules[index].action.command = text; auto.save() } }
                    }
                }
            }
        }
        Item { Layout.preferredHeight: Kirigami.Units.gridUnit * 3 }
    }
}

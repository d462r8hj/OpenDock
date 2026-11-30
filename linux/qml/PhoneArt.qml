// Schematische Gerätedarstellung (eigene Grafik).
import QtQuick

Item {
    property bool dashed: false
    implicitWidth: 110
    implicitHeight: 224
    Rectangle {
        anchors.fill: parent
        radius: 22
        color: "#1f1f22"
        border.color: dashed ? "transparent" : "#777"
        Rectangle {
            anchors.fill: parent
            anchors.margins: 5
            radius: 18
            clip: true
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#5a8cd9" }
                GradientStop { position: 0.45; color: "#f29f52" }
                GradientStop { position: 0.6; color: "#3a3338" }
                GradientStop { position: 1.0; color: "#8c7247" }
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; y: 26; text: "9:41"; color: "white"; font.pixelSize: 26 }
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 34; height: 9; radius: 5; color: "black" }
        }
    }
    Rectangle {
        visible: dashed
        anchors.fill: parent
        anchors.margins: -6
        radius: 24
        color: "transparent"
        border.color: "#8a96a8"
        border.width: 1.5
    }
}

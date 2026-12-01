// Runder Platzhalter mit Initialen (Kirigami.Avatar gibt es in KF6 nicht mehr).
import QtQuick
import org.kde.kirigami as Kirigami

Rectangle {
    id: avatar
    property string name: ""
    implicitWidth: Kirigami.Units.iconSizes.medium
    implicitHeight: implicitWidth
    radius: width / 2
    color: Kirigami.Theme.highlightColor
    Text {
        anchors.centerIn: parent
        text: avatar.name.split(" ").filter(w => w).slice(0, 2).map(w => w.charAt(0).toUpperCase()).join("")
        color: Kirigami.Theme.highlightedTextColor
        font.pixelSize: avatar.height * 0.4
    }
}

import QtQuick
import QtQuick.Layouts
import GerritPilot

// Borderless white rounded card with optional small caption header for Inset Grouped UIs.
ColumnLayout {
    id: root
    property string title: ""
    property int cardRadius: 12
    default property alias content: container.data

    Layout.fillWidth: true
    spacing: 0

    Text {
        visible: root.title.length > 0
        text: root.title
        color: Theme.tertiaryText
        font.pixelSize: Theme.fontCaption
        Layout.leftMargin: 10
        Layout.bottomMargin: 6
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: container.implicitHeight
        radius: root.cardRadius
        color: Theme.surface
        clip: true

        ColumnLayout {
            id: container
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 0
        }
    }
}

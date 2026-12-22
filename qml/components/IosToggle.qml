import QtQuick
import GerritPilot

// iOS-style capsule toggle switch for Inset Grouped settings rows.
Item {
    id: root
    property bool checked: false
    property color activeColor: Theme.accent
    signal toggled(bool value)

    implicitWidth: 42
    implicitHeight: 24
    opacity: enabled ? 1 : 0.45

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? root.activeColor : Theme.fillSecondary
        Behavior on color { ColorAnimation { duration: Theme.animationFast } }

        Rectangle {
            width: 20
            height: 20
            radius: 10
            y: 2
            x: root.checked ? parent.width - width - 2 : 2
            color: Theme.surface
            Behavior on x { NumberAnimation { duration: Theme.animationFast; easing.type: Easing.OutCubic } }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled(!root.checked)
    }
}

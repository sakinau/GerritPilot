import QtQuick
import QtQuick.Layouts
import GerritPilot

// Standard Inset Grouped row: title + optional subtitle/mono subtitle, right accessory slot,
// and optional whole-row click interaction with chevron indicator.
Rectangle {
    id: root
    property string title: ""
    property string subtitle: ""
    property bool monoSubtitle: false
    property color titleColor: Theme.text
    property int titlePixelSize: Theme.fontSecondary
    property int titleWeight: Font.Normal
    property bool clickable: false
    property bool showChevron: false
    property int rowHeight: subtitle.length > 0 ? 52 : 44
    default property alias trailing: trailingContainer.data

    signal clicked()

    Layout.fillWidth: true
    implicitHeight: rowHeight
    color: root.clickable && rowMouse.containsMouse && root.enabled ? Theme.hoverFill : "transparent"
    opacity: root.enabled ? 1 : 0.5

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 12
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                text: root.title
                color: root.titleColor
                font.pixelSize: root.titlePixelSize
                font.weight: root.titleWeight
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                visible: root.subtitle.length > 0
                text: root.subtitle
                color: Theme.tertiaryText
                font.family: root.monoSubtitle ? Theme.monoFontFamily : Qt.application.font.family
                font.pixelSize: 10
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        RowLayout {
            id: trailingContainer
            spacing: 8
        }

        Icon {
            visible: root.showChevron
            name: "chevron-right"
            size: 14
            color: Theme.quaternaryText
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        visible: root.clickable
        enabled: root.clickable && root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}

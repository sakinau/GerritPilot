import QtQuick
import QtQuick.Layouts
import GerritPilot

// 1px inset hairline divider matching iOS/macOS grouped list rows.
Rectangle {
    Layout.fillWidth: true
    Layout.leftMargin: 14
    implicitHeight: 1
    color: Theme.separatorSoft
}

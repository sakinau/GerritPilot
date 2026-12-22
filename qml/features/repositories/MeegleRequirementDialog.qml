import QtQuick
import QtQuick.Controls.Basic
import GerritPilot
import "../../components"

// Thin dialog wrapper around MeegleRequirementPage for standalone use and tests.
AppDialog {
    id: root
    objectName: "meegleRequirementDialog"
    title: ""
    header: Item { implicitHeight: 0 }
    preferredWidth: 480
    padding: 0
    topPadding: 0
    bottomPadding: 0
    leftPadding: 0
    rightPadding: 0
    spacing: 0
    standardButtons: Dialog.NoButton
    closePolicy: service && service.busy ? Popup.NoAutoClose : Popup.CloseOnEscape

    background: Rectangle {
        radius: Theme.radiusXLarge
        color: Theme.surfaceGrouped
        border.width: 1
        border.color: Theme.separatorSoft
    }

    property var service: null
    property var aiService: null
    property string initialIssues: ""
    property string repositoryPath: ""
    property string workspacePath: ""
    property bool canAutoFill: false
    property bool returnToAi: false
    property alias defaultsLocation: page.defaultsLocation
    signal requirementCreated(string id)

    onOpened: page.prepareOpen()
    onClosed: page.finishClose()

    contentItem: Item {
        implicitWidth: 480
        implicitHeight: 580

        MeegleRequirementPage {
            id: page
            anchors.fill: parent
            service: root.service
            aiService: root.aiService
            initialIssues: root.initialIssues
            repositoryPath: root.repositoryPath
            workspacePath: root.workspacePath
            canAutoFill: root.canAutoFill
            active: root.opened
            showBackButton: true
            onBackRequested: root.close()
            onRequirementCreated: id => {
                root.requirementCreated(id)
                root.close()
            }
        }
    }
}

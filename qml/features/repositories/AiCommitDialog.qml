import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import GerritPilot
import "../../components"
import "CommitIssues.js" as CommitIssues

AppDialog {
    id: root
    objectName: "aiCommitDialog"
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
    closePolicy: generating || (requirementService && requirementService.busy) ? Popup.NoAutoClose : Popup.CloseOnEscape

    background: Rectangle {
        radius: Theme.radiusXLarge
        color: Theme.surfaceGrouped
        border.width: 1
        border.color: Theme.separatorSoft
    }

    property var workspace
    property var requirementService: typeof meegleRequirement !== "undefined" ? meegleRequirement : null
    property string existingMessage: ""
    property bool hasStagedFiles: false
    signal candidateAccepted(string message)
    signal generationFailed(string message)

    readonly property var typeKeys: [
        "fix", "feat", "chg", "refactor", "docs", "style", "test", "chore", "add", "del", "merge"
    ]
    readonly property var typeLabels: [
        "fix · 修复问题",
        "feat · 新增功能",
        "chg · 变更优化",
        "refactor · 代码重构",
        "docs · 文档修改",
        "style · 格式规范",
        "test · 测试用例",
        "chore · 杂项构建",
        "add · 新增模块/文件",
        "del · 删除废弃文件",
        "merge · 分支合并"
    ]

    property bool generating: false
    property string errorText: ""
    property bool requirementStepActive: false
    property string reqRepositoryPath: ""
    property string reqWorkspacePath: ""

    property int scopeIndex: 0
    property int typeIndex: 0
    property bool previousFix: true
    property string issueText: ""
    property string secondaryIssueText: ""
    property string purposeText: ""
    property bool manualCompile: false
    property string compileNote: ""
    property bool issueValidationTouched: false

    readonly property string commitType: typeKeys[typeIndex] || "fix"
    readonly property string issueTypePrefix: commitType === "fix" ? "m-" : "r-"
    readonly property string issuesError: workspace && workspace.commitAi
        ? workspace.commitAi.issueValidationError(commitType, issueText, secondaryIssueText) : ""

    function switchCommitType(newIndex) {
        if (newIndex < 0 || newIndex >= typeKeys.length) return
        const isFix = newIndex === 0
        typeIndex = newIndex
        if (isFix !== previousFix) {
            const oldPrimary = issueText
            issueText = secondaryIssueText
            secondaryIssueText = oldPrimary
        }
        previousFix = isFix
    }

    function pushRequirementPage() {
        reqRepositoryPath = root.workspace ? root.workspace.selectedPath : ""
        reqWorkspacePath = root.workspace ? root.workspace.workspacePath : ""
        requirementStepActive = true
        aiStack.push(requirementPageComponent)
    }

    Connections {
        target: root.workspace
        ignoreUnknownSignals: true
        function onSelectedRepositoryChanged() {
            root.generating = false
            root.requirementStepActive = false
            root.close()
        }
        function onOperationError(error) {
            if (root.opened && root.workspace && error.type === "ai"
                && error.workspacePath === root.workspace.workspacePath
                && error.repositoryPath === root.workspace.selectedPath
                && error.generation === root.workspace.operationGeneration) {
                root.generating = false
                root.errorText = error.message
            }
        }
    }
    Connections {
        target: root.workspace && root.workspace.commitAi ? root.workspace.commitAi : null
        function onCandidateReady(candidate) {
            root.generating = false
            root.close()
            if (candidate && candidate.length > 0)
                root.candidateAccepted(candidate)
        }
        function onErrorOccurred(error) {
            root.generating = false
            root.errorText = error
            root.generationFailed(error)
        }
    }

    onAboutToShow: {
        errorText = ""
        issueValidationTouched = false
        requirementStepActive = false
        if (aiStack.depth > 1)
            aiStack.pop(null)
        const header = existingMessage.trim().split("\n")[0].match(/^([mr]-[0-9]{10}(?:[,;，；]\s*[mr]-[0-9]{10})*)\s+([a-z]+)\([^)]*\):/i)
        if (header && typeKeys.indexOf(header[2].toLowerCase()) >= 0) {
            const idx = typeKeys.indexOf(header[2].toLowerCase())
            typeIndex = idx
            previousFix = idx === 0
            issueText = header[1]
            const footer = existingMessage.match(root.issueTypePrefix === "m-"
                ? /^关联需求单:[ \t]*([^\r\n]+)$/m : /^关联问题单:[ \t]*([^\r\n]+)$/m)
            secondaryIssueText = footer ? footer[1] : ""
        }
        scopeIndex = root.hasStagedFiles ? 0 : 1
        manualCompile = false
        compileNote = ""
    }

    onClosed: {
        requirementStepActive = false
    }

    contentItem: Item {
        implicitWidth: 480
        implicitHeight: aiStack.depth > 1 ? 580 : 492

        StackView {
            id: aiStack
            anchors.fill: parent
            clip: true
            initialItem: aiMainPageComponent

            pushEnter: Transition {
                PropertyAnimation { property: "x"; from: aiStack.width; to: 0; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
            }
            pushExit: Transition {
                PropertyAnimation { property: "x"; from: 0; to: -aiStack.width * 0.28; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                PropertyAnimation { property: "opacity"; from: 1; to: 0.7; duration: Theme.animationNormal }
            }
            popEnter: Transition {
                PropertyAnimation { property: "x"; from: -aiStack.width * 0.28; to: 0; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                PropertyAnimation { property: "opacity"; from: 0.7; to: 1; duration: Theme.animationNormal }
            }
            popExit: Transition {
                PropertyAnimation { property: "x"; from: 0; to: aiStack.width; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
            }
        }
    }

    Component {
        id: aiMainPageComponent
        ColumnLayout {
            spacing: 0

            // Header bar
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 18
                Layout.rightMargin: 12
                Layout.topMargin: 14
                Layout.bottomMargin: 10
                Text {
                    text: "AI 生成提交说明"
                    color: Theme.text
                    font.pixelSize: Theme.fontHeading
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                IconButton {
                    iconName: "x"
                    toolTip: "关闭"
                    enabled: !root.generating
                    onClicked: root.close()
                }
            }

            ScrollView {
                id: aiScroll
                objectName: "aiCommitScroll"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical: RightScrollBar { }

                ColumnLayout {
                    width: aiScroll.availableWidth
                    spacing: 12

                    // Group 1: Scope & Commit Type (compact dual picker)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        InsetGroup {
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16

                            InsetRow {
                                title: "改动范围"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppComboBox {
                                    id: aiScopeCombo
                                    objectName: "aiScopeCombo"
                                    Layout.preferredWidth: 200
                                    implicitHeight: 28
                                    model: ["仅暂存区", "整个当前仓库"]
                                    currentIndex: root.scopeIndex
                                    enabled: !root.generating
                                    background: Rectangle {
                                        radius: 6
                                        color: aiScopeCombo.hovered || aiScopeCombo.popup.visible ? Theme.hoverFill : "transparent"
                                    }
                                    contentItem: Text {
                                        text: aiScopeCombo.displayText
                                        font.pixelSize: Theme.fontSecondary
                                        color: Theme.secondaryText
                                        horizontalAlignment: Text.AlignRight
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    onActivated: index => root.scopeIndex = index
                                }
                            }

                            InsetSeparator {}

                            InsetRow {
                                title: "提交类型"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppComboBox {
                                    id: aiTypeCombo
                                    objectName: "aiTypeCombo"
                                    Layout.preferredWidth: 200
                                    implicitHeight: 28
                                    model: root.typeLabels
                                    currentIndex: root.typeIndex
                                    enabled: !root.generating
                                    background: Rectangle {
                                        radius: 6
                                        color: aiTypeCombo.hovered || aiTypeCombo.popup.visible ? Theme.hoverFill : "transparent"
                                    }
                                    contentItem: Text {
                                        text: aiTypeCombo.displayText
                                        font.pixelSize: Theme.fontSecondary
                                        color: Theme.secondaryText
                                        horizontalAlignment: Text.AlignRight
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    onActivated: index => root.switchCommitType(index)
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            text: root.scopeIndex === 0
                                ? "仅依据已暂存的文件生成说明。"
                                : "包含已暂存、未暂存及未跟踪文本文件；提交前请核对暂存区。"
                            color: Theme.tertiaryText
                            font.pixelSize: Theme.fontCaption
                            wrapMode: Text.Wrap
                        }
                    }

                    // Group 2: Issue links & commit purpose
                    InsetGroup {
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16

                        // Primary issue
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 14
                                Layout.rightMargin: 12
                                Layout.topMargin: 10
                                spacing: 6
                                Text {
                                    text: "主关联单号"
                                    color: root.issueValidationTouched && root.issuesError.length > 0 ? Theme.redText : Theme.text
                                    font.pixelSize: Theme.fontSecondary
                                    font.weight: Font.Medium
                                }
                                Rectangle {
                                    implicitWidth: prefixLabel.implicitWidth + 10
                                    implicitHeight: 16
                                    radius: 4
                                    color: Theme.accentSoft
                                    Text {
                                        id: prefixLabel
                                        anchors.centerIn: parent
                                        text: root.issueTypePrefix
                                        color: Theme.accent
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    visible: root.issueText.trim().length > 0 && root.issuesError.length === 0
                                    text: CommitIssues.formatMultipleIssues(root.issueText.trim(), root.issueTypePrefix)
                                    color: Theme.accent
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: 10
                                    elide: Text.ElideLeft
                                    Layout.maximumWidth: 190
                                }
                            }
                            AppTextField {
                                id: aiIssueField
                                objectName: "aiIssueField"
                                Layout.fillWidth: true
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8
                                Layout.bottomMargin: 6
                                implicitHeight: 30
                                maximumLength: 1000
                                enabled: !root.generating
                                text: root.issueText
                                font.pixelSize: Theme.fontSecondary
                                placeholderText: root.issueTypePrefix === "m-"
                                    ? "输入 10 位问题单号，自动补 m-（多个逗号分隔）"
                                    : "输入 10 位需求单号，自动补 r-（多个逗号分隔）"
                                background: null
                                onTextEdited: root.issueText = text
                                onEditingFinished: root.issueValidationTouched = true
                            }
                        }

                        InsetSeparator {}

                        // Secondary issue + inline Feishu entry
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 14
                                Layout.rightMargin: 10
                                Layout.topMargin: 10
                                spacing: 6
                                Text {
                                    text: root.issueTypePrefix === "m-" ? "关联需求单" : "伴随问题单"
                                    color: Theme.text
                                    font.pixelSize: Theme.fontSecondary
                                    font.weight: Font.Medium
                                }
                                Rectangle {
                                    implicitWidth: secPrefixLabel.implicitWidth + 10
                                    implicitHeight: 16
                                    radius: 4
                                    color: Theme.fillQuaternary
                                    Text {
                                        id: secPrefixLabel
                                        anchors.centerIn: parent
                                        text: root.issueTypePrefix === "m-" ? "r-" : "m-"
                                        color: Theme.secondaryText
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    objectName: "createRequirementButton"
                                    implicitWidth: createReqRow.implicitWidth + 10
                                    implicitHeight: 22
                                    radius: 6
                                    color: createReqMouse.containsMouse && createReqMouse.enabled ? Theme.accentSoft : "transparent"
                                    opacity: createReqMouse.enabled ? 1 : 0.45
                                    RowLayout {
                                        id: createReqRow
                                        anchors.centerIn: parent
                                        spacing: 2
                                        Text {
                                            text: "+ 新建飞书单"
                                            color: Theme.accent
                                            font.pixelSize: Theme.fontCaption
                                            font.weight: Font.Medium
                                        }
                                        Icon {
                                            name: "chevron-right"
                                            size: 12
                                            color: Theme.accent
                                        }
                                    }
                                    MouseArea {
                                        id: createReqMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !root.generating && root.requirementService && !root.requirementService.busy
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: root.pushRequirementPage()
                                    }
                                }
                            }
                            AppTextField {
                                id: aiSecondaryIssueField
                                objectName: "aiSecondaryIssueField"
                                Layout.fillWidth: true
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8
                                Layout.bottomMargin: 6
                                implicitHeight: 30
                                maximumLength: 1000
                                enabled: !root.generating
                                text: root.secondaryIssueText
                                font.pixelSize: Theme.fontSecondary
                                placeholderText: root.issueTypePrefix === "m-"
                                    ? "修复提交必填：输入 10 位需求单号，自动补 r-"
                                    : "可选：输入 10 位问题单号，自动补 m-"
                                background: null
                                onTextEdited: root.secondaryIssueText = text
                                onEditingFinished: root.issueValidationTouched = true
                            }
                        }

                        InsetSeparator {}

                        // Commit purpose
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                text: "改动目的"
                                color: Theme.text
                                font.pixelSize: Theme.fontSecondary
                                font.weight: Font.Medium
                                Layout.leftMargin: 14
                                Layout.topMargin: 10
                            }
                            AppTextField {
                                id: aiPurposeField
                                objectName: "aiCommitPurpose"
                                Layout.fillWidth: true
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8
                                Layout.bottomMargin: 6
                                implicitHeight: 30
                                maximumLength: 300
                                enabled: !root.generating
                                text: root.purposeText
                                font.pixelSize: Theme.fontSecondary
                                placeholderText: "可选：如按需求更新提示文案，不是修复显示异常"
                                background: null
                                onTextEdited: root.purposeText = text
                            }
                        }
                    }

                    // Validation error shown ONLY after blur or submit attempt
                    Text {
                        visible: root.issueValidationTouched && root.issuesError.length > 0
                        Layout.fillWidth: true
                        Layout.leftMargin: 24
                        Layout.rightMargin: 24
                        text: root.issuesError
                        color: Theme.red
                        font.pixelSize: Theme.fontCaption
                        wrapMode: Text.Wrap
                    }

                    // Group 3: Compile verification toggle
                    InsetGroup {
                        Layout.leftMargin: 16
                        Layout.rightMargin: 16

                        InsetRow {
                            title: "人工已验证编译通过"
                            subtitle: root.manualCompile ? "将输出编译通过说明" : "未开启时输出 - Not run"
                            rowHeight: 50
                            IosToggle {
                                id: aiManualCompileCheck
                                objectName: "aiManualCompileCheck"
                                checked: root.manualCompile
                                enabled: !root.generating
                                onToggled: value => root.manualCompile = value
                            }
                        }

                        InsetSeparator { visible: root.manualCompile }

                        AppTextField {
                            id: aiCompileNoteField
                            objectName: "aiCompileNoteField"
                            visible: root.manualCompile
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            Layout.topMargin: 2
                            Layout.bottomMargin: 6
                            implicitHeight: 30
                            enabled: !root.generating
                            text: root.compileNote
                            font.pixelSize: Theme.fontSecondary
                            placeholderText: "编译目标或平台（留空默认：本地已验证编译通过）"
                            background: null
                            onTextEdited: root.compileNote = text
                        }
                    }

                    // Restrained tertiary footer hint + busy/error state
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 24
                        Layout.rightMargin: 24
                        text: "改动片段将发送给已配置的 AI 接口，请留意敏感文件。"
                        color: Theme.tertiaryText
                        font.pixelSize: Theme.fontCaption
                        wrapMode: Text.Wrap
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 24
                        Layout.rightMargin: 24
                        Layout.bottomMargin: 8
                        spacing: 8
                        visible: root.generating || root.errorText.length > 0
                        Spinner {
                            objectName: "aiCommitBusyIndicator"
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            visible: root.generating
                            running: visible
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.errorText || (root.generating ? "正在读取改动并生成说明…" : "")
                            wrapMode: Text.Wrap
                            color: root.errorText ? Theme.red : Theme.tertiaryText
                            font.pixelSize: Theme.fontCaption
                        }
                    }
                }
            }

            // Fixed footer bar (transparent so dialog rounded corners and border stay intact)
            Item {
                Layout.fillWidth: true
                implicitHeight: 54

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 1
                    anchors.rightMargin: 1
                    height: 1
                    color: Theme.separatorSoft
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 8
                    Item { Layout.fillWidth: true }
                    PrimaryButton {
                        text: root.generating ? "取消生成" : "关闭"
                        kind: "gray"
                        onClicked: {
                            if (root.generating && root.workspace) {
                                if (root.workspace.commitAi && root.workspace.commitAi.busy)
                                    root.workspace.commitAi.cancel()
                                else if (root.workspace.busy && typeof root.workspace.stop === "function")
                                    root.workspace.stop()
                            }
                            root.generating = false
                            root.close()
                        }
                    }
                    PrimaryButton {
                        objectName: "aiGenerateButton"
                        text: "生成说明"
                        kind: "filled"
                        enabled: !root.generating && root.workspace && !root.workspace.busy
                                 && !(root.workspace.commitAi && root.workspace.commitAi.busy)
                        onClicked: {
                            if (root.issuesError.length > 0) {
                                root.issueValidationTouched = true
                                return
                            }
                            root.errorText = ""
                            root.generating = true
                            var typeKey = root.commitType
                            var issueVal = root.issueText.trim()
                            if (issueVal.length > 0)
                                issueVal = CommitIssues.formatMultipleIssues(issueVal, root.issueTypePrefix)
                            var secPrefix = (root.issueTypePrefix === "m-" ? "r-" : "m-")
                            var secVal = root.secondaryIssueText.trim()
                            if (secVal.length > 0)
                                secVal = CommitIssues.formatMultipleIssues(secVal, secPrefix)
                            root.workspace.generateCommitMessage(root.existingMessage, root.scopeIndex,
                                                                 typeKey,
                                                                 issueVal,
                                                                 root.manualCompile,
                                                                 root.compileNote.trim(),
                                                                 root.purposeText.trim(),
                                                                 secVal)
                        }
                    }
                }
            }
        }
    }

    Component {
        id: requirementPageComponent
        MeegleRequirementPage {
            id: reqPage
            service: root.requirementService
            aiService: root.workspace ? root.workspace.commitAi : null
            initialIssues: root.issueTypePrefix === "m-" ? root.issueText : ""
            repositoryPath: root.reqRepositoryPath
            workspacePath: root.reqWorkspacePath
            canAutoFill: root.requirementStepActive && root.workspace
                         && root.workspace.selectedPath === root.reqRepositoryPath
                         && root.workspace.workspacePath === root.reqWorkspacePath
            active: root.opened && root.requirementStepActive
            showBackButton: true

            Component.onCompleted: reqPage.prepareOpen()

            onBackRequested: {
                reqPage.finishClose()
                root.requirementStepActive = false
                aiStack.pop()
            }

            onRequirementCreated: id => {
                if (reqPage.canAutoFill) {
                    if (root.issueTypePrefix === "m-")
                        root.secondaryIssueText = id
                    else
                        root.issueText = id
                }
                reqPage.finishClose()
                root.requirementStepActive = false
                aiStack.pop()
            }
        }
    }
}

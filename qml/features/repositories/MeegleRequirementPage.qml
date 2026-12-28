import QtQuick
import QtQuick.Controls.Basic
import QtCore
import QtQuick.Layouts
import GerritPilot
import "../../components"

// Inset Grouped page for creating a Feishu (Meegle) requirement.
// Used both as the pushed second page inside AiCommitDialog's StackView
// and inside the standalone MeegleRequirementDialog wrapper.
ColumnLayout {
    id: root
    objectName: "meegleRequirementPage"
    spacing: 0

    property var service: null
    property var aiService: null
    property string initialIssues: ""
    property string repositoryPath: ""
    property string workspacePath: ""
    property bool canAutoFill: false
    property bool active: false
    property bool showBackButton: true
    property string errorText: ""
    property bool createdSuccessfully: false
    property bool validationTouched: false
    // One saved configuration per repository; request text is deliberately transient.
    property url defaultsLocation: ""
    property string defaultsKey: ""
    property bool restoringDefaults: false

    readonly property bool drafting: aiService ? aiService.requirementBusy : false
    readonly property bool connected: !!service && service.authenticated && service.dependenciesReady && !service.busy
    readonly property bool busy: !!(service && service.busy)
    readonly property int missingCount: [spaceField.text, projectField.text, nameField.text, descriptionField.text,
        templateField.currentText, kindField.currentText,
        problemField.currentText, sourceField.currentText, categoryField.currentText,
        priorityField.currentText, abcField.currentText].filter(value => !value.trim()).length

    signal backRequested()
    signal requirementCreated(string id)
    Component.onDestruction: finishClose()

    Settings {
        id: savedDefaults
        category: "MeegleRequirementDefaults"
        location: root.defaultsLocation
    }
    Timer {
        id: saveTimer
        interval: 400
        onTriggered: root.saveDefaults()
    }
    function scheduleSave() {
        if (!restoringDefaults && active) saveTimer.restart()
    }
    function saveDefaults() {
        if (restoringDefaults || !defaultsKey) return
        savedDefaults.setValue(defaultsKey, JSON.stringify({
            space: spaceField.text, project: projectField.text,
            proposer: proposerField.text, assignee: assigneeField.text,
            template: templateField.currentText, kind: kindField.currentText,
            problemType: problemField.currentText, source: sourceField.currentText,
            category: categoryField.currentText, priority: priorityField.currentText,
            abcPriority: abcField.currentText
        }))
        savedDefaults.sync()
    }
    function restoreChoice(control, value, fallback) {
        const index = control.model.indexOf(value)
        control.currentIndex = index >= 0 ? index : fallback
    }
    function restoreDefaults() {
        restoringDefaults = true
        defaultsKey = encodeURIComponent(JSON.stringify([workspacePath, repositoryPath]))
        let values = {}
        try { values = JSON.parse(savedDefaults.value(defaultsKey, "{}")) || {} } catch (e) {}
        spaceField.text = typeof values.space === "string" ? values.space : "研发中心"
        projectField.text = typeof values.project === "string" ? values.project : ""
        proposerField.text = typeof values.proposer === "string" ? values.proposer : ""
        assigneeField.text = typeof values.assignee === "string" ? values.assignee : ""
        restoreChoice(templateField, values.template, 0)
        restoreChoice(kindField, values.kind, 0)
        restoreChoice(problemField, values.problemType, 0)
        restoreChoice(sourceField, values.source, 0)
        restoreChoice(categoryField, values.category, 0)
        restoreChoice(priorityField, values.priority, -1)
        restoreChoice(abcField, values.abcPriority, 1)
        restoringDefaults = false
    }
    function prepareOpen() {
        errorText = ""
        createdSuccessfully = false
        validationTouched = false
        restoreDefaults()
        intentField.text = ""
        nameField.text = ""
        descriptionField.text = ""
        issuesField.text = initialIssues
        formScroll.contentItem.contentY = 0
        if (service) service.checkConnection()
    }
    function finishClose() {
        saveTimer.stop()
        saveDefaults()
        if (aiService) aiService.cancelRequirementDraft()
    }
    function fieldMissingColor(isEmpty) {
        return validationTouched && isEmpty ? Theme.redText : Theme.text
    }

    Connections {
        target: root.service
        ignoreUnknownSignals: true
        function onAuthorizationRequired() {
            if (root.active && !Qt.openUrlExternally(root.service.authorizationUrl))
                root.errorText = "未能打开浏览器，请复制下方授权链接到浏览器完成连接。"
        }
        function onCreated(id, url) {
            if (!root.active) return
            root.createdSuccessfully = true
            if (!root.canAutoFill) {
                root.errorText = "需求单已创建：" + id + "\n" + url + "\n当前仓库已变化，请手动填写单号。"
                return
            }
            root.requirementCreated(id)
        }
        function onFailed(message) {
            if (root.active) {
                root.errorText = message
                formScroll.contentItem.contentY = 0
            }
        }
    }

    Connections {
        target: root.aiService
        ignoreUnknownSignals: true
        function onRequirementDraftReady(draft) {
            if (!root.active) return
            nameField.text = draft.name
            descriptionField.text = draft.description
        }
        function onRequirementDraftFailed(message) {
            if (root.active) {
                root.errorText = message
                formScroll.contentItem.contentY = 0
            }
        }
    }

    // Navigation bar
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 10
        Layout.rightMargin: 14
        Layout.topMargin: 12
        Layout.bottomMargin: 8

        Rectangle {
            visible: root.showBackButton
            implicitWidth: backRow.implicitWidth + 10
            implicitHeight: 28
            radius: 6
            color: backMouse.containsMouse && backMouse.enabled ? Theme.hoverFill : "transparent"
            opacity: backMouse.enabled ? 1 : 0.45
            RowLayout {
                id: backRow
                anchors.centerIn: parent
                spacing: 2
                Icon { name: "chevron-left"; size: 16; color: Theme.accent }
                Text { text: "返回"; color: Theme.accent; font.pixelSize: Theme.fontSecondary; font.weight: Font.Medium }
            }
            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !root.busy
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.backRequested()
            }
        }

        Item { visible: !root.showBackButton; Layout.preferredWidth: 44 }

        Text {
            Layout.fillWidth: true
            text: "创建飞书需求单"
            horizontalAlignment: Text.AlignHCenter
            color: Theme.text
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
        }

        Item { Layout.preferredWidth: 44 }
    }

    // Scrollable form body (nav bar & footer stay fixed)
    ScrollView {
        id: formScroll
        objectName: "requirementFormScroll"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical: RightScrollBar { }

        ColumnLayout {
            width: formScroll.availableWidth
            spacing: 12

            // 1. Single-row Feishu connection status card
            InsetGroup {
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 2

                InsetRow {
                    rowHeight: 46
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: root.connected ? Theme.green
                                : (root.service && root.service.busy ? Theme.orange : Theme.tertiaryText)
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.connected
                                ? "飞书项目 · 已连接"
                                : (root.service ? (root.service.busy ? "正在检查授权…" : (root.service.authenticated ? "依赖未就绪" : "飞书项目 · 未连接")) : "建单服务不可用")
                            color: Theme.text
                            font.pixelSize: Theme.fontSecondary
                            elide: Text.ElideRight
                        }
                    }

                    PrimaryButton {
                        visible: !root.connected && (!root.service || !root.service.busy)
                        text: root.service && root.service.authenticated ? "重新检查" : "连接"
                        kind: "plain"
                        compact: true
                        enabled: root.service && !root.service.busy && !root.drafting
                        onClicked: {
                            if (root.service.authenticated) root.service.checkConnection()
                            else root.service.login()
                        }
                    }
                    PrimaryButton {
                        visible: root.service && root.service.busy && !root.service.authenticated
                        text: "取消"
                        kind: "plain"
                        compact: true
                        onClicked: root.service.cancelLogin()
                    }
                    PrimaryButton {
                        visible: root.connected
                        text: "重新检查"
                        kind: "plain"
                        compact: true
                        enabled: !root.drafting
                        onClicked: root.service.checkConnection()
                    }
                }
            }

            // Optional authorization URL fallback when browser cannot open automatically
            InsetGroup {
                visible: root.service && !!root.service.authorizationUrl
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                TextArea {
                    Layout.fillWidth: true
                    text: visible ? root.service.authorizationUrl + "\n授权码：" + root.service.authorizationCode : ""
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    color: Theme.accent
                    font.pixelSize: Theme.fontCaption
                    background: null
                    padding: 12
                }
            }

            // Error message only after failure
            Text {
                visible: root.errorText.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 24
                Layout.rightMargin: 24
                text: root.errorText
                color: Theme.red
                font.pixelSize: Theme.fontCaption
                wrapMode: Text.Wrap
            }

            // 2. AI quick draft card
            InsetGroup {
                Layout.leftMargin: 16
                Layout.rightMargin: 16

                InsetRow {
                    title: "AI 快速起草"
                    titlePixelSize: Theme.fontSecondary
                    titleWeight: Font.Medium
                    rowHeight: 40
                    Rectangle {
                        implicitWidth: draftLabel.implicitWidth + 18
                        implicitHeight: 24
                        radius: 12
                        color: draftMouse.enabled
                            ? (draftMouse.containsMouse ? Theme.accent : Theme.accentSoft)
                            : Theme.fillQuaternary
                        Text {
                            id: draftLabel
                            anchors.centerIn: parent
                            text: root.drafting ? "整理中…" : "AI 整理草稿"
                            color: draftMouse.enabled
                                ? (draftMouse.containsMouse ? Theme.textOnAccent : Theme.accent)
                                : Theme.tertiaryText
                            font.pixelSize: Theme.fontCaption
                            font.weight: Font.Medium
                        }
                        MouseArea {
                            id: draftMouse
                            objectName: "requirementDraftButton"
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: root.aiService && !root.drafting && intentField.text.trim().length > 0
                                     && root.service && !root.service.busy && !root.createdSuccessfully
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                root.errorText = ""
                                root.aiService.generateRequirementDraft(intentField.text)
                            }
                        }
                    }
                }

                InsetSeparator {}

                TextArea {
                    id: intentField
                    objectName: "requirementIntent"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    placeholderText: "简述需求背景与预期，例如：修复 T13T 提示文案异常"
                    placeholderTextColor: Theme.placeholder
                    selectionColor: Theme.accentSoft
                    selectedTextColor: Theme.text
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    color: Theme.text
                    font.pixelSize: Theme.fontSecondary
                    background: null
                    leftPadding: 14
                    rightPadding: 14
                    topPadding: 8
                    bottomPadding: 8
                    enabled: !root.drafting && (!root.service || !root.service.busy)
                }
            }

            // 3. Requirement form card (Inset Grouped, neutral colors until interaction/submit)
            InsetGroup {
                title: "需求信息"
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                enabled: root.service && !root.service.busy && !root.drafting && !root.createdSuccessfully

                InsetRow {
                    title: "飞书空间 *"
                    titleColor: root.fieldMissingColor(!spaceField.text.trim())
                    rowHeight: 42
                    AppTextField {
                        id: spaceField
                        objectName: "spaceField"
                        Layout.preferredWidth: 260
                        implicitHeight: 28
                        font.pixelSize: Theme.fontSecondary
                        horizontalAlignment: Text.AlignRight
                        text: "研发中心"
                        background: Rectangle { radius: 6; color: spaceField.activeFocus ? Theme.surfaceGrouped : "transparent" }
                        onTextEdited: root.scheduleSave()
                    }
                }

                InsetSeparator {}

                InsetRow {
                    title: "关联项目名称 *"
                    titleColor: root.fieldMissingColor(!projectField.text.trim())
                    rowHeight: 42
                    AppTextField {
                        id: projectField
                        objectName: "projectField"
                        Layout.preferredWidth: 260
                        implicitHeight: 28
                        font.pixelSize: Theme.fontSecondary
                        horizontalAlignment: Text.AlignRight
                        placeholderText: "项目全称或唯一简称"
                        background: Rectangle { radius: 6; color: projectField.activeFocus ? Theme.surfaceGrouped : "transparent" }
                        onTextEdited: root.scheduleSave()
                    }
                }

                InsetSeparator {}

                InsetRow {
                    title: "需求名称 *"
                    titleColor: root.fieldMissingColor(!nameField.text.trim())
                    rowHeight: 42
                    AppTextField {
                        id: nameField
                        objectName: "requirementName"
                        Layout.preferredWidth: 260
                        implicitHeight: 28
                        font.pixelSize: Theme.fontSecondary
                        horizontalAlignment: Text.AlignRight
                        placeholderText: "简述需求"
                        background: Rectangle { radius: 6; color: nameField.activeFocus ? Theme.surfaceGrouped : "transparent" }
                    }
                }

                InsetSeparator {}

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: "需求描述 *"
                        color: root.fieldMissingColor(!descriptionField.text.trim())
                        font.pixelSize: Theme.fontSecondary
                        Layout.leftMargin: 14
                        Layout.topMargin: 8
                    }
                    ScrollView {
                        id: descriptionScroll
                        objectName: "requirementDescriptionScroll"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 88
                        Layout.minimumHeight: 88
                        Layout.maximumHeight: 88
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        ScrollBar.vertical.policy: ScrollBar.AsNeeded
                        background: null
                        TextArea {
                            id: descriptionField
                            objectName: "requirementDescription"
                            placeholderTextColor: Theme.placeholder
                            selectionColor: Theme.accentSoft
                            selectedTextColor: Theme.text
                            selectByMouse: true
                            background: null
                            placeholderText: "说明要做什么、解决什么问题即可"
                            wrapMode: TextEdit.Wrap
                            color: Theme.text
                            font.pixelSize: Theme.fontSecondary
                            leftPadding: 14
                            rightPadding: 14
                            topPadding: 4
                            bottomPadding: 8
                        }
                    }
                }
            }

            // 4. People & issues group
            InsetGroup {
                title: "人员与关联"
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                enabled: root.service && !root.service.busy && !root.drafting && !root.createdSuccessfully

                InsetRow {
                    title: "提出人"
                    rowHeight: 42
                    AppTextField {
                        id: proposerField
                        objectName: "proposerField"
                        Layout.preferredWidth: 260
                        implicitHeight: 28
                        font.pixelSize: Theme.fontSecondary
                        horizontalAlignment: Text.AlignRight
                        placeholderText: "留空使用当前用户"
                        background: Rectangle { radius: 6; color: proposerField.activeFocus ? Theme.surfaceGrouped : "transparent" }
                        onTextEdited: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "经办人"
                    rowHeight: 42
                    AppTextField {
                        id: assigneeField
                        objectName: "assigneeField"
                        Layout.preferredWidth: 260
                        implicitHeight: 28
                        font.pixelSize: Theme.fontSecondary
                        horizontalAlignment: Text.AlignRight
                        placeholderText: "留空使用当前用户"
                        background: Rectangle { radius: 6; color: assigneeField.activeFocus ? Theme.surfaceGrouped : "transparent" }
                        onTextEdited: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "关联问题单"
                    rowHeight: 42
                    AppTextField {
                        id: issuesField
                        objectName: "requirementIssues"
                        Layout.preferredWidth: 260
                        implicitHeight: 28
                        font.pixelSize: Theme.fontSecondary
                        horizontalAlignment: Text.AlignRight
                        placeholderText: "可选，m- 加 10 位单号"
                        background: Rectangle { radius: 6; color: issuesField.activeFocus ? Theme.surfaceGrouped : "transparent" }
                    }
                }
            }

            // 5. Classification & priority group
            InsetGroup {
                title: "分类与优先级 *"
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 12
                enabled: root.service && !root.service.busy && !root.drafting && !root.createdSuccessfully

                InsetRow {
                    title: "需求模板"
                    rowHeight: 42
                    AppComboBox {
                        id: templateField
                        objectName: "templateField"
                        Layout.preferredWidth: 180
                        implicitHeight: 28
                        model: ["停车", "通用", "行车", "magicwheel"]
                        background: Rectangle { radius: 6; color: templateField.hovered || templateField.popup.visible ? Theme.hoverFill : "transparent" }
                        contentItem: Text { text: templateField.displayText; font.pixelSize: Theme.fontSecondary; color: Theme.secondaryText; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                        onActivated: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "项目类型"
                    rowHeight: 42
                    AppComboBox {
                        id: kindField
                        objectName: "kindField"
                        Layout.preferredWidth: 180
                        implicitHeight: 28
                        model: ["泊车3.0", "泊车2.x", "端到端", "行车感知3.0", "行泊一体"]
                        background: Rectangle { radius: 6; color: kindField.hovered || kindField.popup.visible ? Theme.hoverFill : "transparent" }
                        contentItem: Text { text: kindField.displayText; font.pixelSize: Theme.fontSecondary; color: Theme.secondaryText; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                        onActivated: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "问题类型"
                    rowHeight: 42
                    AppComboBox {
                        id: problemField
                        objectName: "problemField"
                        Layout.preferredWidth: 180
                        implicitHeight: 28
                        model: ["Functional", "Non-Functional", "Customer", "System", "Info"]
                        background: Rectangle { radius: 6; color: problemField.hovered || problemField.popup.visible ? Theme.hoverFill : "transparent" }
                        contentItem: Text { text: problemField.displayText; font.pixelSize: Theme.fontSecondary; color: Theme.secondaryText; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                        onActivated: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "需求来源"
                    rowHeight: 42
                    AppComboBox {
                        id: sourceField
                        objectName: "sourceField"
                        Layout.preferredWidth: 180
                        implicitHeight: 28
                        model: ["内部优化", "用户反馈", "对标需求"]
                        background: Rectangle { radius: 6; color: sourceField.hovered || sourceField.popup.visible ? Theme.hoverFill : "transparent" }
                        contentItem: Text { text: sourceField.displayText; font.pixelSize: Theme.fontSecondary; color: Theme.secondaryText; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                        onActivated: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "需求分类"
                    rowHeight: 42
                    AppComboBox {
                        id: categoryField
                        objectName: "categoryField"
                        Layout.preferredWidth: 180
                        implicitHeight: 28
                        model: ["技术", "产品"]
                        background: Rectangle { radius: 6; color: categoryField.hovered || categoryField.popup.visible ? Theme.hoverFill : "transparent" }
                        contentItem: Text { text: categoryField.displayText; font.pixelSize: Theme.fontSecondary; color: Theme.secondaryText; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                        onActivated: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "MagicWheel 优先级 *"
                    titleColor: root.fieldMissingColor(priorityField.currentIndex < 0)
                    rowHeight: 42
                    AppComboBox {
                        id: priorityField
                        objectName: "priorityField"
                        Layout.preferredWidth: 180
                        implicitHeight: 28
                        model: ["P0", "P1", "P2"]
                        currentIndex: -1
                        displayText: currentIndex < 0 ? "选择优先级" : currentText
                        background: Rectangle { radius: 6; color: priorityField.hovered || priorityField.popup.visible ? Theme.hoverFill : "transparent" }
                        contentItem: Text { text: priorityField.displayText; font.pixelSize: Theme.fontSecondary; color: priorityField.currentIndex < 0 ? Theme.tertiaryText : Theme.secondaryText; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                        onActivated: root.scheduleSave()
                    }
                }
                InsetSeparator {}
                InsetRow {
                    title: "ABC 优先级 *"
                    rowHeight: 42
                    AppComboBox {
                        id: abcField
                        objectName: "abcField"
                        Layout.preferredWidth: 180
                        implicitHeight: 28
                        model: ["A", "B", "C", "D"]
                        currentIndex: 1
                        background: Rectangle { radius: 6; color: abcField.hovered || abcField.popup.visible ? Theme.hoverFill : "transparent" }
                        contentItem: Text { text: abcField.displayText; font.pixelSize: Theme.fontSecondary; color: Theme.secondaryText; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                        onActivated: root.scheduleSave()
                    }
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
            anchors.leftMargin: 18
            anchors.rightMargin: 16
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.missingCount > 0 ? ("还差 " + root.missingCount + " 项必填") : ""
                color: Theme.tertiaryText
                font.pixelSize: Theme.fontCaption
            }

            PrimaryButton {
                objectName: "requirementCreateButton"
                text: root.service && root.service.busy
                    ? (root.service.authenticated ? "正在创建…" : "正在连接…") : "创建并回填"
                kind: "filled"
                enabled: root.service && root.service.authenticated && root.service.dependenciesReady
                         && !root.service.busy && !root.drafting && !root.createdSuccessfully
                onClicked: {
                    if (root.missingCount > 0) {
                        root.validationTouched = true
                        root.errorText = "请先补全标红的必填项。"
                        formScroll.contentItem.contentY = 0
                        return
                    }
                    root.errorText = ""
                    root.saveDefaults()
                    root.service.create({
                        space: spaceField.text, project: projectField.text, name: nameField.text,
                        description: descriptionField.text,
                        proposer: proposerField.text, assignee: assigneeField.text,
                        issues: issuesField.text, template: templateField.currentText,
                        kind: kindField.currentText, problemType: problemField.currentText,
                        source: sourceField.currentText, category: categoryField.currentText,
                        priority: priorityField.currentText, abcPriority: abcField.currentText
                    })
                }
            }
        }
    }
}

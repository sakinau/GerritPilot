import QtQuick
import QtQuick.Controls.Basic
import QtCore
import QtQuick.Layouts
import GerritPilot
import "../../components"

AppDialog {
    id: root
    objectName: "meegleRequirementDialog"
    title: "创建飞书需求单"
    preferredWidth: 560
    standardButtons: Dialog.NoButton
    property var service: null
    property var aiService: null
    readonly property bool drafting: aiService ? aiService.requirementBusy : false
    closePolicy: service && service.busy ? Popup.NoAutoClose : Popup.CloseOnEscape
    property string initialIssues: ""
    property string repositoryPath: ""
    property string workspacePath: ""
    property bool canAutoFill: false
    property string errorText: ""
    property bool createdSuccessfully: false
    // One saved configuration per repository; request text is deliberately transient.
    property url defaultsLocation: ""
    property string defaultsKey: ""
    property bool restoringDefaults: false
    signal requirementCreated(string id)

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
        if (!restoringDefaults && opened) saveTimer.restart()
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

    property bool returnToAi: false
    readonly property bool connected: !!service && service.authenticated && service.dependenciesReady && !service.busy
    readonly property int missingCount: [spaceField.text, projectField.text, nameField.text, descriptionField.text,
        templateField.currentText, kindField.currentText,
        problemField.currentText, sourceField.currentText, categoryField.currentText,
        priorityField.currentText, abcField.currentText].filter(value => !value.trim()).length

    onClosed: {
        saveTimer.stop()
        saveDefaults()
        if (aiService) aiService.cancelRequirementDraft()
    }
    onOpened: {
        errorText = ""
        createdSuccessfully = false
        restoreDefaults()
        intentField.text = ""
        nameField.text = ""
        descriptionField.text = ""
        issuesField.text = initialIssues
        formScroll.contentItem.contentY = 0
        if (service) service.checkConnection()
    }
    Connections {
        target: root.service
        ignoreUnknownSignals: true
        function onAuthorizationRequired() {
            if (root.opened && !Qt.openUrlExternally(root.service.authorizationUrl))
                root.errorText = "未能打开浏览器，请复制下方授权链接到浏览器完成连接。"
        }
        function onCreated(id, url) {
            if (!root.opened) return
            root.createdSuccessfully = true
            if (!root.canAutoFill) {
                root.errorText = "需求单已创建：" + id + "\n" + url + "\n当前仓库已变化，请手动填写单号。"
                return
            }
            root.requirementCreated(id)
            root.close()
        }
        function onFailed(message) {
            if (root.opened) {
                root.errorText = message
                formScroll.contentItem.contentY = 0
            }
        }
    }

    Connections {
        target: root.aiService
        ignoreUnknownSignals: true
        function onRequirementDraftReady(draft) {
            if (!root.opened) return
            nameField.text = draft.name
            descriptionField.text = draft.description
        }
        function onRequirementDraftFailed(message) {
            if (root.opened) {
                root.errorText = message
                formScroll.contentItem.contentY = 0
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: 10
        Text {
            text: "先连接飞书项目，再整理需求。AI 草稿可编辑；确认项目、人员和分类后创建，成功后回填单号。"
            color: Theme.secondaryText
            font.pixelSize: Theme.fontSecondary
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        ScrollView {
            id: formScroll
            objectName: "requirementFormScroll"
            Layout.fillWidth: true
            Layout.preferredHeight: 480
            Layout.fillHeight: true
            Layout.minimumHeight: 60
            clip: true
            // Keep a permanent gutter: the scrollbar must never cover fields or arrows.
            contentWidth: availableWidth - 16
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: ScrollBar {
                objectName: "requirementFormScrollBar"
                parent: formScroll
                x: formScroll.width - width
                y: 0
                height: formScroll.height
                policy: ScrollBar.AlwaysOn
                width: 10
            }
            ColumnLayout {
                width: formScroll.contentWidth
                spacing: 8
                Text {
                    visible: !root.connected
                    text: root.service ? root.service.connectionMessage : "建单服务不可用"
                    color: Theme.secondaryText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                TextArea {
                    visible: root.service && !!root.service.authorizationUrl
                    text: visible ? root.service.authorizationUrl + "\n授权码：" + root.service.authorizationCode : ""
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    color: Theme.accent
                    font.pixelSize: Theme.fontCaption
                    Layout.fillWidth: true
                }
                Text {
                    visible: root.errorText.length > 0
                    text: root.errorText
                    color: Theme.red
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    Label {
                        visible: root.connected
                        text: "已连接 ·"
                        height: Theme.controlHeight
                        verticalAlignment: Text.AlignVCenter
                    }
                    PrimaryButton {
                        visible: !root.service || !root.service.authenticated
                        text: "连接飞书项目"
                        kind: "tinted"
                        enabled: root.service && !root.service.busy && !root.drafting
                        onClicked: root.service.login()
                    }
                    PrimaryButton {
                        text: "重新检查"
                        kind: "plain"
                        enabled: root.service && !root.service.busy && !root.drafting
                        onClicked: root.service.checkConnection()
                    }
                    PrimaryButton {
                        text: "取消连接"
                        kind: "plain"
                        visible: root.service && root.service.busy && !root.service.authenticated
                        onClicked: root.service.cancelLogin()
                    }
                }
                Label { text: "需求背景与预期（用于 AI 草稿）" }
                TextArea {
                    id: intentField
                    placeholderTextColor: Theme.placeholder
                    selectionColor: Theme.accentSoft
                    selectedTextColor: Theme.text
                    selectByMouse: true
                    background: Rectangle {
                        radius: Theme.controlRadius
                        color: Theme.surface
                        border.width: intentField.activeFocus ? 2 : 1
                        border.color: intentField.activeFocus ? Theme.focusRing : Theme.separator
                    }
                    objectName: "requirementIntent"
                    placeholderText: "简单说说要做什么，例如：修复 T13T 问题"
                    wrapMode: TextEdit.Wrap
                    color: Theme.text
                    font.pixelSize: Theme.fontSecondary
                    Layout.fillWidth: true
                    Layout.preferredHeight: 100
                    enabled: !root.drafting && (!root.service || !root.service.busy)
                }
                Text {
                    text: "这段内容将发送给已配置的 AI 模型。生成草稿会替换下方名称和描述，请检查后再创建。"
                    color: Theme.secondaryText
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                PrimaryButton {
                    objectName: "requirementDraftButton"
                    text: root.drafting ? "正在整理草稿…" : "AI 整理需求草稿"
                    kind: "tinted"
                    enabled: root.aiService && !root.drafting && intentField.text.trim().length > 0
                             && root.service && !root.service.busy && !root.createdSuccessfully
                    onClicked: {
                        root.errorText = ""
                        root.aiService.generateRequirementDraft(intentField.text)
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    enabled: root.service && !root.service.busy && !root.drafting && !root.createdSuccessfully
                    Label { text: "飞书空间 *"; color: spaceField.text.trim() ? Theme.text : Theme.redText }
                    AppTextField { id: spaceField; objectName: "spaceField"; onTextEdited: root.scheduleSave(); text: "研发中心"; Layout.fillWidth: true }
                    Label { text: "关联项目名称 *"; color: projectField.text.trim() ? Theme.text : Theme.redText }
                    AppTextField { id: projectField; objectName: "projectField"; onTextEdited: root.scheduleSave(); placeholderText: "项目全称或唯一简称"; Layout.fillWidth: true }
                    Label { text: "需求名称 *"; color: nameField.text.trim() ? Theme.text : Theme.redText }
                    AppTextField { id: nameField; objectName: "requirementName"; placeholderText: "简述需求"; Layout.fillWidth: true }
                    Label { text: "需求描述 *"; color: descriptionField.text.trim() ? Theme.text : Theme.redText }
                    ScrollView {
                        id: descriptionScroll
                        objectName: "requirementDescriptionScroll"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 140
                        Layout.minimumHeight: 140
                        Layout.maximumHeight: 140
                        contentWidth: availableWidth
                        clip: true
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        ScrollBar.vertical.policy: ScrollBar.AsNeeded
                        background: Rectangle {
                            radius: Theme.controlRadius
                            color: Theme.surface
                            border.width: descriptionField.activeFocus ? 2 : 1
                            border.color: !descriptionField.text.trim() ? Theme.red : descriptionField.activeFocus ? Theme.focusRing : Theme.separator
                        }
                        TextArea {
                            id: descriptionField
                            objectName: "requirementDescription"
                            placeholderTextColor: Theme.placeholder
                            selectionColor: Theme.accentSoft
                            selectedTextColor: Theme.text
                            selectByMouse: true
                            background: null
                            placeholderText: "简单说明要做什么、解决什么问题即可"
                            wrapMode: TextEdit.Wrap
                            color: Theme.text
                            font.pixelSize: Theme.fontSecondary
                            rightPadding: 16
                        }
                    }
                    Label { text: "提出人" }
                    AppTextField { id: proposerField; objectName: "proposerField"; onTextEdited: root.scheduleSave(); placeholderText: "留空使用当前登录用户"; Layout.fillWidth: true }
                    Label { text: "经办人" }
                    AppTextField { id: assigneeField; objectName: "assigneeField"; onTextEdited: root.scheduleSave(); placeholderText: "留空使用当前登录用户"; Layout.fillWidth: true }
                    Label { text: "关联问题单（可选）" }
                    AppTextField { id: issuesField; objectName: "requirementIssues"; placeholderText: "m- 加 10 位单号，多个用逗号分隔"; Layout.fillWidth: true }
                    Label { text: "需求模板 / 项目类型 *" }
                    GridLayout {
                        columns: width < 440 ? 1 : 2
                        Layout.fillWidth: true
                        AppComboBox { id: templateField; objectName: "templateField"; onActivated: root.scheduleSave(); Layout.fillWidth: true; model: ["停车", "通用", "行车", "magicwheel"] }
                        AppComboBox { id: kindField; objectName: "kindField"; onActivated: root.scheduleSave(); Layout.fillWidth: true; model: ["泊车3.0", "泊车2.x", "端到端", "行车感知3.0", "行泊一体"] }
                    }
                    Label { text: "问题类型 / 需求来源 / 需求分类 *" }
                    GridLayout {
                        columns: width < 440 ? 1 : 3
                        Layout.fillWidth: true
                        AppComboBox { id: problemField; objectName: "problemField"; onActivated: root.scheduleSave(); Layout.fillWidth: true; model: ["Functional", "Non-Functional", "Customer", "System", "Info"] }
                        AppComboBox { id: sourceField; objectName: "sourceField"; onActivated: root.scheduleSave(); Layout.fillWidth: true; model: ["内部优化", "用户反馈", "对标需求"] }
                        AppComboBox { id: categoryField; objectName: "categoryField"; onActivated: root.scheduleSave(); Layout.fillWidth: true; model: ["技术", "产品"] }
                    }
                    Label { text: "MagicWheel 优先级 / ABC 优先级 *"; color: priorityField.currentIndex < 0 ? Theme.redText : Theme.text }
                    RowLayout {
                        Layout.fillWidth: true
                        AppComboBox { id: priorityField; objectName: "priorityField"; onActivated: root.scheduleSave(); Layout.fillWidth: true; model: ["P0", "P1", "P2"]; currentIndex: -1; displayText: currentIndex < 0 ? "选择优先级" : currentText }
                        AppComboBox { id: abcField; objectName: "abcField"; onActivated: root.scheduleSave(); Layout.fillWidth: true; model: ["A", "B", "C", "D"]; currentIndex: 1 }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                visible: root.missingCount > 0
                text: "还有 " + root.missingCount + " 项必填"
                color: Theme.secondaryText
                wrapMode: Text.Wrap
            }
            Item { Layout.fillWidth: true; visible: root.missingCount === 0 }
            PrimaryButton { text: root.returnToAi ? "返回" : "取消"; kind: "gray"; enabled: !root.service || !root.service.busy; onClicked: root.close() }
            PrimaryButton {
                objectName: "requirementCreateButton"
                text: root.service && root.service.busy
                    ? (root.service.authenticated ? "正在创建…" : "正在连接…") : "确认创建"
                enabled: root.service && root.service.authenticated && root.service.dependenciesReady
                         && !root.service.busy && !root.drafting && !root.createdSuccessfully && root.missingCount === 0
                onClicked: {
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

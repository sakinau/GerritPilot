import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import GerritPilot
import "../../components"

Item {
    id: root

    property var workspace

    function openSync() { syncDialog.open() }
    function openUpstream() { upstreamDialog.open() }
    function commit(message, amend, stageAll) { root.workspace.commitActive(message, amend, stageAll) }
    function openPush() { pushDialog.open() }
    function openChangeDownload() { changeDialog.open() }

    AppDialog {
        id: syncDialog
        objectName: "syncDialog"
        preferredWidth: 460
        title: ""
        header: Item { implicitHeight: 0 }
        padding: 0
        topPadding: 0
        bottomPadding: 0
        leftPadding: 0
        rightPadding: 0
        spacing: 0
        standardButtons: Dialog.Cancel | Dialog.Ok

        background: Rectangle {
            radius: Theme.radiusXLarge
            color: Theme.surfaceGrouped
            border.width: 1
            border.color: Theme.separatorSoft
        }

        property int syncScope: 0
        property int syncMethod: 0 // 0: Git pull; 1: Repo sync from local Manifest
        property int repoPreset: 0 // 0: safe, 1: fast (-j4), 2: network-only
        property bool commandExpanded: false

        property bool skipSelfUpdate: true
        property bool noRepoVerify: true
        property bool noManifestUpdate: true
        property bool currentBranch: true
        property bool noTags: true
        property bool noCloneBundle: true
        property bool failFast: false
        property bool forceSync: false
        property int syncJobs: 1
        property int repoSyncMode: 0 // 0: normal, 1: detach, 2: network-only, 3: local-only

        readonly property bool skipUpdateAndVerify: skipSelfUpdate && noRepoVerify
        readonly property bool skipTagsAndBundle: noTags && noCloneBundle

        readonly property var repoSyncOptions: ({
            skipSelfUpdate: skipSelfUpdate,
            noRepoVerify: noRepoVerify,
            noManifestUpdate: noManifestUpdate,
            currentBranch: currentBranch,
            noTags: noTags,
            noCloneBundle: noCloneBundle,
            failFast: failFast,
            forceSync: forceSync,
            jobs: syncJobs,
            mode: repoSyncMode
        })

        readonly property int checkedCount: root.workspace ? (typeof root.workspace.selectedCount !== "undefined" ? root.workspace.selectedCount : (typeof root.workspace.checkedRepositoryCount === "function" ? root.workspace.checkedRepositoryCount() : 0)) : 0
        readonly property int totalCount: root.workspace ? (typeof root.workspace.repositoryCount !== "undefined" ? root.workspace.repositoryCount : (typeof root.workspace.totalRepositoryCount === "function" ? root.workspace.totalRepositoryCount() : 0)) : 0
        readonly property bool hasActiveRepo: root.workspace && root.workspace.selectedPath && root.workspace.selectedPath.length > 0
        property var footerButtonBox: null
        readonly property bool repoAvailable: root.workspace && root.workspace.isRepoWorkspace
        readonly property bool initializedOnly: repoAvailable && (totalCount === 0
            || (totalCount === 1 && root.workspace.selectedPath === ".repo/manifests"))

        function presetDefaults(preset) {
            if (preset === 1) {
                return { skipSelfUpdate: true, noRepoVerify: true, noManifestUpdate: true, currentBranch: true,
                    noTags: true, noCloneBundle: true, failFast: false, forceSync: false, jobs: 4, mode: 0 }
            }
            if (preset === 2) {
                return { skipSelfUpdate: true, noRepoVerify: true, noManifestUpdate: true, currentBranch: true,
                    noTags: true, noCloneBundle: true, failFast: false, forceSync: false, jobs: 4, mode: 2 }
            }
            return { skipSelfUpdate: true, noRepoVerify: true, noManifestUpdate: true, currentBranch: true,
                noTags: true, noCloneBundle: true, failFast: false, forceSync: false, jobs: 1, mode: 0 }
        }

        readonly property int modifiedCount: {
            const base = presetDefaults(repoPreset)
            let count = 0
            if (skipUpdateAndVerify !== (base.skipSelfUpdate && base.noRepoVerify)) count++
            if (noManifestUpdate !== base.noManifestUpdate) count++
            if (currentBranch !== base.currentBranch) count++
            if (skipTagsAndBundle !== (base.noTags && base.noCloneBundle)) count++
            if (failFast !== base.failFast) count++
            if (syncJobs !== base.jobs) count++
            if (repoSyncMode !== base.mode) count++
            if (forceSync) count++
            return count
        }

        readonly property string previewCommand: {
            if (!root.workspace) return "未选择任何仓库"
            if (syncMethod === 1 && typeof root.workspace.syncPreview === "function")
                return root.workspace.syncPreview(syncScope, 1, repoSyncOptions)
            const pullCommand = root.workspace.pullRebase ? "pull --rebase" : "pull --ff-only"
            if (syncScope === 0) {
                if (!hasActiveRepo) return "未选择任何仓库"
                const repoPath = root.workspace.selectedPath
                const repoName = root.workspace.selectedName || repoPath
                return "git -C " + repoPath + " " + pullCommand
                    + (repoName ? " (" + repoName + ")" : "")
            } else if (syncScope === 1) {
                if (checkedCount <= 0) return "未勾选任何仓库"
                return "git " + pullCommand + "（已勾选 " + checkedCount + " 个仓库）"
            } else if (syncScope === 2) {
                if (totalCount <= 0) return "无可用仓库"
                return "git " + pullCommand + "（全部 " + totalCount + " 个仓库）"
            }
            return "未选择任何仓库"
        }

        readonly property string strategySummary: {
            if (syncMethod === 0) {
                return root.workspace && root.workspace.pullRebase
                    ? "拉取上游分支并将本地提交变基到最新代码之后（保留 Change-Id）。"
                    : "仅执行快进（fast-forward）拉取，不创建合并提交。"
            }
            if (repoPreset === 1)
                return "启用 4 线程并发同步并跳过 repo 自更新与校验，适合内网大仓库。"
            if (repoPreset === 2)
                return "仅从远端拉取 Git 对象到 .repo，不更新工作区文件和本地改动。"
            return "单线程稳健同步，默认跳过 repo 自更新、验签与无关标签，降低失败率。"
        }

        readonly property var scopeOptions: {
            const currentLabel = hasActiveRepo
                ? ("当前仓库 (" + (root.workspace.selectedName || root.workspace.selectedPath) + ")")
                : "当前仓库（未选择）"
            const checkedLabel = "已勾选 (" + checkedCount + ")"
            const allLabel = syncMethod === 1
                ? "整个项目 (Manifest)"
                : "全部仓库 (" + totalCount + ")"
            return [currentLabel, checkedLabel, allLabel]
        }

        readonly property bool canSync: {
            if (!root.workspace || root.workspace.busy) return false
            if (syncMethod === 1 && !repoAvailable) return false
            if (syncScope === 0) return hasActiveRepo
            if (syncScope === 1) return checkedCount > 0
            if (syncScope === 2) return syncMethod === 1 ? repoAvailable : totalCount > 0
            return false
        }

        function loadRepoSyncOptions() {
            if (!root.workspace || typeof root.workspace.defaultRepoSyncOptions !== "function")
                return
            const opts = root.workspace.defaultRepoSyncOptions()
            skipSelfUpdate = opts.skipSelfUpdate !== undefined ? !!opts.skipSelfUpdate : true
            noRepoVerify = opts.noRepoVerify !== undefined ? !!opts.noRepoVerify : true
            noManifestUpdate = opts.noManifestUpdate !== undefined ? !!opts.noManifestUpdate : true
            currentBranch = opts.currentBranch !== undefined ? !!opts.currentBranch : true
            noTags = opts.noTags !== undefined ? !!opts.noTags : true
            noCloneBundle = opts.noCloneBundle !== undefined ? !!opts.noCloneBundle : true
            failFast = opts.failFast !== undefined ? !!opts.failFast : false
            forceSync = false // Always reset destructive option when opening dialog.
            syncJobs = opts.jobs ? Math.max(1, Math.min(16, opts.jobs)) : 1
            repoSyncMode = opts.mode !== undefined ? opts.mode : 0
            if (repoSyncMode === 2) repoPreset = 2
            else if (syncJobs === 4 && repoSyncMode === 0) repoPreset = 1
            else repoPreset = 0
        }

        function applyRepoPreset(preset) {
            repoPreset = preset
            const base = presetDefaults(preset)
            skipSelfUpdate = base.skipSelfUpdate
            noRepoVerify = base.noRepoVerify
            noManifestUpdate = base.noManifestUpdate
            currentBranch = base.currentBranch
            noTags = base.noTags
            noCloneBundle = base.noCloneBundle
            failFast = base.failFast
            forceSync = false
            syncJobs = base.jobs
            repoSyncMode = base.mode
        }

        function findButton(which) {
            if (footerButtonBox) {
                const btn = footerButtonBox.standardButton(which)
                if (btn) return btn
            }
            return syncDialog.standardButton(which)
        }

        function updateOkButton() {
            const okBtn = findButton(Dialog.Ok)
            if (okBtn) {
                okBtn.enabled = canSync
                okBtn.text = syncMethod === 1 ? "开始 Repo 同步" : "开始 Git 拉取"
            }
            const cancelBtn = findButton(Dialog.Cancel)
            if (cancelBtn) cancelBtn.text = "取消"
        }

        function ensureValidScope() {
            if (syncScope === 0 && !hasActiveRepo)
                syncScope = checkedCount > 0 ? 1 : 2
            else if (syncScope === 1 && checkedCount <= 0)
                syncScope = hasActiveRepo ? 0 : 2
        }

        onOpened: {
            loadRepoSyncOptions()
            commandExpanded = false
            if (syncStack.depth > 1)
                syncStack.pop(null)
            if (initializedOnly) {
                syncScope = 2
            } else if (checkedCount > 0) {
                syncScope = 1
            } else if (hasActiveRepo) {
                syncScope = 0
            } else {
                syncScope = 2
            }
            syncMethod = initializedOnly ? 1 : (hasActiveRepo || checkedCount > 0 ? 0 : (repoAvailable ? 1 : 0))
            updateOkButton()
        }

        onSyncScopeChanged: updateOkButton()
        onSyncMethodChanged: {
            ensureValidScope()
            updateOkButton()
        }
        onCanSyncChanged: updateOkButton()

        onAccepted: {
            if (canSync) {
                if (syncMethod === 1)
                    root.workspace.syncRepoSelection(syncScope, repoSyncOptions)
                else
                    root.workspace.syncSelection(syncScope)
            }
        }

        footer: Rectangle {
            color: Theme.surfaceGrouped
            radius: Theme.radiusXLarge
            implicitHeight: footerCol.implicitHeight

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Theme.radiusXLarge
                color: Theme.surfaceGrouped
            }
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.separatorSoft
            }

            ColumnLayout {
                id: footerCol
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    visible: syncDialog.commandExpanded
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.topMargin: 10
                    implicitHeight: Math.max(44, cmdRow.implicitHeight + 16)
                    radius: Theme.radiusMedium
                    color: Theme.surface

                    RowLayout {
                        id: cmdRow
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: syncDialog.previewCommand
                            color: syncDialog.canSync ? Theme.text : Theme.redText
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fontCaption
                            wrapMode: Text.WrapAnywhere
                            verticalAlignment: Text.AlignVCenter
                        }

                        PrimaryButton {
                            text: "复制"
                            kind: "plain"
                            compact: true
                            iconName: "copy"
                            enabled: syncDialog.previewCommand.length > 0
                            onClicked: {
                                if (root.workspace && typeof root.workspace.copyToClipboard === "function")
                                    root.workspace.copyToClipboard(syncDialog.previewCommand)
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 14
                    Layout.rightMargin: 16
                    Layout.topMargin: 10
                    Layout.bottomMargin: 12
                    spacing: 8

                    Rectangle {
                        implicitWidth: cmdToggleRow.implicitWidth + 16
                        implicitHeight: 28
                        radius: Theme.radiusSmall
                        color: syncDialog.commandExpanded ? Theme.accentSoft : (cmdToggleMouse.containsMouse ? Theme.hoverFill : "transparent")
                        RowLayout {
                            id: cmdToggleRow
                            anchors.centerIn: parent
                            spacing: 5
                            Icon {
                                name: "terminal"
                                size: 13
                                color: syncDialog.commandExpanded ? Theme.accent : Theme.secondaryText
                            }
                            Text {
                                text: "命令"
                                font.pixelSize: Theme.fontSecondary
                                font.weight: syncDialog.commandExpanded ? Font.Medium : Font.Normal
                                color: syncDialog.commandExpanded ? Theme.accent : Theme.secondaryText
                            }
                        }
                        MouseArea {
                            id: cmdToggleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: syncDialog.commandExpanded = !syncDialog.commandExpanded
                        }
                    }

                    Item { Layout.fillWidth: true }

                    DialogButtonBox {
                        id: syncButtonBox
                        standardButtons: syncDialog.standardButtons
                        alignment: Qt.AlignRight
                        buttonLayout: DialogButtonBox.MacLayout
                        spacing: 8
                        padding: 0
                        background: Item { }
                        onAccepted: syncDialog.accept()
                        onRejected: syncDialog.reject()
                        Component.onCompleted: {
                            syncDialog.footerButtonBox = syncButtonBox
                            syncDialog.updateOkButton()
                        }
                        delegate: PrimaryButton {
                            kind: DialogButtonBox.buttonRole === DialogButtonBox.AcceptRole
                                  || DialogButtonBox.buttonRole === DialogButtonBox.YesRole
                                ? "filled" : "gray"
                        }
                    }
                }
            }
        }

        contentItem: Item {
            implicitWidth: 460
            implicitHeight: syncDialog.syncMethod === 1 && syncStack.depth > 1 ? 430 : 286

            StackView {
                id: syncStack
                anchors.fill: parent
                clip: true
                initialItem: mainPage

                pushEnter: Transition {
                    PropertyAnimation { property: "x"; from: syncStack.width; to: 0; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                }
                pushExit: Transition {
                    PropertyAnimation { property: "x"; from: 0; to: -syncStack.width * 0.28; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                    PropertyAnimation { property: "opacity"; from: 1; to: 0.7; duration: Theme.animationNormal }
                }
                popEnter: Transition {
                    PropertyAnimation { property: "x"; from: -syncStack.width * 0.28; to: 0; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                    PropertyAnimation { property: "opacity"; from: 0.7; to: 1; duration: Theme.animationNormal }
                }
                popExit: Transition {
                    PropertyAnimation { property: "x"; from: 0; to: syncStack.width; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                }
            }
        }

        Component {
            id: mainPage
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
                        text: "拉取代码"
                        color: Theme.text
                        font.pixelSize: Theme.fontHeading
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    IconButton {
                        iconName: "x"
                        toolTip: "关闭"
                        onClicked: syncDialog.reject()
                    }
                }

                // Full-width segmented switcher
                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.bottomMargin: 16
                    implicitHeight: 32
                    radius: 8
                    color: Theme.fillTertiary

                    Rectangle {
                        id: modeThumb
                        width: (parent.width - 4) / 2
                        height: parent.height - 4
                        y: 2
                        x: syncDialog.syncMethod === 0 ? 2 : 2 + width
                        radius: 6
                        color: Theme.surface
                        border.width: 0.5
                        border.color: "#0F000000"
                        Behavior on x { NumberAnimation { duration: Theme.animationNormal; easing.type: Easing.OutCubic } }
                    }

                    Row {
                        anchors.fill: parent
                        anchors.margins: 2
                        Repeater {
                            model: ["Git 拉取上游", "Repo 按清单同步"]
                            delegate: Item {
                                required property int index
                                required property string modelData
                                readonly property bool itemEnabled: index === 0 || syncDialog.repoAvailable
                                width: parent.width / 2
                                height: parent.height
                                opacity: itemEnabled ? 1 : 0.45
                                Text {
                                    anchors.centerIn: parent
                                    text: parent.modelData
                                    color: syncDialog.syncMethod === index ? Theme.text : Theme.secondaryText
                                    font.pixelSize: Theme.fontSecondary
                                    font.weight: syncDialog.syncMethod === index ? Font.DemiBold : Font.Medium
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: parent.itemEnabled
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: syncDialog.syncMethod = index
                                }
                            }
                        }
                    }
                }

                // Single Inset Grouped card with 3 rows
                InsetGroup {
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16

                    InsetRow {
                        title: "同步范围"
                        titlePixelSize: Theme.fontBody
                        rowHeight: 46
                        AppComboBox {
                            id: scopePicker
                            Layout.preferredWidth: 230
                            implicitHeight: 28
                            model: syncDialog.scopeOptions
                            currentIndex: syncDialog.syncScope
                            background: Rectangle {
                                radius: 6
                                color: scopePicker.hovered || scopePicker.popup.visible ? Theme.hoverFill : "transparent"
                            }
                            contentItem: Text {
                                text: scopePicker.displayText
                                font.pixelSize: Theme.fontSecondary
                                color: Theme.secondaryText
                                horizontalAlignment: Text.AlignRight
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideMiddle
                            }
                            onActivated: index => syncDialog.syncScope = index
                        }
                    }

                    InsetSeparator {}

                    InsetRow {
                        title: "同步策略"
                        titlePixelSize: Theme.fontBody
                        rowHeight: 46
                        AppComboBox {
                            id: strategyPicker
                            Layout.preferredWidth: 230
                            implicitHeight: 28
                            model: syncDialog.syncMethod === 1
                                ? ["稳健同步 · 推荐", "并发同步 (-j4)", "仅拉取不检出"]
                                : ["仅快进 (ff-only)", "变基 · Gerrit 推荐"]
                            currentIndex: syncDialog.syncMethod === 1
                                ? syncDialog.repoPreset
                                : (root.workspace && root.workspace.pullRebase ? 1 : 0)
                            background: Rectangle {
                                radius: 6
                                color: strategyPicker.hovered || strategyPicker.popup.visible ? Theme.hoverFill : "transparent"
                            }
                            contentItem: Text {
                                text: strategyPicker.displayText
                                font.pixelSize: Theme.fontSecondary
                                color: Theme.secondaryText
                                horizontalAlignment: Text.AlignRight
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                            }
                            onActivated: index => {
                                if (syncDialog.syncMethod === 1) {
                                    syncDialog.applyRepoPreset(index)
                                } else if (root.workspace) {
                                    root.workspace.pullRebase = (index === 1)
                                }
                            }
                        }
                    }

                    InsetSeparator {}

                    InsetRow {
                        title: syncDialog.syncMethod === 1 ? "高级参数" : "拉取选项"
                        titlePixelSize: Theme.fontBody
                        rowHeight: 46
                        clickable: true
                        showChevron: true
                        onClicked: syncStack.push(optionsPage)

                        Text {
                            visible: syncDialog.syncMethod === 1 && syncDialog.modifiedCount === 0 && !syncDialog.forceSync
                            text: "默认配置"
                            color: Theme.tertiaryText
                            font.pixelSize: Theme.fontSecondary
                        }
                        Rectangle {
                            visible: syncDialog.syncMethod === 1 && syncDialog.modifiedCount > 0 && !syncDialog.forceSync
                            implicitWidth: modLabel.implicitWidth + 14
                            implicitHeight: 20
                            radius: 10
                            color: Theme.accentSoft
                            Text {
                                id: modLabel
                                anchors.centerIn: parent
                                text: "已修改 " + syncDialog.modifiedCount + " 项"
                                color: Theme.accent
                                font.pixelSize: Theme.fontCaption
                                font.weight: Font.Medium
                            }
                        }
                        Rectangle {
                            visible: syncDialog.syncMethod === 1 && syncDialog.forceSync
                            implicitWidth: forceLabel.implicitWidth + 14
                            implicitHeight: 20
                            radius: 10
                            color: Theme.redSoft
                            Text {
                                id: forceLabel
                                anchors.centerIn: parent
                                text: "已开启强制同步"
                                color: Theme.redText
                                font.pixelSize: Theme.fontCaption
                                font.weight: Font.Medium
                            }
                        }
                        Text {
                            visible: syncDialog.syncMethod === 0
                            text: root.workspace && root.workspace.pullRebase ? "变基 · 上游设置" : "快进 · 上游设置"
                            color: Theme.tertiaryText
                            font.pixelSize: Theme.fontSecondary
                        }
                    }
                }

                // Single-line caption directly under the card
                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    Layout.rightMargin: 24
                    Layout.topMargin: 8
                    text: syncDialog.strategySummary
                    color: Theme.tertiaryText
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                }

                Text {
                    visible: root.workspace && root.workspace.busy
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    Layout.rightMargin: 24
                    Layout.topMargin: 6
                    text: "当前正在执行任务（" + ((root.workspace && root.workspace.activeTask) ? root.workspace.activeTask : "处理中") + "），请等待完成后再拉取。"
                    color: Theme.orangeText
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                }

                Item { Layout.fillHeight: true }
            }
        }

        Component {
            id: optionsPage
            ColumnLayout {
                spacing: 0

                // Navigation bar
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 14
                    Layout.topMargin: 12
                    Layout.bottomMargin: 8

                    Rectangle {
                        implicitWidth: backRow.implicitWidth + 10
                        implicitHeight: 28
                        radius: 6
                        color: backMouse.containsMouse ? Theme.hoverFill : "transparent"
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
                            cursorShape: Qt.PointingHandCursor
                            onClicked: syncStack.pop()
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: syncDialog.syncMethod === 1 ? "高级参数" : "拉取选项"
                        horizontalAlignment: Text.AlignHCenter
                        color: Theme.text
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        implicitWidth: 44
                        implicitHeight: 28
                        radius: 6
                        color: resetMouse.containsMouse && resetMouse.enabled ? Theme.hoverFill : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "重置"
                            color: syncDialog.syncMethod === 1
                                ? (syncDialog.modifiedCount > 0 ? Theme.accent : Theme.quaternaryText)
                                : Theme.quaternaryText
                            font.pixelSize: Theme.fontSecondary
                        }
                        MouseArea {
                            id: resetMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: syncDialog.syncMethod === 1 && syncDialog.modifiedCount > 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: syncDialog.applyRepoPreset(syncDialog.repoPreset)
                        }
                    }
                }

                ScrollView {
                    id: optScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: RightScrollBar { }

                    ColumnLayout {
                        width: optScroll.availableWidth
                        spacing: 0

                        // Repo mode grouped sections
                        ColumnLayout {
                            visible: syncDialog.syncMethod === 1
                            Layout.fillWidth: true
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16
                            Layout.topMargin: 4
                            Layout.bottomMargin: 14
                            spacing: 14

                            InsetGroup {
                                title: "执行与并发"
                                InsetRow {
                                    title: "并发线程"
                                    SegmentedControl {
                                        compact: true
                                        segmentPadding: 9
                                        model: ["-j1", "-j2", "-j4", "-j8"]
                                        currentIndex: syncDialog.syncJobs === 1 ? 0 : (syncDialog.syncJobs === 2 ? 1 : (syncDialog.syncJobs === 4 ? 2 : 3))
                                        onActivated: index => syncDialog.syncJobs = [1, 2, 4, 8][index]
                                    }
                                }
                                InsetSeparator {}
                                InsetRow {
                                    title: "同步模式"
                                    AppComboBox {
                                        id: modePicker
                                        Layout.preferredWidth: 168
                                        implicitHeight: 28
                                        model: ["正常同步", "Detach 分离头", "仅拉取网络 (-n)", "仅本地检出 (-l)"]
                                        currentIndex: syncDialog.repoSyncMode
                                        background: Rectangle {
                                            radius: 6
                                            color: modePicker.hovered || modePicker.popup.visible ? Theme.hoverFill : "transparent"
                                        }
                                        contentItem: Text {
                                            text: modePicker.displayText
                                            font.pixelSize: Theme.fontSecondary
                                            color: Theme.secondaryText
                                            horizontalAlignment: Text.AlignRight
                                            verticalAlignment: Text.AlignVCenter
                                            elide: Text.ElideRight
                                        }
                                        onActivated: index => syncDialog.repoSyncMode = index
                                    }
                                }
                            }

                            InsetGroup {
                                title: "保护与跳过"
                                InsetRow {
                                    title: "跳过工具更新与校验"
                                    subtitle: "REPO_SKIP_SELF_UPDATE=1 --no-repo-verify"
                                    monoSubtitle: true
                                    IosToggle {
                                        checked: syncDialog.skipUpdateAndVerify
                                        onToggled: value => {
                                            syncDialog.skipSelfUpdate = value
                                            syncDialog.noRepoVerify = value
                                        }
                                    }
                                }
                                InsetSeparator {}
                                InsetRow {
                                    title: "跳过清单更新"
                                    subtitle: "--no-manifest-update"
                                    monoSubtitle: true
                                    IosToggle {
                                        checked: syncDialog.noManifestUpdate
                                        onToggled: value => syncDialog.noManifestUpdate = value
                                    }
                                }
                                InsetSeparator {}
                                InsetRow {
                                    title: "仅拉取当前分支"
                                    subtitle: "-c"
                                    monoSubtitle: true
                                    IosToggle {
                                        checked: syncDialog.currentBranch
                                        onToggled: value => syncDialog.currentBranch = value
                                    }
                                }
                                InsetSeparator {}
                                InsetRow {
                                    title: "跳过 Tags 与 Bundle"
                                    subtitle: "--no-tags --no-clone-bundle"
                                    monoSubtitle: true
                                    IosToggle {
                                        checked: syncDialog.skipTagsAndBundle
                                        onToggled: value => {
                                            syncDialog.noTags = value
                                            syncDialog.noCloneBundle = value
                                        }
                                    }
                                }
                                InsetSeparator {}
                                InsetRow {
                                    title: "遇错即停"
                                    subtitle: "--fail-fast"
                                    monoSubtitle: true
                                    IosToggle {
                                        checked: syncDialog.failFast
                                        onToggled: value => syncDialog.failFast = value
                                    }
                                }
                            }

                            InsetGroup {
                                title: "危险操作"
                                InsetRow {
                                    title: "强制同步"
                                    titleColor: Theme.redText
                                    titleWeight: Font.Medium
                                    subtitle: "--force-sync，可能覆盖本地改动"
                                    monoSubtitle: true
                                    rowHeight: 54
                                    IosToggle {
                                        activeColor: Theme.red
                                        checked: syncDialog.forceSync
                                        onToggled: value => syncDialog.forceSync = value
                                    }
                                }
                            }
                        }

                        // Git mode grouped sections
                        ColumnLayout {
                            visible: syncDialog.syncMethod === 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16
                            Layout.topMargin: 4
                            Layout.bottomMargin: 14
                            spacing: 14

                            InsetGroup {
                                title: "合并策略"
                                InsetRow {
                                    title: "变基拉取（Gerrit 推荐）"
                                    subtitle: "--rebase · 保留 Change-Id"
                                    monoSubtitle: true
                                    IosToggle {
                                        checked: root.workspace && root.workspace.pullRebase
                                        onToggled: value => {
                                            if (root.workspace) root.workspace.pullRebase = value
                                        }
                                    }
                                }
                            }

                            InsetGroup {
                                title: "上游配置"
                                InsetRow {
                                    title: "设置当前仓库拉取上游"
                                    subtitle: syncDialog.hasActiveRepo ? (root.workspace.selectedName + " · " + root.workspace.selectedBranch) : "未选择仓库"
                                    clickable: true
                                    showChevron: true
                                    enabled: root.workspace && syncDialog.hasActiveRepo && !root.workspace.busy
                                    onClicked: {
                                        syncDialog.close()
                                        upstreamDialog.open()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    AppDialog {
        id: upstreamDialog
        objectName: "upstreamDialog"
        preferredWidth: 510
        title: "设置拉取上游"
        standardButtons: Dialog.Cancel | Dialog.Ok
        readonly property bool canConfigure: root.workspace && root.workspace.selectedPath.length > 0
            && !root.workspace.busy
            && /^[A-Za-z0-9][A-Za-z0-9._-]*$/.test(upstreamRemote.text.trim())
            && /^[A-Za-z0-9][A-Za-z0-9._/-]*$/.test(upstreamBranch.text.trim())
        readonly property var suggestions: {
            if (!root.workspace || !root.workspace.remoteTrackingBranches) return []
            const remote = upstreamRemote.text.trim().toLowerCase()
            const query = upstreamBranch.text.trim().toLowerCase()
            return root.workspace.remoteTrackingBranches.filter(function(ref) {
                const slash = ref.indexOf("/")
                return slash > 0 && ref.slice(0, slash).toLowerCase() === remote
                    && ref.slice(slash + 1).toLowerCase().indexOf(query) !== -1
            })
        }

        function updateOkButton() {
            const okBtn = upstreamDialog.standardButton(Dialog.Ok)
            if (okBtn) {
                okBtn.enabled = canConfigure
                okBtn.text = "验证并保存"
            }
        }

        onOpened: {
            const refs = root.workspace && root.workspace.remoteTrackingBranches
                ? root.workspace.remoteTrackingBranches : []
            const first = refs.find(function(ref) { return ref.startsWith("origin/") })
                || (refs.length ? refs[0] : "")
            upstreamRemote.text = first.indexOf("/") > 0 ? first.slice(0, first.indexOf("/")) : "origin"
            upstreamBranch.text = ""
            updateOkButton()
        }
        onCanConfigureChanged: updateOkButton()
        onAccepted: {
            if (canConfigure)
                root.workspace.configurePullUpstream(upstreamRemote.text.trim(), upstreamBranch.text.trim())
        }

        contentItem: ScrollView {
            id: upstreamScroll
            implicitHeight: upstreamForm.implicitHeight
            contentWidth: availableWidth - 14
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ColumnLayout {
                id: upstreamForm
                width: upstreamScroll.contentWidth
                spacing: 10
                Text {
                    Layout.fillWidth: true
                    text: root.workspace ? ("当前仓库：" + root.workspace.selectedName + " · 本地分支：" + root.workspace.selectedBranch) : ""
                    color: Theme.text
                    font.pixelSize: Theme.fontSecondary
                    wrapMode: Text.Wrap
                }
                Text {
                    Layout.fillWidth: true
                    text: "明确指定本地分支日常拉取的 Remote 和远端分支；不会改变 Gerrit 推送目标。"
                    color: Theme.secondaryText
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                }
                AppTextField {
                    id: upstreamRemote
                    objectName: "upstreamRemote"
                    Layout.fillWidth: true
                    placeholderText: "Remote 名称，例如 origin"
                    font.pixelSize: Theme.fontSecondary
                }
                AppTextField {
                    id: upstreamBranch
                    objectName: "upstreamBranch"
                    Layout.fillWidth: true
                    placeholderText: "远端分支，例如 master"
                    font.pixelSize: Theme.fontSecondary
                }
                Text {
                    Layout.fillWidth: true
                    text: "本地已有的远端分支（可点选；也可手动输入）："
                    color: Theme.tertiaryText
                    font.pixelSize: Theme.fontCaption
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(contentHeight, 128)
                    clip: true
                    model: upstreamDialog.suggestions
                    ScrollBar.vertical: RightScrollBar { }
                    delegate: ItemDelegate {
                        required property string modelData
                        width: ListView.view.width
                        height: 30
                        text: modelData
                        onClicked: upstreamBranch.text = modelData.slice(modelData.indexOf("/") + 1)
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "保存前会向该 Remote 核实分支存在；此操作只设置本地上游，不会自动拉取代码。"
                    color: Theme.tertiaryText
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    AppDialog {
        id: pushDialog
        objectName: "pushDialog"
        preferredWidth: 480
        title: ""
        header: Item { implicitHeight: 0 }
        padding: 0
        topPadding: 0
        bottomPadding: 0
        leftPadding: 0
        rightPadding: 0
        spacing: 0
        standardButtons: Dialog.Cancel | Dialog.Ok

        background: Rectangle {
            radius: Theme.radiusXLarge
            color: Theme.surfaceGrouped
            border.width: 1
            border.color: Theme.separatorSoft
        }

        property var footerButtonBox: null
        property string selectedTargetBranch: ""
        property string branchSearchQuery: ""
        property string currentTopic: ""
        property string currentRemote: ""
        property string currentReviewers: ""
        property string currentCc: ""
        property string currentHashtags: ""
        property int workState: 0 // 0 keep, 1 WIP, 2 ready
        property bool privateChange: false
        property string patchsetMessage: ""
        property bool commandExpanded: false

        readonly property var pushOptions: ({
            topic: currentTopic.trim(),
            reviewers: currentReviewers,
            cc: currentCc,
            hashtags: currentHashtags,
            workState: workState,
            private: privateChange,
            message: patchsetMessage
        })
        readonly property string optionsError: root.workspace && typeof root.workspace.pushOptionsError === "function"
            ? root.workspace.pushOptionsError(pushOptions) : ""
        readonly property int advancedModifiedCount: {
            let count = 0
            if (workState !== 0) count++
            if (privateChange) count++
            if (currentHashtags.trim().length > 0) count++
            if (patchsetMessage.trim().length > 0) count++
            return count
        }
        readonly property var filteredBranchChoices: {
            const query = branchSearchQuery.trim().toLowerCase()
            if (!query.length) return candidateBranches
            return candidateBranches.filter(function(branch) {
                return branch.toLowerCase().indexOf(query) !== -1
            })
        }
        readonly property var candidateBranches: {
            let list = []
            if (root.workspace) {
                if (!root.workspace.remoteBranchesLoaded
                    && root.workspace.targetBranch && root.workspace.targetBranch.length > 0)
                    list.push(root.workspace.targetBranch)
                if (root.workspace.remoteBranches && root.workspace.remoteBranchesRemote === currentRemote.trim()) {
                    for (let i = 0; i < root.workspace.remoteBranches.length; ++i) {
                        const b = root.workspace.remoteBranches[i]
                        if (b && !list.includes(b)) list.push(b)
                    }
                }
            }
            return list
        }
        readonly property string previewCommand: root.workspace
            ? root.workspace.pushCommandPreview(currentRemote, selectedTargetBranch.trim(), pushOptions)
            : "未指定目标分支"
        readonly property bool branchExists: root.workspace && root.workspace.remoteBranchesLoaded
            && root.workspace.remoteBranchesRemote === currentRemote.trim()
            && root.workspace.remoteBranches.indexOf(selectedTargetBranch.trim()) !== -1
        readonly property bool canPush: branchExists
                                        && optionsError.length === 0
                                        && currentRemote.trim().length > 0
                                        && (!root.workspace || !root.workspace.busy)

        function findButton(which) {
            if (footerButtonBox) {
                const btn = footerButtonBox.standardButton(which)
                if (btn) return btn
            }
            return pushDialog.standardButton(which)
        }

        function updateOkButton() {
            const okBtn = findButton(Dialog.Ok)
            if (okBtn) {
                okBtn.enabled = canPush
                okBtn.text = "确认推送 Gerrit"
            }
            const cancelBtn = findButton(Dialog.Cancel)
            if (cancelBtn) cancelBtn.text = "取消"
        }

        function chooseBranch(index) {
            if (index < 0 || index >= filteredBranchChoices.length) return
            selectedTargetBranch = filteredBranchChoices[index]
            updateOkButton()
        }

        function resetAdvancedOptions() {
            workState = 0
            privateChange = false
            currentHashtags = ""
            patchsetMessage = ""
        }

        onOpened: {
            commandExpanded = false
            if (pushStack.depth > 1)
                pushStack.pop(null)
            currentRemote = (root.workspace && root.workspace.remote.length) ? root.workspace.remote : "origin"
            selectedTargetBranch = (root.workspace && root.workspace.targetBranch.length)
                ? root.workspace.targetBranch : ""
            branchSearchQuery = ""
            currentTopic = root.workspace ? (root.workspace.topic || "") : ""
            currentReviewers = root.workspace ? (root.workspace.reviewers || "") : ""
            currentCc = root.workspace ? (root.workspace.cc || "") : ""
            resetAdvancedOptions()
            if (root.workspace && typeof root.workspace.requestRemoteBranches === "function")
                root.workspace.requestRemoteBranches(currentRemote)
            updateOkButton()
        }

        onCanPushChanged: updateOkButton()

        onAccepted: {
            if (canPush && root.workspace) {
                root.workspace.remote = pushDialog.currentRemote.trim()
                root.workspace.targetBranch = pushDialog.selectedTargetBranch.trim()
                root.workspace.topic = pushDialog.currentTopic.trim()
                root.workspace.reviewers = pushDialog.currentReviewers
                root.workspace.cc = pushDialog.currentCc
                root.workspace.pushActive({
                    hashtags: pushDialog.currentHashtags,
                    workState: pushDialog.workState,
                    private: pushDialog.privateChange,
                    message: pushDialog.patchsetMessage
                })
            }
        }

        footer: Rectangle {
            color: Theme.surfaceGrouped
            radius: Theme.radiusXLarge
            implicitHeight: pushFooterCol.implicitHeight

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: Theme.radiusXLarge
                color: Theme.surfaceGrouped
            }
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.separatorSoft
            }

            ColumnLayout {
                id: pushFooterCol
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    visible: pushDialog.commandExpanded
                    Layout.fillWidth: true
                    Layout.leftMargin: 16
                    Layout.rightMargin: 16
                    Layout.topMargin: 10
                    implicitHeight: Math.max(44, pushCmdRow.implicitHeight + 16)
                    radius: Theme.radiusMedium
                    color: Theme.surface

                    RowLayout {
                        id: pushCmdRow
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: pushDialog.previewCommand
                            color: pushDialog.canPush ? Theme.text : Theme.redText
                            font.family: Theme.monoFontFamily
                            font.pixelSize: Theme.fontCaption
                            wrapMode: Text.WrapAnywhere
                            verticalAlignment: Text.AlignVCenter
                        }

                        PrimaryButton {
                            text: "复制"
                            kind: "plain"
                            compact: true
                            iconName: "copy"
                            enabled: pushDialog.previewCommand.length > 0
                            onClicked: {
                                if (root.workspace && typeof root.workspace.copyToClipboard === "function")
                                    root.workspace.copyToClipboard(pushDialog.previewCommand)
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 14
                    Layout.rightMargin: 16
                    Layout.topMargin: 10
                    Layout.bottomMargin: 12
                    spacing: 8

                    Rectangle {
                        implicitWidth: pushCmdToggleRow.implicitWidth + 16
                        implicitHeight: 28
                        radius: Theme.radiusSmall
                        color: pushDialog.commandExpanded ? Theme.accentSoft : (pushCmdToggleMouse.containsMouse ? Theme.hoverFill : "transparent")
                        RowLayout {
                            id: pushCmdToggleRow
                            anchors.centerIn: parent
                            spacing: 5
                            Icon {
                                name: "terminal"
                                size: 13
                                color: pushDialog.commandExpanded ? Theme.accent : Theme.secondaryText
                            }
                            Text {
                                text: "命令"
                                font.pixelSize: Theme.fontSecondary
                                font.weight: pushDialog.commandExpanded ? Font.Medium : Font.Normal
                                color: pushDialog.commandExpanded ? Theme.accent : Theme.secondaryText
                            }
                        }
                        MouseArea {
                            id: pushCmdToggleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pushDialog.commandExpanded = !pushDialog.commandExpanded
                        }
                    }

                    Item { Layout.fillWidth: true }

                    DialogButtonBox {
                        id: pushButtonBox
                        standardButtons: pushDialog.standardButtons
                        alignment: Qt.AlignRight
                        buttonLayout: DialogButtonBox.MacLayout
                        spacing: 8
                        padding: 0
                        background: Item { }
                        onAccepted: pushDialog.accept()
                        onRejected: pushDialog.reject()
                        Component.onCompleted: {
                            pushDialog.footerButtonBox = pushButtonBox
                            pushDialog.updateOkButton()
                        }
                        delegate: PrimaryButton {
                            kind: DialogButtonBox.buttonRole === DialogButtonBox.AcceptRole
                                  || DialogButtonBox.buttonRole === DialogButtonBox.YesRole
                                ? "filled" : "gray"
                        }
                    }
                }
            }
        }

        contentItem: Item {
            implicitWidth: 480
            implicitHeight: pushStack.depth > 1 ? 430 : 418

            StackView {
                id: pushStack
                anchors.fill: parent
                clip: true
                initialItem: pushMainPage

                pushEnter: Transition {
                    PropertyAnimation { property: "x"; from: pushStack.width; to: 0; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                }
                pushExit: Transition {
                    PropertyAnimation { property: "x"; from: 0; to: -pushStack.width * 0.28; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                    PropertyAnimation { property: "opacity"; from: 1; to: 0.7; duration: Theme.animationNormal }
                }
                popEnter: Transition {
                    PropertyAnimation { property: "x"; from: -pushStack.width * 0.28; to: 0; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                    PropertyAnimation { property: "opacity"; from: 0.7; to: 1; duration: Theme.animationNormal }
                }
                popExit: Transition {
                    PropertyAnimation { property: "x"; from: 0; to: pushStack.width; duration: Theme.animationNormal; easing.type: Easing.OutCubic }
                }
            }
        }

        Component {
            id: pushMainPage
            ColumnLayout {
                spacing: 0

                // Header bar
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 18
                    Layout.rightMargin: 12
                    Layout.topMargin: 14
                    Layout.bottomMargin: 10
                    spacing: 4
                    Text {
                        text: "推送 Gerrit 评审"
                        color: Theme.text
                        font.pixelSize: Theme.fontHeading
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    IconButton {
                        iconName: "refresh"
                        toolTip: "刷新远端目标分支"
                        enabled: root.workspace && !root.workspace.busy
                        onClicked: root.workspace.requestRemoteBranches(pushDialog.currentRemote)
                    }
                    IconButton {
                        iconName: "x"
                        toolTip: "关闭"
                        onClicked: pushDialog.reject()
                    }
                }

                ScrollView {
                    id: pushMainScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: RightScrollBar { }

                    ColumnLayout {
                        width: pushMainScroll.availableWidth
                        spacing: 12

                        // Group 1: Target
                        InsetGroup {
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16

                            InsetRow {
                                title: "推送远端"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppTextField {
                                    id: remoteInput
                                    objectName: "remoteInput"
                                    Layout.preferredWidth: 240
                                    implicitHeight: 28
                                    font.pixelSize: Theme.fontSecondary
                                    horizontalAlignment: Text.AlignRight
                                    placeholderText: "例如 origin"
                                    text: pushDialog.currentRemote
                                    background: Rectangle {
                                        radius: 6
                                        color: remoteInput.activeFocus ? Theme.surfaceGrouped : "transparent"
                                    }
                                    onEditingFinished: {
                                        if (root.workspace && typeof root.workspace.requestRemoteBranches === "function")
                                            root.workspace.requestRemoteBranches(text.trim())
                                    }
                                    onTextEdited: {
                                        pushDialog.currentRemote = text.trim()
                                        pushDialog.updateOkButton()
                                    }
                                }
                            }

                            InsetSeparator {}

                            InsetRow {
                                title: "筛选分支"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppTextField {
                                    id: branchSearchInput
                                    objectName: "branchSearchInput"
                                    Layout.preferredWidth: 240
                                    implicitHeight: 28
                                    font.pixelSize: Theme.fontSecondary
                                    horizontalAlignment: Text.AlignRight
                                    placeholderText: "输入关键词过滤"
                                    text: pushDialog.branchSearchQuery
                                    background: Rectangle {
                                        radius: 6
                                        color: branchSearchInput.activeFocus ? Theme.surfaceGrouped : "transparent"
                                    }
                                    onTextChanged: {
                                        if (pushDialog.branchSearchQuery !== text) {
                                            pushDialog.branchSearchQuery = text
                                            pushDialog.selectedTargetBranch = ""
                                            pushDialog.updateOkButton()
                                        }
                                    }
                                }
                            }

                            InsetSeparator {}

                            InsetRow {
                                title: "目标分支"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppComboBox {
                                    id: branchCombo
                                    objectName: "branchCombo"
                                    Layout.preferredWidth: 240
                                    implicitHeight: 28
                                    model: pushDialog.filteredBranchChoices
                                    displayText: pushDialog.selectedTargetBranch || "选择匹配的完整分支"
                                    font.pixelSize: Theme.fontSecondary
                                    background: Rectangle {
                                        radius: 6
                                        color: branchCombo.hovered || branchCombo.popup.visible ? Theme.hoverFill : "transparent"
                                    }
                                    contentItem: Text {
                                        text: branchCombo.displayText
                                        font.pixelSize: Theme.fontSecondary
                                        color: pushDialog.selectedTargetBranch.length > 0 ? Theme.text : Theme.tertiaryText
                                        horizontalAlignment: Text.AlignRight
                                        verticalAlignment: Text.AlignVCenter
                                        elide: Text.ElideMiddle
                                    }
                                    onActivated: index => pushDialog.chooseBranch(index)
                                }
                            }
                        }

                        // Group 2: Review Metadata
                        InsetGroup {
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16

                            InsetRow {
                                title: "Topic"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppTextField {
                                    id: topicInput
                                    objectName: "topicInput"
                                    Layout.preferredWidth: 240
                                    implicitHeight: 28
                                    font.pixelSize: Theme.fontSecondary
                                    horizontalAlignment: Text.AlignRight
                                    placeholderText: "可选，如 bugfix-102"
                                    text: pushDialog.currentTopic
                                    background: Rectangle {
                                        radius: 6
                                        color: topicInput.activeFocus ? Theme.surfaceGrouped : "transparent"
                                    }
                                    onTextEdited: pushDialog.currentTopic = text.trim()
                                }
                            }

                            InsetSeparator {}

                            InsetRow {
                                title: "评审人"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppTextField {
                                    id: reviewersInput
                                    objectName: "reviewersInput"
                                    Layout.preferredWidth: 240
                                    implicitHeight: 28
                                    font.pixelSize: Theme.fontSecondary
                                    horizontalAlignment: Text.AlignRight
                                    placeholderText: "用户名或邮箱，逗号分隔"
                                    text: pushDialog.currentReviewers
                                    background: Rectangle {
                                        radius: 6
                                        color: reviewersInput.activeFocus ? Theme.surfaceGrouped : "transparent"
                                    }
                                    onTextEdited: pushDialog.currentReviewers = text
                                }
                            }

                            InsetSeparator {}

                            InsetRow {
                                title: "抄送"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                AppTextField {
                                    id: ccInput
                                    objectName: "ccInput"
                                    Layout.preferredWidth: 240
                                    implicitHeight: 28
                                    font.pixelSize: Theme.fontSecondary
                                    horizontalAlignment: Text.AlignRight
                                    placeholderText: "用户名或邮箱，逗号分隔"
                                    text: pushDialog.currentCc
                                    background: Rectangle {
                                        radius: 6
                                        color: ccInput.activeFocus ? Theme.surfaceGrouped : "transparent"
                                    }
                                    onTextEdited: pushDialog.currentCc = text
                                }
                            }
                        }

                        // Group 3: Secondary Options Entry
                        InsetGroup {
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16

                            InsetRow {
                                title: "更多选项"
                                titlePixelSize: Theme.fontBody
                                rowHeight: 44
                                clickable: true
                                showChevron: true
                                onClicked: pushStack.push(pushOptionsPage)

                                Text {
                                    visible: pushDialog.optionsError.length === 0 && pushDialog.advancedModifiedCount === 0
                                    text: "默认配置"
                                    color: Theme.tertiaryText
                                    font.pixelSize: Theme.fontSecondary
                                }
                                Rectangle {
                                    visible: pushDialog.optionsError.length === 0 && pushDialog.advancedModifiedCount > 0
                                    implicitWidth: pushModLabel.implicitWidth + 14
                                    implicitHeight: 20
                                    radius: 10
                                    color: Theme.accentSoft
                                    Text {
                                        id: pushModLabel
                                        anchors.centerIn: parent
                                        text: "已修改 " + pushDialog.advancedModifiedCount + " 项"
                                        color: Theme.accent
                                        font.pixelSize: Theme.fontCaption
                                        font.weight: Font.Medium
                                    }
                                }
                                Rectangle {
                                    visible: pushDialog.optionsError.length > 0
                                    implicitWidth: pushErrLabel.implicitWidth + 14
                                    implicitHeight: 20
                                    radius: 10
                                    color: Theme.redSoft
                                    Text {
                                        id: pushErrLabel
                                        anchors.centerIn: parent
                                        text: "参数有误"
                                        color: Theme.redText
                                        font.pixelSize: Theme.fontCaption
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                        }

                        // Inline caption or validation hint
                        Text {
                            Layout.fillWidth: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            Layout.bottomMargin: 8
                            text: pushDialog.optionsError.length > 0
                                ? pushDialog.optionsError
                                : (!pushDialog.branchExists
                                    ? (pushDialog.selectedTargetBranch.trim().length === 0
                                        ? "请从目标分支下拉中选择远端存在的完整分支。"
                                        : "请选择远端存在的完整分支名，并确认推送远端。")
                                    : (root.workspace && root.workspace.remoteBranchesRemote === pushDialog.currentRemote
                                        ? "推送地址：" + (root.workspace.pushRemoteUrl || "待查询")
                                        : "Remote 已变更，请点击右上角刷新远端分支。"))
                            color: pushDialog.optionsError.length > 0 || !pushDialog.branchExists ? Theme.redText : Theme.tertiaryText
                            font.pixelSize: Theme.fontCaption
                            wrapMode: Text.WrapAnywhere
                        }
                    }
                }
            }
        }

        Component {
            id: pushOptionsPage
            ColumnLayout {
                spacing: 0

                // Navigation bar
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 14
                    Layout.topMargin: 12
                    Layout.bottomMargin: 8

                    Rectangle {
                        implicitWidth: pushBackRow.implicitWidth + 10
                        implicitHeight: 28
                        radius: 6
                        color: pushBackMouse.containsMouse ? Theme.hoverFill : "transparent"
                        RowLayout {
                            id: pushBackRow
                            anchors.centerIn: parent
                            spacing: 2
                            Icon { name: "chevron-left"; size: 16; color: Theme.accent }
                            Text { text: "返回"; color: Theme.accent; font.pixelSize: Theme.fontSecondary; font.weight: Font.Medium }
                        }
                        MouseArea {
                            id: pushBackMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pushStack.pop()
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "更多选项"
                        horizontalAlignment: Text.AlignHCenter
                        color: Theme.text
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        implicitWidth: 44
                        implicitHeight: 28
                        radius: 6
                        color: pushResetMouse.containsMouse && pushResetMouse.enabled ? Theme.hoverFill : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "重置"
                            color: pushDialog.advancedModifiedCount > 0 ? Theme.accent : Theme.quaternaryText
                            font.pixelSize: Theme.fontSecondary
                        }
                        MouseArea {
                            id: pushResetMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: pushDialog.advancedModifiedCount > 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: pushDialog.resetAdvancedOptions()
                        }
                    }
                }

                ScrollView {
                    id: pushOptScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    ScrollBar.vertical: RightScrollBar { }

                    ColumnLayout {
                        width: pushOptScroll.availableWidth
                        spacing: 14

                        InsetGroup {
                            title: "评审状态与可见性"
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16
                            Layout.topMargin: 4

                            InsetRow {
                                title: "评审状态"
                                SegmentedControl {
                                    compact: true
                                    segmentPadding: 9
                                    model: ["保持不变", "WIP", "可评审"]
                                    currentIndex: pushDialog.workState
                                    onActivated: index => pushDialog.workState = index
                                }
                            }

                            InsetSeparator {}

                            InsetRow {
                                title: "私有 Change"
                                subtitle: "仅自己与评审人可见"
                                IosToggle {
                                    checked: pushDialog.privateChange
                                    onToggled: value => pushDialog.privateChange = value
                                }
                            }
                        }

                        InsetGroup {
                            title: "附加信息"
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16

                            InsetRow {
                                title: "Hashtag"
                                AppTextField {
                                    id: hashtagsInput
                                    objectName: "hashtagsInput"
                                    Layout.preferredWidth: 230
                                    implicitHeight: 28
                                    font.pixelSize: Theme.fontSecondary
                                    horizontalAlignment: Text.AlignRight
                                    placeholderText: "多个逗号分隔"
                                    text: pushDialog.currentHashtags
                                    background: Rectangle {
                                        radius: 6
                                        color: hashtagsInput.activeFocus ? Theme.surfaceGrouped : "transparent"
                                    }
                                    onTextEdited: pushDialog.currentHashtags = text
                                }
                            }

                            InsetSeparator {}

                            InsetRow {
                                title: "补丁集说明"
                                AppTextField {
                                    id: messageInput
                                    objectName: "patchsetMessageInput"
                                    Layout.preferredWidth: 230
                                    implicitHeight: 28
                                    font.pixelSize: Theme.fontSecondary
                                    horizontalAlignment: Text.AlignRight
                                    placeholderText: "显示在评审记录中"
                                    text: pushDialog.patchsetMessage
                                    background: Rectangle {
                                        radius: 6
                                        color: messageInput.activeFocus ? Theme.surfaceGrouped : "transparent"
                                    }
                                    onTextEdited: pushDialog.patchsetMessage = text
                                }
                            }
                        }

                        InsetGroup {
                            title: "连接信息"
                            Layout.leftMargin: 16
                            Layout.rightMargin: 16
                            Layout.bottomMargin: 14

                            InsetRow {
                                title: "当前仓库"
                                Text {
                                    text: root.workspace ? root.workspace.selectedName : ""
                                    color: Theme.secondaryText
                                    font.pixelSize: Theme.fontSecondary
                                    elide: Text.ElideMiddle
                                    Layout.maximumWidth: 240
                                }
                            }
                            InsetSeparator {}
                            InsetRow {
                                title: "本地分支"
                                Text {
                                    text: root.workspace ? root.workspace.selectedBranch : ""
                                    color: Theme.secondaryText
                                    font.pixelSize: Theme.fontSecondary
                                    elide: Text.ElideMiddle
                                    Layout.maximumWidth: 240
                                }
                            }
                            InsetSeparator {}
                            InsetRow {
                                title: "Gerrit 服务器"
                                Text {
                                    text: root.workspace && root.workspace.gerritHost.length > 0
                                        ? (root.workspace.gerritUser + "@" + root.workspace.gerritHost + ":" + root.workspace.gerritPort)
                                        : "Remote 默认配置"
                                    color: Theme.secondaryText
                                    font.pixelSize: Theme.fontSecondary
                                    elide: Text.ElideMiddle
                                    Layout.maximumWidth: 240
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    AppDialog {
        id: changeDialog
        objectName: "changeDialog"
        preferredWidth: 520
        title: "下载 Gerrit Change"
        standardButtons: Dialog.Cancel | Dialog.Ok
        property int mode: 0 // 0 new branch, 1 cherry-pick, 2 detached checkout
        readonly property bool canFetch: root.workspace && !root.workspace.busy
            && root.workspace.selectedPath.length > 0 && changeInput.text.trim().length > 0

        function updateOkButton() {
            const okBtn = changeDialog.standardButton(Dialog.Ok)
            if (okBtn) {
                okBtn.enabled = canFetch
                okBtn.text = "下载"
            }
        }

        onOpened: {
            changeInput.text = ""
            mode = 0
            updateOkButton()
            changeInput.forceActiveFocus()
        }
        onCanFetchChanged: updateOkButton()
        onAccepted: {
            if (canFetch)
                root.workspace.fetchChange(changeInput.text.trim(), mode)
        }

        contentItem: ScrollView {
            id: changeScroll
            implicitHeight: changeForm.implicitHeight
            contentWidth: availableWidth - 14
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ColumnLayout {
                id: changeForm
                width: changeScroll.contentWidth
                spacing: 10
                Text {
                    Layout.fillWidth: true
                    text: root.workspace ? ("当前仓库：" + root.workspace.selectedName + " · 远端：" + (root.workspace.remote || "origin")) : ""
                    color: Theme.text
                    font.pixelSize: Theme.fontSecondary
                    wrapMode: Text.Wrap
                }
                AppTextField {
                    id: changeInput
                    objectName: "changeInput"
                    Layout.fillWidth: true
                    font.pixelSize: Theme.fontSecondary
                    placeholderText: "Change 号（12345 或 12345/3）、评审链接或 refs/changes/..."
                    onAccepted: if (changeDialog.canFetch) changeDialog.accept()
                }
                Text {
                    Layout.fillWidth: true
                    text: "未指定补丁集时自动下载最新补丁集。Change 必须属于当前仓库。"
                    color: Theme.tertiaryText
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                }
                ColumnLayout {
                    spacing: 6
                    AppRadioButton {
                        text: "检出到新的本地分支 review/<Change>-<补丁集>"
                        checked: changeDialog.mode === 0
                        onClicked: changeDialog.mode = 0
                    }
                    AppRadioButton {
                        text: "摘取（Cherry-pick）到当前分支"
                        checked: changeDialog.mode === 1
                        onClicked: changeDialog.mode = 1
                    }
                    AppRadioButton {
                        text: "仅检出查看（detached HEAD）"
                        checked: changeDialog.mode === 2
                        onClicked: changeDialog.mode = 2
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: changeDialog.mode === 0
                        ? "适合接手或基于该 Change 继续修改；在新分支上修订后推送会更新原 Change。"
                        : changeDialog.mode === 1
                            ? "摘取的提交保留原 Change-Id：推送到同一目标分支会更新原 Change，推送到其他分支会创建新的 Change。"
                            : "适合评审时运行或编译验证；完成后可在分支列表切回原分支。"
                    color: Theme.secondaryText
                    font.pixelSize: Theme.fontCaption
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import GerritPilot
import "../../components"

Popup {
    id: root

    property var workspace
    property var projectManager: null
    property real hostWidth: 1440
    property real hostHeight: 900

    parent: Overlay.overlay
    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? Math.round((parent.height - height) / 2) : 0
    width: Math.min(600, parent ? parent.width - 36 : root.hostWidth - 36)
    height: Math.min(760, parent ? parent.height - 36 : root.hostHeight - 36)
    modal: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    padding: 0
    background: Rectangle {
        radius: Theme.radiusXLarge
        color: Theme.surfaceGrouped
        border.width: 1
        border.color: Theme.separatorSoft
    }
    Overlay.modal: Rectangle { color: Theme.scrim }

    contentItem: ColumnLayout {
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 20
            Layout.rightMargin: 14
            Layout.topMargin: 16
            Layout.bottomMargin: 12
            spacing: 10
            Rectangle {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 7
                color: Theme.tertiaryText
                Icon { anchors.centerIn: parent; name: "settings"; size: 16; strokeWidth: 1.8; color: Theme.textOnAccent }
            }
            Text { text: "设置"; color: Theme.text; font.pixelSize: Theme.fontHeading; font.weight: Font.DemiBold; Layout.fillWidth: true }
            IconButton { iconName: "x"; toolTip: "关闭"; onClicked: root.close() }
        }
        ScrollView {
            id: repositorySettingsScroll
            enabled: !root.workspace.busy && (!root.projectManager || !root.projectManager.busy)
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.bottomMargin: 16
            contentWidth: availableWidth
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            ScrollBar.vertical: RightScrollBar { }
            ColumnLayout {
                width: repositorySettingsScroll.availableWidth
                spacing: 14

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    InsetGroup {
                        title: "显示"
                        InsetRow {
                            title: "界面缩放"
                            titlePixelSize: Theme.fontBody
                            rowHeight: 46
                            AppSpinBox {
                                objectName: "uiScaleSetting"
                                from: 80; to: 200; stepSize: 10
                                suffix: "%"
                                value: Theme.uiScalePercent
                                onValueModified: Theme.uiScalePercent = value
                            }
                        }
                        InsetSeparator {}
                        InsetRow {
                            title: "代码字号"
                            titlePixelSize: Theme.fontBody
                            rowHeight: 46
                            AppSpinBox {
                                objectName: "codeFontSizeSetting"
                                from: 8; to: 22
                                suffix: " pt"
                                value: Theme.codeFontPointSize
                                onValueModified: Theme.codeFontPointSize = value
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        text: "界面缩放重启应用后生效；桌面环境指定的缩放比例优先。"
                        color: Theme.tertiaryText
                        font.pixelSize: Theme.fontCaption
                        wrapMode: Text.Wrap
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    InsetGroup {
                        title: "项目与提交"
                        InsetRow {
                            title: "项目路径"
                            subtitle: root.workspace.workspacePath.length > 0 ? root.workspace.workspacePath : "请通过添加项目导入"
                            monoSubtitle: root.workspace.workspacePath.length > 0
                            rowHeight: 54
                        }
                        InsetSeparator {}
                        InsetRow {
                            title: "提交时检查 Change-Id Hook"
                            subtitle: "仅影响当前仓库本地提交检查"
                            enabled: root.workspace && root.workspace.selectedPath.length > 0
                            IosToggle {
                                checked: root.workspace ? root.workspace.requireChangeIdHook : true
                                onToggled: value => {
                                    if (root.workspace) root.workspace.requireChangeIdHook = value
                                }
                            }
                        }
                        InsetSeparator {}
                        InsetRow {
                            title: "重新载入项目仓库"
                            titleColor: Theme.accent
                            clickable: true
                            showChevron: true
                            enabled: root.workspace.workspacePath.length > 0
                            onClicked: { root.workspace.scanWorkspace(); root.close() }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        text: "普通 Git 仓库可关闭 Hook 检查，不禁用 Git 自身的 Hook；Gerrit 推送仍会检查 Change-Id。"
                        color: Theme.tertiaryText
                        font.pixelSize: Theme.fontCaption
                        wrapMode: Text.Wrap
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    InsetGroup {
                        title: "Gerrit SSH"
                        InsetRow {
                            title: "SSH 配置文件"
                            subtitle: "~/.ssh/config"
                            monoSubtitle: true
                            clickable: true
                            showChevron: true
                            enabled: root.projectManager && !root.projectManager.busy
                            onClicked: root.projectManager.openSshConfig()
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        text: root.projectManager && root.projectManager.sshConfigExists
                            ? "本机 SSH 配置文件已存在；请检查 Gerrit 主机、账号与密钥是否正确。"
                            : "尚无 SSH 配置文件；点击后将安全创建并打开。"
                        color: Theme.tertiaryText
                        font.pixelSize: Theme.fontCaption
                        wrapMode: Text.Wrap
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    InsetGroup {
                        title: "AI 提交说明（兼容 OpenAI 风格接口）"
                        InsetRow {
                            title: "API 地址"
                            AppTextField {
                                id: aiEndpointField
                                Layout.preferredWidth: 340
                                implicitHeight: 28
                                font.pixelSize: Theme.fontSecondary
                                horizontalAlignment: Text.AlignRight
                                text: (root.workspace && root.workspace.commitAi && root.workspace.commitAi.apiEndpoint) ? root.workspace.commitAi.apiEndpoint : ""
                                placeholderText: "Base URL 或完整 /chat/completions 地址"
                                background: Rectangle {
                                    radius: 6
                                    color: aiEndpointField.activeFocus ? Theme.surfaceGrouped : "transparent"
                                }
                                onEditingFinished: {
                                    if (root.workspace && root.workspace.commitAi)
                                        root.workspace.commitAi.apiEndpoint = text.trim()
                                }
                            }
                        }
                        InsetSeparator {}
                        InsetRow {
                            title: "API Key"
                            AppTextField {
                                id: aiKeyField
                                Layout.preferredWidth: 340
                                implicitHeight: 28
                                font.pixelSize: Theme.fontSecondary
                                horizontalAlignment: Text.AlignRight
                                echoMode: TextInput.Password
                                text: (root.workspace && root.workspace.commitAi && root.workspace.commitAi.apiKey) ? root.workspace.commitAi.apiKey : ""
                                placeholderText: "如 sk-..."
                                background: Rectangle {
                                    radius: 6
                                    color: aiKeyField.activeFocus ? Theme.surfaceGrouped : "transparent"
                                }
                                onEditingFinished: {
                                    if (root.workspace && root.workspace.commitAi)
                                        root.workspace.commitAi.apiKey = text.trim()
                                }
                            }
                        }
                        InsetSeparator {}
                        InsetRow {
                            title: "模型名称"
                            AppTextField {
                                id: aiModelField
                                Layout.preferredWidth: 260
                                implicitHeight: 28
                                font.pixelSize: Theme.fontSecondary
                                horizontalAlignment: Text.AlignRight
                                text: (root.workspace && root.workspace.commitAi && root.workspace.commitAi.modelName) ? root.workspace.commitAi.modelName : ""
                                placeholderText: "例如 gpt-4o-mini"
                                background: Rectangle {
                                    radius: 6
                                    color: aiModelField.activeFocus ? Theme.surfaceGrouped : "transparent"
                                }
                                onEditingFinished: {
                                    if (root.workspace && root.workspace.commitAi)
                                        root.workspace.commitAi.modelName = text.trim()
                                }
                            }
                        }
                        InsetSeparator {}
                        InsetRow {
                            title: "记住 API Key"
                            subtitle: "明文保存在本机设置中"
                            IosToggle {
                                checked: root.workspace && root.workspace.commitAi ? root.workspace.commitAi.rememberApiKey : false
                                onToggled: value => {
                                    if (root.workspace && root.workspace.commitAi) root.workspace.commitAi.rememberApiKey = value
                                }
                            }
                        }
                        InsetSeparator {}
                        InsetRow {
                            title: root.workspace && root.workspace.commitAi && root.workspace.commitAi.testBusy
                                ? "正在测试连接…" : "测试连接"
                            titleColor: Theme.accent
                            subtitle: root.workspace && root.workspace.commitAi ? root.workspace.commitAi.testResult : ""
                            clickable: true
                            enabled: root.workspace && root.workspace.commitAi && !root.workspace.commitAi.testBusy
                            onClicked: {
                                const ai = root.workspace.commitAi
                                ai.apiEndpoint = aiEndpointField.text.trim()
                                ai.apiKey = aiKeyField.text.trim()
                                ai.modelName = aiModelField.text.trim()
                                ai.testConnection()
                            }
                            Icon { name: "link"; size: 14; color: Theme.accent }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        text: "生成时会将所选范围的代码差异发送至配置的 API；测试连接不上传代码。不记住密钥时可使用 GERRITPILOT_AI_API_KEY 环境变量。smart-commit v2.0：问题单 m- / 需求单 r- 须为 10 位。"
                        color: Theme.tertiaryText
                        font.pixelSize: Theme.fontCaption
                        wrapMode: Text.Wrap
                    }
                }

                InsetGroup {
                    visible: root.workspace.ignoredRepositories.length > 0
                    title: "已隐藏仓库"
                    Repeater {
                        model: root.workspace.ignoredRepositories
                        delegate: ColumnLayout {
                            id: hiddenRepositoryItem
                            required property int index
                            required property string modelData
                            Layout.fillWidth: true
                            spacing: 0
                            InsetSeparator { visible: hiddenRepositoryItem.index > 0 }
                            InsetRow {
                                title: hiddenRepositoryItem.modelData
                                monoSubtitle: false
                                rowHeight: 42
                                PrimaryButton {
                                    text: "恢复"
                                    kind: "plain"
                                    compact: true
                                    onClicked: root.workspace.setRepositoryIgnored(hiddenRepositoryItem.modelData, false)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

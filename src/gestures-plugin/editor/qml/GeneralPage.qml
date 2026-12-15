pragma ComponentBehavior: Bound
import QtQuick
import WinShun

// The card's own options, here too: the trail, full-screen programs, pausing,
// the programs left alone; and putting the gestures back as they came.
// The column its sections read (see SettingsSection.qml).
Column {
    id: page

    required property GestureEditor editor
    required property ProgramPicker programPicker
    required property ActionPicker actionPicker
    property bool showAdvancedQuickPanel: false
    property real dpr: Screen.devicePixelRatio
    property bool confirming: false // 恢复默认 asked once

    readonly property int currentPage: -1
    readonly property int currentTab: 0

    width: parent ? parent.width : 0
    spacing: 20

    SettingsSection {
        width: parent.width
        title: qsTr("手势")
        glyph: "ph:sliders-horizontal"

        SettingRow {
            title: qsTr("触发手势的鼠标按键")
            description: qsTr("可同时启用多个按键（至少保留一个）；左键仅作为组合手势的第二个按键，不影响正常点击和拖拽")

            body: Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: [
                        { id: "right", label: qsTr("右键"), glyph: "ph:mouse-right-click" },
                        { id: "middle", label: qsTr("中键"), glyph: "ph:mouse-middle-click" },
                        { id: "x1", label: qsTr("侧键（后退）"), glyph: "ph:mouse" },
                        { id: "x2", label: qsTr("侧键（前进）"), glyph: "ph:mouse" }
                    ]

                    delegate: FlatButton {
                        required property var modelData
                        readonly property bool active: page.editor.buttons.indexOf(modelData.id) >= 0

                        objectName: "triggerBtn_" + modelData.id
                        dpr: page.dpr
                        implicitHeight: 32
                        fontSize: Theme.fontCaption
                        glyphSize: 16
                        highlighted: active
                        glyph: active ? "ph:check" : modelData.glyph
                        text: modelData.label
                        onClicked: page.editor.toggleButton(modelData.id)
                    }
                }
            }
        }
        SettingRow {
            title: qsTr("长按右键打开快捷面板")
            description: qsTr("右键保持不动 350 毫秒后松开，显示动作网格；短按仍是右键菜单，移动仍是手势或拖拽。需要启用右键手势，且不能处于仅划词工具条模式。")

            ToggleSwitch {
                objectName: "quickPanelSwitch"
                dpr: page.dpr
                checked: page.editor.quickPanel
                onToggled: (on) => page.editor.quickPanel = on
            }
        }
        SettingRow {
            shown: page.editor.quickPanel
            title: qsTr("快捷面板动作")
            description: qsTr("点击槽位即可选择或修改动作。支持内置进制转换、快捷键、打开文件和运行命令。高级 JSON 配置仍可使用。")

            body: Column {
                width: parent.width
                spacing: 8
                Repeater {
                    model: {
                        // Observe the saved JSON and language so the slots update after edits.
                        const saved = page.editor.quickPanelRules
                        const chinese = page.editor.chinese
                        return page.editor.quickPanelSlots()
                    }
                    delegate: Row {
                        id: slotRow
                        required property var modelData
                        width: parent.width
                        spacing: 8
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(slotRow.modelData.slot)
                            color: Theme.subtext
                            font.pixelSize: Theme.fontBody
                            width: 18
                        }
                        ActionButton {
                            id: slotButton
                            width: Math.max(120, slotRow.width - 30)
                            dpr: page.dpr
                            icon: slotRow.modelData.icon
                            unset: slotRow.modelData.kind === "none"
                            text: unset ? qsTr("选择动作") : slotRow.modelData.title
                            open: page.actionPicker.open && page.actionPicker.anchor === slotButton
                            onClicked: {
                                const slot = slotRow.modelData.slot
                                page.actionPicker.ask(slotButton, slotRow.modelData,
                                    (kind, value, name) => page.editor.setQuickPanelAction(slot, kind, value, name),
                                    () => {}, (name) => page.editor.renameQuickPanelAction(slot, name))
                            }
                        }
                    }
                }
                FlatButton {
                    dpr: page.dpr
                    text: page.showAdvancedQuickPanel ? qsTr("隐藏高级 JSON") : qsTr("高级 JSON")
                    onClicked: page.showAdvancedQuickPanel = !page.showAdvancedQuickPanel
                }
                SettingTextArea {
                    visible: page.showAdvancedQuickPanel
                    width: parent.width
                    dpr: page.dpr
                    value: page.editor.quickPanelRules
                    label: qsTr("快捷面板动作")
                    placeholder: qsTr("留空使用默认动作")
                    minLines: 4
                    maxLines: 10
                    onCommitted: (text) => page.editor.quickPanelRules = text
                }
                FlatButton {
                    dpr: page.dpr
                    visible: page.showAdvancedQuickPanel
                    text: qsTr("填入默认动作示例")
                    onClicked: page.editor.quickPanelRules = page.editor.quickPanelExample
                }
            }
        }
        SettingRow {
            title: qsTr("画出轨迹和将要做的事")
            description: qsTr("画的时候显示轨迹和它要做什么；也管“已复制”这类小提示")

            ToggleSwitch {
                dpr: page.dpr
                checked: page.editor.trail
                onToggled: (on) => page.editor.trail = on
            }
        }
        SettingRow {
            title: qsTr("全屏的程序里也用手势")
            description: qsTr("关着时，游戏、放幻灯片、全屏看视频时鼠标按键和平常一样，角落和屏幕边也不触发")

            ToggleSwitch {
                dpr: page.dpr
                checked: page.editor.fullScreen
                onToggled: (on) => page.editor.fullScreen = on
            }
        }
        SettingRow {
            title: qsTr("亮度调节步长")
            description: qsTr("每次“亮度加”或“亮度减”调整的百分比（1%–25%），滚轮也可微调")

            Row {
                spacing: 6

                Repeater {
                    model: [2, 5, 10]
                    delegate: FlatButton {
                        required property int modelData
                        objectName: "brightnessPreset_" + modelData
                        dpr: page.dpr
                        implicitHeight: 28
                        fontSize: Theme.fontCaption
                        highlighted: page.editor.brightnessStep === modelData
                        text: modelData + "%"
                        onClicked: page.editor.brightnessStep = modelData
                    }
                }
                Row {
                    spacing: 2
                    FlatButton {
                        objectName: "brightnessStepMinus"
                        dpr: page.dpr
                        implicitWidth: 28
                        implicitHeight: 28
                        glyph: "ph:minus"
                        glyphSize: 13
                        enabled: page.editor.brightnessStep > 1
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("减小亮度步长")
                        onClicked: page.editor.brightnessStep = page.editor.brightnessStep - 1
                    }
                    Item {
                        width: 44
                        height: 28
                        Text {
                            anchors.centerIn: parent
                            text: page.editor.brightnessStep + "%"
                            color: Theme.text
                            font.pixelSize: Theme.fontCaption
                            font.weight: Theme.fontStrong
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            onWheel: (wheel) => {
                                const delta = wheel.angleDelta.y > 0 ? 1 : wheel.angleDelta.y < 0 ? -1 : 0
                                if (delta !== 0)
                                    page.editor.brightnessStep = Math.max(1, Math.min(25, page.editor.brightnessStep + delta))
                                wheel.accepted = true
                            }
                        }
                    }
                    FlatButton {
                        objectName: "brightnessStepPlus"
                        dpr: page.dpr
                        implicitWidth: 28
                        implicitHeight: 28
                        glyph: "ph:plus"
                        glyphSize: 13
                        enabled: page.editor.brightnessStep < 25
                        Accessible.role: Accessible.Button
                        Accessible.name: qsTr("增大亮度步长")
                        onClicked: page.editor.brightnessStep = page.editor.brightnessStep + 1
                    }
                }
            }
        }
        SettingRow {
            title: qsTr("暂停鼠标手势")
            description: qsTr("暂停后划词工具条也会关闭。在 Win顺 里输入“手势”可暂停或恢复")

            ToggleSwitch {
                dpr: page.dpr
                checked: page.editor.paused
                onToggled: (on) => page.editor.paused = on
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: qsTr("不用手势的程序")
        glyph: "ph:prohibit"

        SettingRow {
            id: leftAlone

            title: qsTr("这些程序里不用手势")
            description: qsTr("这些程序里鼠标按键和平常一样，角落和屏幕边也不触发（想让角落和屏幕边照常用，打开下一项）。在要排除的程序里，用手势、角落或快捷键做“这个程序里不用手势”，也能直接加进来")

            FlatButton {
                id: addExcluded
                objectName: "addExcludedButton"
                dpr: page.dpr
                glyph: "ph:plus"
                text: qsTr("添加程序")
                onClicked: page.programPicker.ask(addExcluded, page.editor.excluded, (name) => page.editor.addExcluded(name))
            }

            body: Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: page.editor.excluded

                    delegate: Chip {
                        required property string modelData

                        text: modelData
                        onRemoveClicked: page.editor.removeExcluded(modelData)
                    }
                }
                Text {
                    visible: page.editor.excluded.length === 0
                    height: 32
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("还没有")
                    color: Theme.faint
                    font.pixelSize: Theme.fontCaption
                }
            }
        }
        SettingRow { // GitHub #651
            objectName: "cornersInExcludedRow"
            title: qsTr("排除的程序里，角落和屏幕边照常用")
            description: qsTr("开着时，上面的程序只是鼠标按键不触发手势，推到角落、在屏幕边蹭或滚滚轮照常做事。比如 Photoshop 里右键留给它自己，贴着屏幕边调音量仍然可以")

            ToggleSwitch {
                objectName: "cornersInExcludedSwitch"
                dpr: page.dpr
                checked: page.editor.cornersInExcluded
                onToggled: (on) => page.editor.cornersInExcluded = on
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: qsTr("恢复")
        glyph: "ph:arrow-counter-clockwise"

        SettingRow {
            title: qsTr("恢复默认手势")
            description: page.confirming ? qsTr("所有手势、角落、屏幕边和滚轮都会改回刚装好时的样子，你加的会被清掉。确定吗？")
                                         : qsTr("把所有手势、角落、屏幕边和滚轮改回刚装好时的样子")

            FlatButton {
                visible: !page.confirming
                dpr: page.dpr
                text: qsTr("恢复默认…")
                onClicked: page.confirming = true
            }
            FlatButton {
                visible: page.confirming
                dpr: page.dpr
                text: qsTr("取消")
                onClicked: page.confirming = false
            }
            FlatButton {
                visible: page.confirming
                dpr: page.dpr
                highlighted: true
                text: qsTr("恢复默认")
                onClicked: {
                    page.editor.restoreDefaults()
                    page.confirming = false
                }
            }
        }
    }
}

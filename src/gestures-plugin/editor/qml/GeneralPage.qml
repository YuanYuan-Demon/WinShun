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
    property bool editingWorkflow: false
    property string workflowId: ""
    property string workflowName: ""
    property var workflowSteps: []
    property string workflowError: ""
    property int pythonStepIndex: -1
    readonly property var components: [
        { type: "selection", title: qsTr("获取选中文字") },
        { type: "literal", title: qsTr("文本常量") },
        { type: "trim", title: qsTr("去除首尾空白") },
        { type: "upper", title: qsTr("转大写") },
        { type: "lower", title: qsTr("转小写") },
        { type: "convertbase", title: qsTr("进制转换") },
        { type: "python", title: qsTr("执行 Python") },
        { type: "toast", title: qsTr("显示通知") },
        { type: "copy", title: qsTr("复制到剪贴板") }
    ]
    function editWorkflow(item) {
        workflowId = item ? item.id : ""
        workflowName = item ? item.name : ""
        workflowSteps = item ? JSON.parse(JSON.stringify(item.steps)) : []
        workflowError = ""
        editingWorkflow = true
    }
    function addStep(type) {
        if (workflowSteps.length >= 32)
            return
        const source = type === "selection" || type === "literal"
        const sink = type === "toast" || type === "copy"
        let input = "selection"
        for (let i = workflowSteps.length - 1; i >= 0; --i) {
            if (workflowSteps[i].output) {
                input = workflowSteps[i].output
                break
            }
        }
        workflowSteps = workflowSteps.concat([{ type: type, input: source ? "" : input,
            output: sink ? "" : type === "selection" ? "selection" : "result",
            text: type === "python" ? "# input_text 是当前输入变量\nresult = input_text" : "" }])
    }
    function openPythonEditor(index) {
        pythonCode.text = workflowSteps[index].text ?? ""
        editor.clearPythonPreview()
        pythonStepIndex = index
        editor.highlightPython(pythonCode.textDocument, Theme.page)
        pythonCode.forceActiveFocus()
    }
    function moveStep(index, offset) {
        const next = index + offset
        if (next < 0 || next >= workflowSteps.length)
            return
        const steps = workflowSteps.slice()
        const step = steps[index]
        steps[index] = steps[next]
        steps[next] = step
        workflowSteps = steps
    }
    property real dpr: Screen.devicePixelRatio
    property bool confirming: false // 恢复默认 asked once

    Window {
        id: pythonEditor
        objectName: "quickPanelPythonEditor"
        title: qsTr("Python 脚本编辑器")
        transientParent: page.Window.window
        modality: Qt.WindowModal
        flags: Qt.Dialog
        width: 820
        height: 740
        minimumWidth: 550
        minimumHeight: 620
        color: Theme.page
        visible: page.pythonStepIndex >= 0
        onClosing: page.pythonStepIndex = -1

        Column {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 10
            Text {
                id: pythonIntro
                width: parent.width
                text: qsTr("输入：input_text（字符串） · 输出：result（转换为字符串）")
                color: Theme.text
                font.pixelSize: Theme.fontBody
                wrapMode: Text.Wrap
            }
            Text {
                id: pythonHint
                width: parent.width
                text: qsTr("代码随动作保存。使用已安装的 Python 3，仅执行可信代码；脚本拥有当前用户权限。")
                color: Theme.subtext
                font.pixelSize: Theme.fontCaption
                wrapMode: Text.Wrap
            }
            Rectangle {
                width: parent.width
                height: Math.max(120, parent.height - pythonIntro.height - pythonHint.height - pythonTest.height - editorButtons.height - 40)
                color: "transparent"
                radius: Theme.controlRadius
                border.color: Theme.subtext
                clip: true
                Flickable {
                    id: codeScroll
                    anchors.fill: parent
                    anchors.margins: 8
                    contentWidth: Math.max(width, pythonCode.contentWidth + 16)
                    contentHeight: Math.max(height, pythonCode.contentHeight + 16)
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    TextEdit {
                        id: pythonCode
                        objectName: "quickPanelPythonCode"
                        width: Math.max(codeScroll.width, contentWidth + 8)
                        height: Math.max(codeScroll.height, contentHeight + 8)
                        color: Theme.text
                        font.family: "Consolas"
                        font.pixelSize: 14
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.NoWrap
                        selectByMouse: true
                        persistentSelection: true
                        Keys.onTabPressed: {
                            if (selectedText.length)
                                remove(selectionStart, selectionEnd)
                            insert(cursorPosition, "    ")
                        }
                        Keys.onReturnPressed: {
                            if (selectedText.length)
                                remove(selectionStart, selectionEnd)
                            const before = text.substring(0, cursorPosition)
                            const line = before.substring(before.lastIndexOf("\n") + 1)
                            const indent = (line.match(/^[ \t]*/) ?? [""])[0]
                            insert(cursorPosition, "\n" + indent + (line.trim().endsWith(":") ? "    " : ""))
                        }
                        Keys.onEnterPressed: event => { insert(cursorPosition, "\n"); event.accepted = true }
                        onCursorRectangleChanged: {
                            if (cursorRectangle.y < codeScroll.contentY)
                                codeScroll.contentY = cursorRectangle.y
                            else if (cursorRectangle.y + cursorRectangle.height > codeScroll.contentY + codeScroll.height)
                                codeScroll.contentY = cursorRectangle.y + cursorRectangle.height - codeScroll.height
                            if (cursorRectangle.x < codeScroll.contentX)
                                codeScroll.contentX = cursorRectangle.x
                            else if (cursorRectangle.x + cursorRectangle.width > codeScroll.contentX + codeScroll.width)
                                codeScroll.contentX = cursorRectangle.x + cursorRectangle.width - codeScroll.width
                        }
                    }
                }
            }
            Column {
                id: pythonTest
                width: parent.width
                spacing: 6
                Row {
                    width: parent.width
                    spacing: 10
                    Text {
                        text: qsTr("测试输入（input_text）")
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.text
                        font.pixelSize: Theme.fontBody
                    }
                    FlatButton {
                        objectName: "quickPanelPythonTest"
                        dpr: page.dpr
                        text: page.editor.pythonPreviewBusy ? qsTr("运行中…") : qsTr("运行测试")
                        glyph: "ph:play"
                        enabled: !page.editor.pythonPreviewBusy && pythonCode.text.trim().length > 0
                        onClicked: page.editor.runPythonPreview(pythonCode.text, pythonTestInput.text)
                    }
                }
                Rectangle {
                    width: parent.width
                    height: 54
                    radius: Theme.controlRadius
                    border.color: Theme.subtext
                    color: "transparent"
                    clip: true
                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 6
                        contentWidth: width
                        contentHeight: Math.max(height, pythonTestInput.contentHeight)
                        clip: true
                        TextEdit {
                            id: pythonTestInput
                            objectName: "quickPanelPythonTestInput"
                            width: parent.width
                            height: Math.max(contentHeight, 42)
                            text: "12345"
                            color: Theme.text
                            wrapMode: TextEdit.Wrap
                            textFormat: TextEdit.PlainText
                            selectByMouse: true
                            font.family: "Consolas"
                            font.pixelSize: 13
                        }
                    }
                }
                Text {
                    width: parent.width
                    color: page.editor.pythonPreview.error ? Theme.danger : Theme.subtext
                    font.pixelSize: Theme.fontCaption
                    text: page.editor.pythonPreviewBusy ? qsTr("正在执行 Python（最长 30 秒）")
                        : page.editor.pythonPreview.elapsedMs !== undefined
                            ? (page.editor.pythonPreview.ok ? qsTr("成功") : qsTr("失败")) + " · " + page.editor.pythonPreview.elapsedMs + " ms"
                            : qsTr("测试结果、输出及异常堆栈")
                }
                Rectangle {
                    width: parent.width
                    height: 112
                    radius: Theme.controlRadius
                    border.color: Theme.subtext
                    color: "transparent"
                    clip: true
                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 6
                        contentWidth: width
                        contentHeight: Math.max(height, pythonOutput.contentHeight + 4)
                        clip: true
                        TextEdit {
                            id: pythonOutput
                            objectName: "quickPanelPythonTestOutput"
                            width: parent.width
                            height: Math.max(contentHeight, 100)
                            readOnly: true
                            selectByMouse: true
                            textFormat: TextEdit.PlainText
                            wrapMode: TextEdit.Wrap
                            color: Theme.text
                            font.family: "Consolas"
                            font.pixelSize: 13
                            text: {
                                const preview = page.editor.pythonPreview
                                let sections = []
                                if (preview.ok === true)
                                    sections.push("[result]\n" + (preview.result ?? ""))
                                if (preview.log)
                                    sections.push(preview.log)
                                if (preview.error)
                                    sections.push("[error]\n" + preview.error)
                                return sections.join("\n\n")
                            }
                        }
                    }
                }
            }
            Row {
                id: editorButtons
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.subtext
                    font.pixelSize: Theme.fontCaption
                    text: qsTr("行 %1 · 列 %2").arg(pythonCode.text.substring(0, pythonCode.cursorPosition).split("\n").length)
                        .arg(pythonCode.cursorPosition - pythonCode.text.lastIndexOf("\n", Math.max(-1, pythonCode.cursorPosition - 1)))
                }
                FlatButton {
                    dpr: page.dpr
                    text: qsTr("保存代码")
                    highlighted: true
                    enabled: pythonCode.text.trim().length > 0 && pythonCode.text.length <= 65536
                    onClicked: {
                        const index = page.pythonStepIndex
                        if (index >= 0 && index < page.workflowSteps.length)
                            page.workflowSteps[index].text = pythonCode.text
                        page.pythonStepIndex = -1
                    }
                }
                FlatButton {
                    dpr: page.dpr
                    text: qsTr("取消")
                    onClicked: page.pythonStepIndex = -1
                }
            }
        }
    }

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
            title: qsTr("独立动作库")
            description: qsTr("动作独立保存，可在快捷面板、手势或快捷键的动作选择器中复用。通过组件与变量组合执行步骤。")

            body: Column {
                width: parent.width
                spacing: 8
                Repeater {
                    model: {
                        const saved = page.editor.actionLibrary
                        return page.editor.workflowItems()
                    }
                    delegate: Row {
                        id: savedRow
                        required property var modelData
                        width: parent.width
                        spacing: 8
                        ActionButton {
                            width: Math.max(120, savedRow.width - removeButton.width - 8)
                            text: savedRow.modelData.name
                            icon: "ph:list"
                            dpr: page.dpr
                            onClicked: page.editWorkflow(savedRow.modelData)
                        }
                        FlatButton {
                            id: removeButton
                            dpr: page.dpr
                            text: qsTr("删除")
                            onClicked: page.workflowError = page.editor.deleteWorkflow(savedRow.modelData.id)
                        }
                    }
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    FlatButton {
                        text: qsTr("新建动作")
                        dpr: page.dpr
                        onClicked: page.editWorkflow(null)
                    }
                    FlatButton {
                        text: qsTr("进制转换示例")
                        dpr: page.dpr
                        onClicked: {
                            page.editWorkflow(null)
                            page.workflowName = qsTr("进制转换")
                            page.addStep("selection")
                            page.addStep("convertbase")
                            page.addStep("toast")
                        }
                    }
                }
                Column {
                    width: parent.width
                    visible: page.editingWorkflow
                    spacing: 8
                    Text {
                        text: qsTr("动作名称")
                        color: Theme.subtext
                        font.pixelSize: Theme.fontCaption
                    }
                    Rectangle {
                        width: parent.width
                        height: 32
                        radius: Theme.controlRadius
                        color: "transparent"
                        border.color: Theme.subtext
                        TextInput {
                            anchors.fill: parent
                            anchors.margins: 6
                            text: page.workflowName
                            color: Theme.text
                            font.pixelSize: Theme.fontBody
                            selectByMouse: true
                            clip: true
                            onTextEdited: page.workflowName = text
                        }
                    }
                    Text {
                        text: qsTr("添加组件")
                        color: Theme.subtext
                        font.pixelSize: Theme.fontCaption
                    }
                    Flow {
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: page.components
                            delegate: FlatButton {
                                required property var modelData
                                dpr: page.dpr
                                text: modelData.title
                                enabled: page.workflowSteps.length < 32
                                onClicked: page.addStep(modelData.type)
                            }
                        }
                    }
                    Repeater {
                        model: page.workflowSteps
                        delegate: Column {
                            id: stepRow
                            required property var modelData
                            required property int index
                            readonly property bool source: modelData.type === "selection" || modelData.type === "literal"
                            readonly property bool sink: modelData.type === "toast" || modelData.type === "copy"
                            width: parent.width
                            spacing: 4
                            Row {
                                width: parent.width
                                spacing: 6
                                Text {
                                    width: Math.max(80, parent.width - stepTools.width - 6)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: String(stepRow.index + 1) + ". " + (page.components.find(c => c.type === stepRow.modelData.type)?.title ?? stepRow.modelData.type)
                                    color: Theme.text
                                    font.pixelSize: Theme.fontBody
                                    elide: Text.ElideRight
                                }
                                Row {
                                    id: stepTools
                                    spacing: 4
                                    FlatButton {
                                        dpr: page.dpr
                                        glyph: "ph:arrow-up"
                                        enabled: stepRow.index > 0
                                        onClicked: page.moveStep(stepRow.index, -1)
                                    }
                                    FlatButton {
                                        dpr: page.dpr
                                        glyph: "ph:arrow-down"
                                        enabled: stepRow.index + 1 < page.workflowSteps.length
                                        onClicked: page.moveStep(stepRow.index, 1)
                                    }
                                    FlatButton {
                                        dpr: page.dpr
                                        text: qsTr("移除")
                                        onClicked: page.workflowSteps = page.workflowSteps.filter((s, i) => i !== stepRow.index)
                                    }
                                }
                            }
                            Row {
                                width: parent.width
                                spacing: 8
                                visible: !stepRow.source
                                Text {
                                    width: 64
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("输入变量")
                                    color: Theme.subtext
                                    font.pixelSize: Theme.fontCaption
                                }
                                Rectangle {
                                    width: Math.max(80, parent.width - 72)
                                    height: 28
                                    radius: Theme.controlRadius
                                    color: "transparent"
                                    border.color: Theme.subtext
                                    TextInput {
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        text: stepRow.modelData.input ?? ""
                                        color: Theme.text
                                        font.pixelSize: Theme.fontBody
                                        selectByMouse: true
                                        clip: true
                                        onTextEdited: stepRow.modelData.input = text
                                    }
                                }
                            }
                            Row {
                                width: parent.width
                                spacing: 8
                                visible: !stepRow.sink
                                Text {
                                    width: 64
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: qsTr("输出变量")
                                    color: Theme.subtext
                                    font.pixelSize: Theme.fontCaption
                                }
                                Rectangle {
                                    width: Math.max(80, parent.width - 72)
                                    height: 28
                                    radius: Theme.controlRadius
                                    color: "transparent"
                                    border.color: Theme.subtext
                                    TextInput {
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        text: stepRow.modelData.output ?? ""
                                        color: Theme.text
                                        font.pixelSize: Theme.fontBody
                                        selectByMouse: true
                                        clip: true
                                        onTextEdited: stepRow.modelData.output = text
                                    }
                                }
                            }
                            FlatButton {
                                visible: stepRow.modelData.type === "python"
                                dpr: page.dpr
                                glyph: "ph:code"
                                text: qsTr("编辑 Python 代码…")
                                onClicked: page.openPythonEditor(stepRow.index)
                            }
                            Rectangle {
                                visible: stepRow.modelData.type === "literal"
                                width: parent.width
                                height: 32
                                radius: Theme.controlRadius
                                color: "transparent"
                                border.color: Theme.subtext
                                TextInput {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    text: stepRow.modelData.text ?? ""
                                    color: Theme.text
                                    font.pixelSize: Theme.fontBody
                                    selectByMouse: true
                                    clip: true
                                    onTextEdited: stepRow.modelData.text = text
                                }
                            }
                        }
                    }
                    Row {
                        spacing: 8
                        FlatButton {
                            text: qsTr("保存动作")
                            highlighted: true
                            dpr: page.dpr
                            enabled: page.workflowName.trim().length > 0 && page.workflowSteps.length > 0
                            onClicked: {
                                page.workflowError = page.editor.saveWorkflow(page.workflowId, page.workflowName, page.workflowSteps)
                                if (!page.workflowError)
                                    page.editingWorkflow = false
                            }
                        }
                        FlatButton {
                            text: qsTr("取消")
                            dpr: page.dpr
                            onClicked: {
                                page.editingWorkflow = false
                                page.workflowError = ""
                            }
                        }
                    }
                }
                Text {
                    visible: page.workflowError.length > 0
                    width: parent.width
                    text: page.workflowError
                    color: Theme.danger
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontCaption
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

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import XMF

// Flashing console: single-screen workbench in the spirit of professional
// desktop flash tools. Partition table on the left, live log on the right,
// guide/firmware staging and action bar underneath.
Item {
    id: page

    signal openMode(string modeId)
    signal openPage(string key)

    property var rows: []
    property string search: ""
    property string selectedFile: ""
    property int pendingRow: -1
    property int rowsRevision: 0
    property bool autoReboot: true
    property bool protectPartitions: false
    property bool keepData: false
    property bool readInfo: true
    property bool confirmErase: false
    property bool preflightOpen: false
    property string preflightAction: "write"
    property bool preflightScanning: false
    property string lastAutoModeKey: ""

    function autoModeId() {
        const mode = String(App.deviceMode.mode || "")
        const platform = String(App.deviceMode.platform || "qcom")
        if (mode === "fastboot") return "fastboot:" + platform
        if (mode === "sideload") return "recovery:" + platform
        if (mode === "edl9008") return "qcom-edl"
        if (mode === "mtk-brom") return "spflash"
        if (mode === "sprd-fdl") return "spdflash"
        if (mode === "rk-maskrom") return "rkdevtool"
        if (mode === "aw-fel") return "phoenixsuit"
        if (mode === "amlogic-burn") return "amlogic-burn"
        return ""
    }

    function maybeAutoMode() {
        if (!page.visible || !App.settings.get("ui/autoSwitchMode", true))
            return
        if (page.activeTask || page.preflightOpen)
            return
        const id = page.autoModeId()
        if (id === "" || id === page.lastAutoModeKey)
            return
        page.lastAutoModeKey = id
        Qt.callLater(function() { if (page.visible) page.openMode(id) })
    }

    Component.onCompleted: Qt.callLater(page.maybeAutoMode)

    Connections {
        target: App
        function onDeviceModeChanged() { page.maybeAutoMode() }
    }

    readonly property var preflightRows: page.buildPreflight()

    function deviceMap() {
        if (App.fastbootDevices.length > 0) return App.fastbootDevices[0]
        if (App.adbDevices.length > 0) return App.adbDevices[0]
        return ({})
    }

    function buildPreflight() {
        const dev = page.deviceMap()
        const mode = App.deviceMode || ({})
        const info = App.deviceInfo || ({})
        const port = App.flashPorts.length > 0 ? App.flashPorts[0] : ({})
        const model = String(dev.model || dev.product || info.model || info.brand || "—")
        const serialText = String(dev.serial || info.serial || "—")
        const driver = String(App.driverSummaryText() || "未检测")
        const portText = App.flashPorts.length > 0
            ? (String(port.label || port.portName || "USB") + " · " + App.flashPorts.length + " 个端口")
            : "未发现刷机端口"
        const imageText = page.selectedFile.length > 0 ? page.selectedFile : "未选择刷机包"
        return [
            { k: "设备连接", v: dev.serial ? "已连接" : "未检测到设备", ok: !!dev.serial },
            { k: "设备型号", v: model, ok: !!dev.serial },
            { k: "序列号", v: serialText, ok: !!dev.serial },
            { k: "工作模式", v: String(mode.label || "未检测"), ok: String(mode.mode || "none") !== "none" },
            { k: "USB 端口", v: portText, ok: App.flashPorts.length > 0 },
            { k: "驱动状态", v: driver, ok: driver.indexOf("未") !== 0 },
            { k: "分区表", v: page.rows.length + " 个分区" + (page.rows.length > 0 ? " · 已读取" : " · 未读取"), ok: page.rows.length > 0 },
            { k: "已选分区", v: page.selectedRows.length + " 个", ok: page.selectedRows.length > 0 },
            { k: "镜像 / 刷机包", v: imageText, ok: page.selectedFile.length > 0 },
            { k: "引导文件", v: App.guideFile.length > 0 ? App.guideFile : "未选择（可选）", ok: true },
            { k: "权限", v: App.admin ? "管理员" : "普通用户 · 部分操作可能失败", ok: App.admin }
        ]
    }

    function openPreflight(action) {
        preflightAction = action
        preflightOpen = true
        preflightScanning = true
        App.refreshDevices()
        App.scanPorts()
        App.refreshDeviceMode()
        scanTimer.restart()
    }

    function confirmPreflight() {
        preflightOpen = false
        if (preflightAction === "write") doWrite()
        else if (preflightAction === "erase") doErase()
    }

    readonly property var activeTask: App.activeTasks.length > 0 ? App.activeTasks[0] : null
    // rowsRevision is bumped on in-place row changes. selectedRows/allSelected
    // re-evaluate on it; filteredRows deliberately does NOT depend on it, so
    // the ListView model array stays the same and scroll position is preserved.
    readonly property var selectedRows: {
        page.rowsRevision
        return rows.filter(function(r) { return r.selected })
    }
    readonly property bool allSelected: {
        page.rowsRevision
        return rows.length > 0 && selectedRows.length === rows.length
    }
    readonly property var filteredRows: rows.filter(function(r) {
        return search.length === 0 || String(r.name).toLowerCase().indexOf(search.toLowerCase()) >= 0
    })

    function updateRow(index, patch) {
        if (index < 0 || index >= rows.length)
            return
        // Mutate the existing row object: filteredRows (the ListView model)
        // holds references to these objects, so replacing rows[index] would
        // leave modelData stale (checkbox/file text would never update).
        for (const k in patch)
            rows[index][k] = patch[k]
        rowsRevision += 1
    }

    function rowIndexById(id) {
        for (let i = 0; i < rows.length; ++i)
            if (rows[i].id === id)
                return i
        return -1
    }

    function rowById(id) {
        const i = rowIndexById(id)
        return i >= 0 ? rows[i] : null
    }

    function toggleRowById(id) {
        const i = rowIndexById(id)
        if (i >= 0)
            toggleRow(i)
    }

    function chooseImageById(id) {
        const i = rowIndexById(id)
        if (i >= 0)
            chooseImage(i)
    }

    function setAllSelected(value) {
        for (let i = 0; i < rows.length; ++i)
            rows[i].selected = value
        rowsRevision += 1
    }

    function toggleRow(index) {
        if (index < 0 || index >= rows.length)
            return
        rows[index].selected = !rows[index].selected
        rowsRevision += 1
    }

    function taskSpeedText() {
        if (!page.activeTask)
            return "0.0 MB/s"
        const m = String(page.activeTask.status || "").match(/([0-9.]+)\s*MB\/s/)
        return m ? (m[1] + " MB/s") : "—"
    }

    function serial() {
        if (App.fastbootDevices.length > 0)
            return String(App.fastbootDevices[0].serial || "")
        if (App.adbDevices.length > 0)
            return String(App.adbDevices[0].serial || "")
        return ""
    }

    function readPartitions() {
        selectedFile = ""
        let result = null
        if (App.fastbootDevices.length > 0)
            result = App.workspace.loadFastbootPartitions(serial())
        else if (App.adbDevices.length > 0)
            result = App.workspace.loadAdbPartitions(serial())
        else {
            App.notify("warning", "未连接设备：请让设备进入 Fastboot 或开启 ADB 调试")
            return
        }
        if (!result || !result.ok) {
            App.notify("error", result && result.error ? result.error : "读取分区表失败")
            return
        }
        const list = []
        for (let i = 0; i < (result.partitions || []).length; ++i) {
            const p = result.partitions[i]
            list.push({
                id: "p" + i,
                name: String(p.name || ""),
                sizeText: String(p.sizeText || ""),
                address: String(p.address || ""),
                size: Number(p.size || 0),
                file: "",
                selected: false
            })
        }
        rows = list
        rowsRevision += 1
        App.notify("success", "已读取 " + list.length + " 个分区")
    }

    function chooseImage(index) {
        pendingRow = index
        imgDialog.open()
    }

    function openTool(id) {
        toolSheet.open(App.toolInfo(id))
    }

    function writeSelected() {
        const chosen = rows.filter(function(r) { return r.selected && r.file.length > 0 })
        if (chosen.length === 0) {
            App.notify("warning", "请先勾选分区，并双击「文件路径」选择要写入的镜像")
            return
        }
        if (App.fastbootDevices.length === 0) {
            App.notify("warning", "写入分区需要 Fastboot 模式设备；9008/Recovery 请使用对应工作台")
            return
        }
        openPreflight("write")
    }

    function doWrite() {
        const chosen = rows.filter(function(r) { return r.selected && r.file.length > 0 })
        for (const row of chosen) {
            App.runTool("fastboot.flash", ({
                serial: serial(),
                partition: row.name,
                image: row.file
            }))
        }
        App.notify("info", "已提交 " + chosen.length + " 个分区的刷写任务")
    }

    function eraseSelected() {
        const chosen = rows.filter(function(r) { return r.selected })
        if (chosen.length === 0) {
            App.notify("warning", "请先勾选要擦除的分区")
            return
        }
        openPreflight("erase")
    }

    function doErase() {
        if (App.fastbootDevices.length === 0) {
            App.notify("warning", "擦除分区需要 Fastboot 模式设备")
            return
        }
        for (const row of rows.filter(function(r) { return r.selected }))
            App.runTool("fastboot.erase", ({ serial: serial(), partition: row.name, confirm: true }))
        App.notify("info", "已提交擦除任务")
    }

    Column {
        anchors.fill: parent
        anchors.topMargin: 6
        spacing: 6

        Row {
            width: parent.width
            height: Math.max(180, parent.height - guidePanel.height - 70)
            spacing: 0

            // ------------------------------------------------ partition area
            GlassSurface {
                width: parent.width - logPanel.width
                height: parent.height
                radius: 0
                title: App.translate("分区表", App.language)
                hint: page.rows.length > 0 ? page.rows.length + " 个分区 · " + page.selectedRows.length + " 已选" : "未读取"

                Column {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    Row {
                        width: parent.width
                        height: 28
                        spacing: 6

                        Rectangle {
                            width: parent.width - 246
                            height: 28
                            radius: Theme.r6
                            color: Theme.panelAlt
                            border.width: 1
                            border.color: Theme.borderStrong
                            TextField {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                placeholderText: App.translate("请输入分区名称筛选…", App.language)
                                color: Theme.text
                                font.pixelSize: Theme.fs(11)
                                background: null
                                selectByMouse: true
                                onTextChanged: page.search = text
                            }
                        }
                        AppButton {
                            text: App.translate("读分区表", App.language)
                            kind: 1
                            small: true
                            onClicked: page.readPartitions()
                        }
                        AppButton {
                            text: App.translate("检测", App.language)
                            kind: 2
                            small: true
                            onClicked: page.openPreflight("write")
                        }
                        AppButton {
                            text: App.translate("全部取消", App.language)
                            kind: 2
                            small: true
                            onClicked: page.setAllSelected(false)
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: Theme.divider }

                    Row {
                        width: parent.width
                        height: 20
                        Item {
                            width: 18; height: 18
                            anchors.verticalCenter: parent.verticalCenter
                            ModeCheckBox {
                                anchors.centerIn: parent
                                checked: page.allSelected
                                accentColor: Theme.accent
                                onToggled: function(value) { page.setAllSelected(value) }
                            }
                        }
                        Text { width: parent.width * 0.30; text: App.translate("分区", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                        Text { width: parent.width * 0.15; text: App.translate("大小", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                        Text { width: parent.width * 0.15; text: App.translate("操作", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                        Text { width: parent.width * 0.36; text: App.translate("文件路径（点击「选择…」或双击）", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                    }

                    Item {
                        width: parent.width
                        height: parent.height - 66

                        Column {
                            visible: page.rows.length === 0
                            width: parent.width
                            Repeater {
                                model: 12
                                delegate: Rectangle {
                                    width: parent ? parent.width : 0
                                    height: 26
                                    color: index % 2 === 1 ? Theme.alpha(Theme.panelAlt, 0.35) : "transparent"
                                }
                            }
                        }

                        ListView {
                            anchors.fill: parent
                            clip: true
                            model: page.filteredRows
                            spacing: 0
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                            delegate: Item {
                                width: ListView.view.width
                                height: 26
                                // Read row fields through revision-aware bindings.
                                // The model array itself is not replaced on
                                // selection/file edits, so ListView keeps its
                                // contentY and double-click works.
                                // Read from the source rows array by stable id:
                                // filteredRows/modelData can retain an older
                                // object after in-place edits, which made the
                                // checkbox stay visually unchecked.
                                property bool rowSelected: {
                                    page.rowsRevision
                                    const r = page.rowById(modelData.id)
                                    return r ? !!r.selected : false
                                }
                                property string rowFile: {
                                    page.rowsRevision
                                    const r = page.rowById(modelData.id)
                                    return r ? String(r.file || "") : ""
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    color: rowSel.containsMouse ? Theme.panelHover : (rowSelected ? Theme.accentSoft : "transparent")
                                }
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 1
                                    color: Theme.divider
                                }
                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 2
                                    Item {
                                        width: 18; height: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        ModeCheckBox {
                                            anchors.centerIn: parent
                                            checked: rowSelected
                                            accentColor: Theme.accent
                                            onToggled: page.toggleRowById(modelData.id)
                                        }
                                    }
                                    Text {
                                        width: parent.width * 0.30 - 18
                                        text: modelData.name
                                        color: Theme.text
                                        font.pixelSize: Theme.fs(11)
                                        elide: Text.ElideRight
                                        anchors.verticalCenter: parent.verticalCenter
                                        leftPadding: 6
                                    }
                                    Text {
                                        width: parent.width * 0.15
                                        text: modelData.sizeText
                                        color: Theme.textSub
                                        font.pixelSize: Theme.fs(10)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        width: parent.width * 0.15
                                        text: rowFile.length > 0 ? "已选择" : "选择…"
                                        color: rowFile.length > 0 ? Theme.success : Theme.accent
                                        font.pixelSize: Theme.fs(10)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        width: parent.width * 0.36
                                        text: rowFile.length > 0 ? rowFile : "点击选择镜像"
                                        color: rowFile.length > 0 ? Theme.text : Theme.textMuted
                                        font.pixelSize: Theme.fs(10)
                                        elide: Text.ElideMiddle
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                                MouseArea {
                                    id: rowSel
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.toggleRowById(modelData.id)
                                    onDoubleClicked: page.chooseImageById(modelData.id)
                                }
                                // Dedicated click target over the "选择…" cell.
                                // Relying on double-click alone was fragile (the
                                // first click also toggles selection), so a
                                // single click on 操作 always opens the picker.
                                MouseArea {
                                    x: parent.width * 0.45
                                    y: 0
                                    width: parent.width * 0.15
                                    height: parent.height
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.chooseImageById(modelData.id)
                                }
                            }
                        }

                        Row {
                            visible: page.rows.length === 0
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: 10
                            spacing: 10

                            IconImage {
                                name: "usb"
                                size: 16
                                tint: Theme.textMuted
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Column {
                                spacing: 1
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    text: App.translate("未读取分区表", App.language)
                                    color: Theme.text
                                    font.pixelSize: Theme.fs(12)
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: App.translate("连接 Fastboot 或开启 ADB 调试后读取；也可把固件 / 镜像拖入本页。", App.language)
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fs(10)
                                }
                            }
                            Item { width: Math.max(0, parent.width - 620); height: 1 }
                            AppButton {
                                text: App.translate("读分区表", App.language)
                                kind: 1
                                small: true
                                anchors.verticalCenter: parent.verticalCenter
                                onClicked: page.readPartitions()
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------- log panel
            GlassSurface {
                id: logPanel
                width: Math.max(280, Math.min(420, parent.width * 0.28))
                height: parent.height
                radius: 0
                title: App.translate("执行日志", App.language)
                hint: (App.deviceDetecting ? "正在检测设备" : (App.deviceMode.label || "未检测到设备")) + " · " + logList.count + " 条"

                Column {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 4

                    ListView {
                        id: logList
                        width: parent.width
                        height: parent.height - 34
                        clip: true
                        model: App.logs
                        spacing: 1
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        onCountChanged: positionViewAtEnd()

                        delegate: Row {
                            width: logList.width
                            height: 20
                            spacing: 6
                            Text {
                                width: 62
                                text: model.time
                                color: Theme.textMuted
                                font.pixelSize: Theme.fs(9)
                                font.family: "Consolas"
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width - 70
                                text: model.message
                                color: model.level >= 3 ? Theme.danger : (model.level === 2 ? Theme.warning : Theme.textSub)
                                font.pixelSize: Theme.fs(10)
                                font.family: "Consolas"
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        height: 28
                        spacing: 6
                        AppButton {
                            text: App.translate("保存日志", App.language)
                            kind: 1
                            small: true
                            onClicked: saveLogDialog.open()
                        }
                        AppButton {
                            text: App.translate("清空", App.language)
                            kind: 2
                            small: true
                            onClicked: App.clearLogs()
                        }

                    }
                }
            }
        }

        // ------------------------------------------------ guide / firmware
        GlassSurface {
            id: guidePanel
            width: parent.width
            height: Math.max(150, Math.min(176, parent.height * 0.24))
            Behavior on height { NumberAnimation { duration: Theme.animations ? 180 : 0; easing.type: Easing.OutCubic } }
            title: App.translate("引导与固件", App.language)
            hint: App.translate("免授权引导文件 / 线刷包", App.language)

            Column {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                Row {
                    width: parent.width
                    height: 26
                    spacing: 6
                    Text { width: 70; text: App.translate("引导文件", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10); anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        width: parent.width - 330
                        height: 26
                        radius: Theme.r6
                        color: Theme.panelAlt
                        border.width: 1
                        border.color: Theme.borderStrong
                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            text: App.guideFile.length > 0 ? App.guideFile : "未选择（本地文件或引导包提取）"
                            color: App.guideFile.length > 0 ? Theme.text : Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            font.family: "Consolas"
                            elide: Text.ElideMiddle
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    AppButton { text: App.translate("浏览", App.language); kind: 1; small: true; onClicked: guideDialog.open() }
                    AppButton { text: App.translate("从引导包提取", App.language); kind: 1; small: true; onClicked: guideOverlay.visible = true }
                }

                Row {
                    width: parent.width
                    height: 26
                    spacing: 6
                    Text { width: 70; text: App.translate("线刷包", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10); anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        width: parent.width - 330
                        height: 26
                        radius: Theme.r6
                        color: Theme.panelAlt
                        border.width: 1
                        border.color: Theme.borderStrong
                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            text: page.selectedFile.length > 0 ? page.selectedFile : "选择 tgz / pac / img，或直接拖入窗口"
                            color: page.selectedFile.length > 0 ? Theme.text : Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            font.family: "Consolas"
                            elide: Text.ElideMiddle
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    AppButton { text: App.translate("浏览", App.language); kind: 1; small: true; onClicked: firmwareDialog.open() }
                    AppButton {
                        text: App.translate("一键刷写", App.language)
                        kind: 0
                        small: true
                        onClicked: page.openMode("miflash")
                    }
                }

                Row {
                    width: parent.width
                    height: 24
                    spacing: 16
                    AppCheckBox { text: App.translate("自动重启", App.language); checked: page.autoReboot; onToggled: page.autoReboot = checked }
                    AppCheckBox { text: App.translate("保护分区", App.language); checked: page.protectPartitions; onToggled: page.protectPartitions = checked }
                    AppCheckBox { text: App.translate("保数据", App.language); checked: page.keepData; onToggled: page.keepData = checked }
                    AppCheckBox { text: App.translate("读取信息", App.language); checked: page.readInfo; onToggled: page.readInfo = checked }
                    Item { width: Math.max(0, parent.width - 560); height: 1 }
                    AppButton {
                        text: App.translate("打开工具库", App.language)
                        kind: 2
                        small: true
                        onClicked: page.openPage("tools")
                    }
                }
            }
        }

        // -------------------------------------------------------- action bar
        Row {
            width: parent.width
            height: 34
            spacing: 6
            AppButton { text: App.translate("读分区表", App.language); kind: 1; small: true; onClicked: page.readPartitions() }
            AppButton { text: App.translate("读取分区", App.language); kind: 1; small: true; onClicked: page.openTool("adb.pull") }
            AppButton { text: App.translate("擦除分区", App.language); kind: 3; small: true; onClicked: page.eraseSelected() }
            AppButton { text: App.translate("写入分区", App.language); kind: 0; small: true; onClicked: page.writeSelected() }
            Item { width: Math.max(0, parent.width - 520); height: 1 }
            Text {
                text: page.activeTask ? (page.activeTask.title + " · " + page.activeTask.progress + "%")
                                      : App.translate("当前操作：无", App.language)
                color: Theme.textMuted
                font.pixelSize: Theme.fs(10)
                anchors.verticalCenter: parent.verticalCenter
                width: 220
                elide: Text.ElideRight
            }
            AppButton {
                text: App.translate("停止操作", App.language)
                kind: 2
                small: true
                enabled: App.activeTasks.length > 0
                onClicked: App.cancelAllTasks()
            }
        }

        // ---------------------------------------------------------- progress
        Row {
            width: parent.width
            height: 18
            spacing: 8
            Rectangle {
                width: parent.width - 210
                height: 8
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.panelAlt
                border.width: 1
                border.color: Theme.border
                Rectangle {
                    width: page.activeTask ? parent.width * page.activeTask.progress / 100 : 0
                    height: parent.height
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: Theme.durNormal; easing.type: Easing.OutCubic } }
                }
            }
            Text {
                text: page.activeTask ? page.activeTask.status : App.translate("就绪", App.language)
                color: Theme.textMuted
                font.pixelSize: Theme.fs(10)
                anchors.verticalCenter: parent.verticalCenter
                width: 110
                elide: Text.ElideRight
            }
            Text {
                text: page.taskSpeedText()
                color: Theme.textMuted
                font.pixelSize: Theme.fs(10)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // ------------------------------------------------------------ dialogs
    AppFileDialog {
        id: imgDialog
        title: App.translate("选择要写入的镜像", App.language)
        nameFilters: ["镜像文件 (*.img *.bin *.raw)", "所有文件 (*.*)"]
        onAccepted: {
            const path = String(selectedFile).replace(/^file:\/\/\//, "").replace(/\//g, "\\")
            if (page.pendingRow >= 0 && page.pendingRow < page.rows.length)
                page.updateRow(page.pendingRow, { file: path, selected: true })
        }
    }

    AppFileDialog {
        id: firmwareDialog
        title: App.translate("选择线刷包 / 固件", App.language)
        nameFilters: ["线刷包 (*.tgz *.tar.gz *.pac *.zip)", "所有文件 (*.*)"]
        onAccepted: page.selectedFile = String(selectedFile).replace(/^file:\/\/\//, "").replace(/\//g, "\\")
    }

    AppFileDialog {
        id: guideDialog
        title: App.translate("选择引导文件", App.language)
        nameFilters: ["引导文件 (*.elf *.mbn *.bin *.fdl *.devprg)", "所有文件 (*.*)"]
        onAccepted: App.guideFile = String(selectedFile).replace(/^file:\/\/\//, "").replace(/\//g, "\\")
    }

    AppFileDialog {
        id: saveLogDialog
        title: App.translate("保存日志", App.language)
        nameFilters: ["日志文件 (*.txt)"]
        onAccepted: App.saveLogs(String(selectedFile).replace(/^file:\/\/\//, "").replace(/\//g, "\\"))
    }

    Item {
        id: guideOverlay
        anchors.fill: parent
        visible: false
        z: 900

        Rectangle {
            anchors.fill: parent
            color: Theme.darkMode ? "#99000000" : "#66000000"
            MouseArea { anchors.fill: parent; onClicked: guideOverlay.visible = false }
        }

        GlassSurface {
            width: Math.min(760, parent.width - 60)
            height: 170
            anchors.centerIn: parent
            title: App.translate("从引导包提取（免授权引导文件）", App.language)

            GuideFilePanel {
                anchors.fill: parent
                anchors.margins: 8
                platform: ""
                onUseRequested: function(path, attribute) {
                    guideOverlay.visible = false
                    App.notify("info", "已选择引导文件：" + path)
                }
            }

            Item {
                anchors.top: parent.top
                anchors.right: parent.right
                width: 30; height: 30
                IconImage { anchors.centerIn: parent; name: "x"; size: 12; tint: Theme.textMuted }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: guideOverlay.visible = false }
            }
        }
    }

    Item {
        id: eraseConfirm
        anchors.fill: parent
        visible: false
        z: 950

        Rectangle {
            anchors.fill: parent
            color: Theme.darkMode ? "#99000000" : "#66000000"
            MouseArea { anchors.fill: parent; onClicked: eraseConfirm.visible = false }
        }

        GlassSurface {
            width: 420
            height: 150
            anchors.centerIn: parent
            title: App.translate("确认擦除分区", App.language)

            Column {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10
                Text {
                    width: parent.width
                    text: App.translate("将擦除已勾选的 ", App.language) + page.selectedRows.length + " 个分区，数据无法恢复。"
                    color: Theme.text
                    font.pixelSize: Theme.fs(12)
                    wrapMode: Text.Wrap
                }
                Row {
                    spacing: 8
                    AppButton { text: App.translate("取消", App.language); kind: 1; small: true; onClicked: eraseConfirm.visible = false }
                    AppButton { text: App.translate("确认擦除", App.language); kind: 3; small: true; onClicked: page.doErase() }
                }
            }
        }
    }

    ToolSheet { id: toolSheet; anchors.fill: parent }

    Timer {
        id: scanTimer
        interval: 1100
        onTriggered: page.preflightScanning = false
    }

    Rectangle {
        id: preflightOverlay
        anchors.fill: parent
        visible: page.preflightOpen
        color: "#000000"
        opacity: visible ? 0.55 : 0
        z: 500
        MouseArea { anchors.fill: parent; onClicked: {} }
    }

    Rectangle {
        id: preflightCard
        anchors.centerIn: parent
        visible: page.preflightOpen
        width: Math.min(parent.width - 56, 840)
        height: Math.min(parent.height - 56, 620)
        radius: 12
        color: Theme.panel
        border.width: 1
        border.color: Theme.borderStrong
        z: 501

        Column {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 10

            Row {
                width: parent.width
                height: 38
                Text {
                    text: page.preflightAction === "erase" ? "执行前检测 · 擦除分区" : "执行前检测 · 写入分区"
                    color: Theme.text
                    font.pixelSize: Theme.fs(17)
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                }
                Item { width: parent.width - 420; height: 1 }
                Text {
                    text: page.preflightScanning ? "正在检测…" : "检测完成"
                    color: page.preflightScanning ? Theme.accent : Theme.success
                    font.pixelSize: Theme.fs(11)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            Text {
                text: App.translate("先确认下面这些状态，再执行任务。任何一项不满足都可能中断刷机。", App.language)
                color: Theme.textSub
                font.pixelSize: Theme.fs(11)
            }

            Column {
                width: parent.width
                spacing: 0
                Repeater {
                    model: page.preflightRows
                    delegate: Item {
                        width: parent.width
                        height: 31
                        Rectangle {
                            anchors.fill: parent
                            color: index % 2 === 0 ? Theme.panelAlt : "transparent"
                            opacity: 0.45
                        }
                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8
                            Rectangle {
                                width: 7; height: 7; radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: modelData.ok ? Theme.success : Theme.danger
                            }
                            Text {
                                width: 112
                                text: modelData.k
                                color: Theme.textMuted
                                font.pixelSize: Theme.fs(10)
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                width: parent.width - 150
                                text: modelData.v
                                color: modelData.ok ? Theme.text : Theme.danger
                                font.pixelSize: Theme.fs(10)
                                elide: Text.ElideMiddle
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: 2 }

            Text {
                width: parent.width
                text: App.translate("注意：刷写/擦除会修改设备分区，请确认固件型号、槽位与电量，并提前备份数据。", App.language)
                color: Theme.warning
                font.pixelSize: Theme.fs(10)
                wrapMode: Text.WordWrap
            }

            Row {
                width: parent.width
                height: 34
                spacing: 10
                Item { width: parent.width - 430; height: 1 }
                AppButton {
                    text: App.translate("取消", App.language)
                    kind: 2
                    small: true
                    onClicked: page.preflightOpen = false
                }
                AppButton {
                    text: App.translate("重新检测", App.language)
                    kind: 1
                    small: true
                    onClicked: page.openPreflight(page.preflightAction)
                }
                AppButton {
                    text: App.translate("继续执行", App.language)
                    kind: 0
                    small: true
                    enabled: App.fastbootDevices.length > 0 && page.selectedRows.length > 0
                    onClicked: page.confirmPreflight()
                }
            }
        }
    }

    DropArea {
        anchors.fill: parent
        keys: ["urls"]
        onDropped: function(drop) {
            if (!drop.hasUrls)
                return
            const path = String(drop.urls[0]).replace(/^file:\/\/\//, "").replace(/\//g, "\\")
            page.selectedFile = path
            if (path.toLowerCase().endsWith(".img") || path.toLowerCase().endsWith(".bin")) {
                const result = App.workspace.loadGptImage(path)
                if (result && result.ok && result.partitions.length > 0) {
                    const list = []
                    for (let i = 0; i < result.partitions.length; ++i) {
                        const p = result.partitions[i]
                        list.push({ id: "p" + i, name: String(p.name || ""), sizeText: String(p.sizeText || ""),
                                    address: String(p.address || ""), size: Number(p.size || 0),
                                    file: "", selected: false })
                    }
                    page.rows = list
                    page.rowsRevision += 1
                }
            }
            drop.accept()
        }
    }
}

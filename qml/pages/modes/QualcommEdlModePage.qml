import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts
import XMF

Item {
    id: page
    signal backRequested()
    signal openPage(string key)

    readonly property color modeColor: Theme.accent
    Component.onCompleted: {
        // A read survives page navigation in the workspace; keep the fresh
        // page's busy state in sync instead of allowing a second 9008 task.
        if (App.workspace.qcomBusy)
            reading = true
    }
    property var partitions: []
    property var allPartitions: []
    property string tableSubtitle: ""
    property bool reading: false
    property bool lunCollapsed: false
    property string tableMode: "device"
    property int pendingRow: -1
    property string guideStorage: "AUTO"
    property string guideAuth: "NONE"
    property string guideModel: ""

    readonly property var edlPorts: {
        let out = []
        for (let i = 0; i < App.flashPorts.length; ++i) {
            const p = App.flashPorts[i]
            const t = (String(p.kind||"") + " " + String(p.description||"") + " "
                       + String(p.vidPid||"") + " " + String(p.chipLabel||"")).toLowerCase()
            if (t.indexOf("9008") >= 0 || t.indexOf("edl") >= 0
                    || t.indexOf("qualcomm") >= 0 || t.indexOf("05c6") >= 0)
                out.push(p)
        }
        return out
    }

    function openTool(toolId, extra) {
        if (page.reading) {
            App.notify("warning", "正在读取 GPT，请稍候或先取消")
            return
        }
        const preset = { programmer: App.guideFile }
        if (page.guideStorage !== "AUTO") preset.memory = page.guideStorage.toLowerCase()
        if (extra) for (const k in extra) preset[k] = extra[k]
        toolSheet.open(App.toolInfo(toolId), preset)
    }

    function applyLunView() {
        table.setPartitions(page.lunCollapsed ? [] : page.allPartitions)
    }

    function setTableMode(mode) {
        page.tableMode = mode
        if (mode === "device") page.readTable()
        else if (mode === "xml") xmlDialog.open()
        else page.openTool("qcom.flow.raw")
    }

    function readTable() {
        if (page.reading)
            return
        if (App.guideFile.length === 0) { App.notify("warning", "请先选择 Loader"); loaderDialog.open(); return }
        reading = true
        App.scanPorts()
        tableSubtitle = "正在读取 GPT…"
        frame.statusText = "正在读取 GPT…"; frame.statusKind = "busy"
        logBox.append("info", "9008：正在连接设备并读取 GPT…")
        const memory = page.guideStorage === "AUTO" ? "" : page.guideStorage.toLowerCase()
        // Runs on a worker thread; the page stays responsive and the result
        // arrives through onQcomPartitionsFinished below.
        App.workspace.loadQcomPartitionsAsync(App.guideFile, memory)
    }

    function finishReadTable(result) {
        reading = false
        if (!result || !result.ok) {
            const message = result && result.error ? result.error : "读取 GPT 失败"
            if (message.indexOf("已取消") >= 0) {
                logBox.append("warning", message)
                frame.statusText = "已取消读取"; frame.statusKind = "idle"
                tableSubtitle = "已取消读取"
                App.notify("info", "已取消 9008 读取")
                return
            }
            logBox.append("error", message)
            frame.statusText = "读取失败"; frame.statusKind = "error"
            tableSubtitle = "读取失败：" + message
            App.notify("error", message)
            return
        }
        partitions = result.partitions || []
        allPartitions = partitions
        lunCollapsed = false
        table.setPartitions(partitions)
        tableSubtitle = result.subtitle || ""
        frame.fwLoaded = true
        frame.statusText = "GPT 已读取 · " + partitions.length + " 个分区"
        frame.statusKind = "ready"
        logBox.append("success", "9008 GPT：" + tableSubtitle)
        App.notify("success", "已读取 " + partitions.length + " 个分区")
    }

    function loadXml(path) {
        const r = App.workspace.loadRawprogramXml(path)
        if (!r || !r.ok) { App.notify("error", r && r.error ? r.error : "XML 解析失败"); return }
        partitions = r.partitions || []
        allPartitions = partitions
        lunCollapsed = false
        table.setPartitions(partitions)
        tableSubtitle = r.subtitle || ""
        frame.fwLoaded = true
        frame.statusText = "XML 已加载 · " + partitions.length + " 个分区"
        logBox.append("success", "rawprogram XML：" + tableSubtitle)
    }

    function mapDirectory(dir) {
        const list = App.filesInDirectory(dir, "*.img;*.bin")
        let matched = 0
        for (let f = 0; f < list.length; ++f) {
            const file = list[f]
            const base = String(file.name || file.path).replace(/\.[^.]+$/, "")
            for (let i = 0; i < page.partitions.length; ++i) {
                const n = String(page.partitions[i].name)
                if (n === base || n === base.replace(/_[ab]$/, "")) {
                    table.setFile(i, file.path)
                    page.partitions[i].file = file.path
                    matched += 1
                    break
                }
            }
        }
        if (matched > 0) { logBox.append("success", "已匹配 " + matched + " 个镜像"); App.notify("success", "已匹配 " + matched + " 个分区") }
        else App.notify("warning", "目录中没有匹配的分区镜像")
    }

    function selectedNames() {
        const out = []
        for (let i = 0; i < partitions.length; ++i)
            if (partitions[i].checked) out.push(partitions[i].name)
        return out
    }

    function flashWithFiles() {
        const rows = page.partitions.filter(function(r) { return r.checked && String(r.file || "").length > 0 })
        if (rows.length === 0) { App.notify("warning", "请先勾选带镜像文件的分区"); return }
        for (const row of rows)
            App.runTool("qcom.flow.write", { programmer: App.guideFile,
                                             memory: page.guideStorage === "AUTO" ? "" : page.guideStorage.toLowerCase(),
                                             partition: row.name, input: row.file, confirm: true })
        logBox.append("info", "已提交 " + rows.length + " 个写入任务")
    }

    ModeFrame {
        id: frame
        anchors.fill: parent
        title: App.translate("Qualcomm 9008 深度刷机", App.language)
        subtitle: App.translate("Sahara + Firehose · GPT / 备份 / 恢复 / 写入", App.language)
        icon: "cpu"; tag: "EDL"; accentColor: page.modeColor
        firmwareLabel: "Loader"
        firmwarePlaceholder: "选择 Qualcomm Firehose programmer（.mbn / .elf / .bin）"
        fwPath: App.guideFile
        fwLoaded: App.guideFile.length > 0
        progress: page.reading ? 35 : (page.partitions.length > 0 ? 100 : 0)
        statusText: page.edlPorts.length > 0 ? (page.partitions.length > 0 ? "9008 就绪 · GPT 已读取" : "9008 已连接") : "未检测到 9008 端口"
        statusKind: page.edlPorts.length > 0 ? "ready" : "idle"
        deviceText: page.edlPorts.length > 0 ? "已连接" : "未连接"
        deviceKind: page.edlPorts.length > 0 ? "ok" : "idle"
        speedText: page.reading ? "读取中" : "—"
        deviceCode: page.edlPorts.length > 0 ? String(page.edlPorts[0].vidPid || page.edlPorts[0].portName || "9008") : "—"
        bootloaderText: "9008 / EDL"; slotText: "—"
        onBackRequested: page.backRequested()
        onBrowseRequested: loaderPicker.open()
        onLoadRequested: page.readTable()
        onReloadRequested: { App.scanPorts(); App.refreshDevices() }
        headerActions: [
            AppButton { text: App.translate("刷新端口", App.language); icon: "refresh-cw"; kind: 1; small: true; enabled: !page.reading; onClicked: { App.scanPorts(); App.refreshDevices() } },
            AppButton { text: App.translate("引导库", App.language); icon: "package"; kind: 1; small: true; enabled: !page.reading; onClicked: loaderPicker.open() },
            AppButton { text: App.translate("加载 XML", App.language); kind: 2; small: true; enabled: !page.reading; onClicked: xmlDialog.open() },
            AppButton { text: App.translate("选择镜像目录", App.language); icon: "folder-open"; kind: 1; small: true; enabled: !page.reading; onClicked: imageDirDialog.open() },
            AppButton { text: App.translate("刷入选中文件", App.language); icon: "upload"; kind: 0; small: true; enabled: !page.reading && page.partitions.length > 0; onClicked: page.flashWithFiles() },
            AppButton { text: page.reading ? App.translate("取消读取", App.language) : App.translate("读取 GPT", App.language); icon: page.reading ? "x" : "hard-drive"; kind: page.reading ? 2 : 0; small: true; onClicked: page.reading ? App.workspace.cancelQcomRead() : page.readTable() }
        ]

        RowLayout {
            anchors.fill: parent
            spacing: 12
            ModeCard {
                Layout.fillWidth: true; Layout.fillHeight: true
                title: App.translate("GPT 分区表", App.language); subtitle: page.tableSubtitle.length > 0 ? page.tableSubtitle : "尚未读取分区表"
                icon: "list-checks"; accentColor: page.modeColor
                actions: [ Text { visible: table.count > 0; text: table.selectedCount + " / " + table.count; color: Theme.accent; font.pixelSize: Theme.fs(10); font.family: "Consolas" } ]
                ColumnLayout {
                    anchors.fill: parent; spacing: 0
                    RowLayout {
                        Layout.fillWidth: true; Layout.preferredHeight: 24; spacing: 6
                        AppButton { text: page.lunCollapsed ? "▶ LUN 0 (" + page.allPartitions.length + ")" : "▼ LUN 0 (" + page.allPartitions.length + ")"; kind: 2; small: true; onClicked: { page.lunCollapsed = !page.lunCollapsed; page.applyLunView() } }
                        Item { Layout.fillWidth: true }
                        AppButton { text: App.translate("设备分区表", App.language); kind: page.tableMode === "device" ? 0 : 2; small: true; onClicked: page.setTableMode("device") }
                        AppButton { text: "XML"; kind: page.tableMode === "xml" ? 0 : 2; small: true; onClicked: page.setTableMode("xml") }
                        AppButton { text: App.translate("自定义地址", App.language); kind: page.tableMode === "custom" ? 0 : 2; small: true; onClicked: page.setTableMode("custom") }
                    }
                    ModePartitionTable {
                        id: table
                        Layout.fillWidth: true; Layout.fillHeight: true
                        checkable: true
                        columns: [
                            { label: "LUN", role: "lun", width: 45, mono: true },
                            { label: "#", role: "index", width: 35, mono: true },
                            { label: App.translate("分区", App.language), role: "name", flex: true },
                            { label: App.translate("起始扇区", App.language), role: "startSector", width: 100, mono: true },
                            { label: App.translate("大小", App.language), role: "size", width: 80, align: "right", mono: true },
                            { label: App.translate("文件", App.language), role: "file", width: 120, mono: true },
                            { label: App.translate("操作", App.language), role: "action", width: 72 }
                        ]
                        rowActionText: "选择文件"
                        emptyIcon: "hard-drive"; emptyTitle: "尚未读取 9008 分区表"
                        emptyText: "连接 9008，选择 Loader，然后点击“读取 GPT”。"
                        emptyActionText: "读取 GPT"
                        onEmptyAction: page.readTable()
                        onSelectionChanged: page.partitions = table.partitions
                        onRowAction: function(index) { page.pendingRow = index; imageDialog.open() }
                    }
                }
            }

            Flickable {
                Layout.preferredWidth: Math.max(300, Math.min(430, page.width * 0.27))
                Layout.fillHeight: true
                contentHeight: rightColumn.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                ColumnLayout {
                    id: rightColumn; width: parent.width; spacing: 12
                    ModeCard {
                        Layout.fillWidth: true; Layout.preferredHeight: 320
                        title: App.translate("9008 操作", App.language); icon: "flame"; accentColor: page.modeColor
                        ColumnLayout {
                            anchors.fill: parent; spacing: 6
                            AppButton { Layout.fillWidth: true; text: App.translate("备份选中分区", App.language); icon: "download"; kind: 1; small: true; enabled: !page.reading && page.partitions.length > 0; onClicked: page.openTool("qcom.flow.backup", { partitions: page.selectedNames().join(",") }) }
                            AppButton { Layout.fillWidth: true; text: App.translate("恢复分区", App.language); icon: "upload"; kind: 1; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.flow.restore") }
                            AppButton { Layout.fillWidth: true; text: App.translate("写入选中分区", App.language); icon: "flame"; kind: 0; small: true; enabled: !page.reading && page.partitions.length > 0; onClicked: page.openTool("qcom.flow.write", { partition: page.selectedNames().length > 0 ? page.selectedNames()[0] : "" }) }
                            AppButton { Layout.fillWidth: true; text: App.translate("擦除选中分区", App.language); icon: "zap"; kind: 3; small: true; enabled: !page.reading && page.partitions.length > 0; onClicked: eraseMenu.popup() }
                            AppButton { Layout.fillWidth: true; text: App.translate("重启设备", App.language); icon: "rotate-ccw"; kind: 2; small: true; enabled: !page.reading; onClicked: rebootMenu.popup() }
                            AppButton { Layout.fillWidth: true; text: App.translate("生成 rawprogram XML", App.language); icon: "file-code"; kind: 1; small: true; enabled: !page.reading && page.partitions.length > 0; onClicked: page.openTool("qcom.partitions.xml") }
                            AppButton { Layout.fillWidth: true; text: App.translate("读取分区表 / 导出 CSV", App.language); icon: "file-text"; kind: 2; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.flow.partitions") }
                        }
                    }
                    ModeCard {
                        Layout.fillWidth: true; Layout.preferredHeight: 260
                        title: App.translate("更多功能", App.language); icon: "wrench"; accentColor: page.modeColor
                        ColumnLayout {
                            anchors.fill: parent; spacing: 6
                            AppButton { Layout.fillWidth: true; text: App.translate("qedl 加载引导 / 读 GPT", App.language); icon: "terminal"; kind: 0; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.qedl.gpt") }
                            AppButton { Layout.fillWidth: true; text: App.translate("qedl 导出分区", App.language); icon: "download"; kind: 1; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.qedl.dump") }
                            AppButton { Layout.fillWidth: true; text: App.translate("脚本执行 / 命令控制台", App.language); icon: "terminal"; kind: 1; small: true; onClicked: page.openPage("cmd-console") }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                AppButton { Layout.fillWidth: true; text: App.translate("槽位 A", App.language); kind: 1; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.flow.slot", { slot: "a" }) }
                                AppButton { Layout.fillWidth: true; text: App.translate("槽位 B", App.language); kind: 1; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.flow.slot", { slot: "b" }) }
                            }
                            AppButton { Layout.fillWidth: true; text: App.translate("偏移读写 / 自定义地址", App.language); icon: "terminal"; kind: 2; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.flow.raw") }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                AppButton { Layout.fillWidth: true; text: App.translate("Sahara 握手", App.language); kind: 1; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.sahara.handshake") }
                                AppButton { Layout.fillWidth: true; text: App.translate("存储信息", App.language); kind: 1; small: true; enabled: !page.reading; onClicked: page.openTool("qcom.firehose.info") }
                            }
                        }
                    }
                    ModeLog { id: logBox; Layout.fillWidth: true; Layout.preferredHeight: 100 }
                }
            }
        }
    }

    Menu {
        id: eraseMenu
        MenuItem { text: App.translate("快速擦除（用户数据）", App.language); onTriggered: page.openTool("qcom.flow.wipe", { mode: "quick", confirm: true }) }
        MenuItem { text: App.translate("完整擦除（保护关键分区）", App.language); onTriggered: page.openTool("qcom.flow.wipe", { mode: "full", confirm: true }) }
    }
    Menu {
        id: rebootMenu
        MenuItem { text: App.translate("重启到系统", App.language); onTriggered: page.openTool("qcom.flow.reboot", { target: "system" }) }
        MenuItem { text: App.translate("重启到 Fastboot", App.language); onTriggered: page.openTool("qcom.flow.reboot", { target: "fastboot" }) }
        MenuItem { text: App.translate("重启到 Recovery", App.language); onTriggered: page.openTool("qcom.flow.reboot", { target: "recovery" }) }
        MenuItem { text: App.translate("重启到 9008", App.language); onTriggered: page.openTool("qcom.flow.reboot", { target: "9008" }) }
    }
    AppFileDialog {
        id: xmlDialog
        title: App.translate("选择 rawprogram XML", App.language)
        nameFilters: ["XML (*.xml)", "所有文件 (*.*)"]
        onAccepted: page.loadXml(String(selectedFile).replace(/^file:\/\/\//, "").replace(/\//g, "\\"))
    }
    AppFolderDialog {
        id: imageDirDialog
        title: App.translate("选择包含分区镜像的目录", App.language)
        onAccepted: page.mapDirectory(String(selectedFolder).replace(/^file:\/\/\//, "").replace(/\//g, "\\"))
    }
    AppFileDialog {
        id: imageDialog
        title: App.translate("选择该分区的镜像", App.language)
        nameFilters: ["镜像 (*.img *.bin *.raw)", "所有文件 (*.*)"]
        onAccepted: {
            const path = String(selectedFile).replace(/^file:\/\/\//, "").replace(/\//g, "\\")
            if (page.pendingRow >= 0) table.setFile(page.pendingRow, path)
        }
    }
    AppFileDialog {
        id: loaderDialog
        title: App.translate("选择 Qualcomm Firehose programmer", App.language)
        nameFilters: ["Loader (*.mbn *.elf *.bin *.devprg)", "所有文件 (*.*)"]
        onAccepted: {
            App.guideFile = String(selectedFile).replace(/^file:\/\/\//, "").replace(/\//g, "\\")
            frame.fwPath = App.guideFile
            frame.fwLoaded = true
        }
    }
    LoaderPicker {
        id: loaderPicker
        onLoaderChosen: function(path, storage, auth, model) {
            App.guideFile = path
            frame.fwPath = path
            frame.fwLoaded = true
            page.guideStorage = storage
            page.guideAuth = auth
            page.guideModel = model
            App.notify("success", "已选择 " + model + " · " + storage + " · " + auth)
        }
    }

    ToolSheet { id: toolSheet; anchors.fill: parent }
    Connections {
        target: App.workspace
        function onQcomPartitionsFinished(result) { page.finishReadTable(result) }
        function onQcomLog(level, message) { logBox.append(level, message) }
    }

}

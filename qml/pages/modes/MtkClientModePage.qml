import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import XMF

// MTKClient 工作台：BROM → DA → GPT，不依赖 scatter。
// 实际协议、exploit 和 DA 由外部 MTKClient 负责；本页只负责参数、确认和运行。
Item {
    id: page

    signal backRequested()

    readonly property color modeColor: Theme.accent
    property string backupDir: ""
    property string firmwareDir: ""
    property string partitionName: ""
    property string partitionFile: ""
    property string serialPort: ""

    function startTool(id, options) {
        const taskId = App.runTool(id, options || ({}))
        if (taskId <= 0) {
            App.notify("error", "任务启动失败")
            return
        }
        App.notify("info", "MTKClient 任务已提交，进度见任务面板")
    }

    function withPort(options) {
        const out = Object.assign({}, options || ({}))
        if (serialPort.length > 0)
            out.serialport = serialPort
        return out
    }

    function pathFromUrl(u) {
        return decodeURIComponent(String(u).replace(/^file:\/\/\//, "")).replace(/\//g, "\\")
    }

    PageHeader {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        title: App.translate("MTK Client", App.language)
        subtitle: App.translate("BROM / DA 深刷 · 不依赖 scatter · 由外部 MTKClient 执行", App.language)
        icon: "microchip"

        AppButton {
            text: App.translate("返回", App.language)
            icon: "arrow-left"
            kind: 1
            small: true
            onClicked: page.backRequested()
        }
        AppButton {
            text: App.translate("环境检查", App.language)
            icon: "terminal"
            kind: 2
            small: true
            onClicked: page.startTool("mtk.client.status")
        }
    }

    Flickable {
        anchors.fill: parent
        anchors.topMargin: 74
        contentWidth: width
        contentHeight: body.height + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: body
            x: 16
            y: 8
            width: parent.width - 32
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                GlassSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 252
                    title: App.translate("1 · 连接与识别", App.language)
                    hint: App.translate("BROM / PreLoader", App.language)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: App.translate("关机后按住音量键连接 USB，进入 BROM 或 PreLoader 模式。", App.language)
                            color: Theme.textSub
                            font.pixelSize: Theme.fs(11)
                            wrapMode: Text.Wrap
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            AppButton {
                                Layout.fillWidth: true
                                text: App.translate("检测 MTK 端口", App.language)
                                icon: "usb"
                                kind: 1
                                small: true
                                onClicked: page.startTool("mtk.ports.scan")
                            }
                            AppButton {
                                Layout.fillWidth: true
                                text: App.translate("读取分区表", App.language)
                                icon: "list-checks"
                                kind: 0
                                small: true
                                onClicked: page.startTool("mtk.client.printgpt", page.withPort({}))
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: App.translate("读取 GPT / PMT 由 MTKClient 完成，不需要 scatter.txt。", App.language)
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            wrapMode: Text.Wrap
                        }

                        TextField {
                            Layout.fillWidth: true
                            placeholderText: App.translate("串口（可选）：COM3 或 DETECT", App.language)
                            text: page.serialPort
                            selectByMouse: true
                            onTextEdited: page.serialPort = text
                            font.pixelSize: Theme.fs(10)
                            color: Theme.text
                            background: Rectangle {
                                radius: Theme.r6
                                color: Theme.panel
                                border.width: 1
                                border.color: Theme.border
                            }
                        }
                    }
                }

                GlassSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 252
                    title: App.translate("2 · 整机备份", App.language)
                    hint: App.translate("全部可读分区", App.language)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: page.backupDir.length > 0 ? page.backupDir
                                                             : App.translate("尚未选择备份目录", App.language)
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            elide: Text.ElideMiddle
                        }
                        AppButton {
                            Layout.fillWidth: true
                            text: App.translate("选择备份目录", App.language)
                            icon: "folder-open"
                            kind: 1
                            small: true
                            onClicked: backupDialog.open()
                        }
                        AppButton {
                            Layout.fillWidth: true
                            text: App.translate("备份全部分区", App.language)
                            icon: "download"
                            kind: 0
                            small: true
                            enabled: page.backupDir.length > 0
                            onClicked: page.startTool("mtk.client.backup", page.withPort({ directory: page.backupDir }))
                        }
                        Text {
                            Layout.fillWidth: true
                            text: App.translate("备份期间请保持设备和 USB 连接。", App.language)
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                GlassSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 230
                    title: App.translate("3 · 整目录刷入", App.language)
                    hint: App.translate("MTKClient wl", App.language)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: page.firmwareDir.length > 0 ? page.firmwareDir
                                                               : App.translate("选择一个包含分区镜像的目录", App.language)
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            elide: Text.ElideMiddle
                        }
                        AppButton {
                            Layout.fillWidth: true
                            text: App.translate("选择固件目录", App.language)
                            icon: "folder-open"
                            kind: 1
                            small: true
                            onClicked: firmwareDialog.open()
                        }
                        AppButton {
                            Layout.fillWidth: true
                            text: App.translate("刷入固件目录（覆盖）", App.language)
                            icon: "play"
                            kind: 0
                            small: true
                            enabled: page.firmwareDir.length > 0
                            onClicked: page.startTool("mtk.client.write_all",
                                                      page.withPort({ directory: page.firmwareDir, confirm: true }))
                        }
                        Text {
                            Layout.fillWidth: true
                            text: App.translate("会按目录内文件名写入对应分区；请先备份。", App.language)
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            wrapMode: Text.Wrap
                        }
                    }
                }

                GlassSurface {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 230
                    title: App.translate("单分区操作", App.language)
                    hint: App.translate("读 / 写 / 擦除", App.language)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6

                        TextField {
                            id: partitionField
                            Layout.fillWidth: true
                            placeholderText: App.translate("分区名，例如 boot / super / userdata", App.language)
                            text: page.partitionName
                            selectByMouse: true
                            onTextEdited: page.partitionName = text
                            font.pixelSize: Theme.fs(11)
                            color: Theme.text
                            background: Rectangle {
                                radius: Theme.r6
                                color: Theme.panel
                                border.width: 1
                                border.color: Theme.border
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: page.partitionFile.length > 0 ? page.partitionFile
                                                                 : App.translate("读/写需要一个镜像文件", App.language)
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            elide: Text.ElideMiddle
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            AppButton {
                                Layout.fillWidth: true
                                text: App.translate("选择镜像", App.language)
                                icon: "file"
                                kind: 1
                                small: true
                                onClicked: imageDialog.open()
                            }
                            AppButton {
                                Layout.fillWidth: true
                                text: App.translate("读取", App.language)
                                kind: 1
                                small: true
                                enabled: page.partitionName.length > 0 && page.partitionFile.length > 0
                                onClicked: page.startTool("mtk.client.read",
                                                          page.withPort({ partition: page.partitionName, output: page.partitionFile }))
                            }
                            AppButton {
                                Layout.fillWidth: true
                                text: App.translate("写入", App.language)
                                kind: 0
                                small: true
                                enabled: page.partitionName.length > 0 && page.partitionFile.length > 0
                                onClicked: page.startTool("mtk.client.write",
                                                          page.withPort({ partition: page.partitionName,
                                                            input: page.partitionFile, confirm: true }))
                            }
                            AppButton {
                                Layout.fillWidth: true
                                text: App.translate("擦除", App.language)
                                kind: 3
                                small: true
                                enabled: page.partitionName.length > 0
                                onClicked: page.startTool("mtk.client.erase",
                                                          page.withPort({ partition: page.partitionName, confirm: true }))
                            }
                        }
                    }
                }
            }

            GlassSurface {
                Layout.fillWidth: true
                Layout.preferredHeight: 190
                title: App.translate("运行日志", App.language)
                hint: App.translate("MTKClient 实时输出", App.language)

                ListView {
                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    model: App.logs
                    spacing: 2
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: Text {
                        width: ListView.view.width
                        text: (model.time ? model.time + "  " : "") + model.message
                        color: model.level === 3 ? Theme.danger
                               : (model.level === 2 ? Theme.warning
                                  : (model.level === 1 ? Theme.success : Theme.textSub))
                        font.pixelSize: Theme.fs(10)
                        font.family: "Consolas"
                        elide: Text.ElideRight
                    }
                    onCountChanged: positionViewAtEnd()
                }
            }

            Text {
                Layout.fillWidth: true
                text: App.translate("首次使用请确认 Python、UsbDk 和 MTK 串口驱动可用；任务卡住时会在 120 秒后超时。", App.language)
                color: Theme.textMuted
                font.pixelSize: Theme.fs(10)
                wrapMode: Text.Wrap
            }
        }
    }

    AppFolderDialog {
        id: backupDialog
        title: App.translate("选择 MTK 备份目录", App.language)
        onAccepted: page.backupDir = page.pathFromUrl(selectedFolder)
    }

    AppFolderDialog {
        id: firmwareDialog
        title: App.translate("选择 MTK 固件目录", App.language)
        onAccepted: page.firmwareDir = page.pathFromUrl(selectedFolder)
    }

    AppFileDialog {
        id: imageDialog
        title: App.translate("选择分区镜像", App.language)
        nameFilters: ["镜像 (*.img *.bin)", "所有文件 (*.*)"]
        onAccepted: page.partitionFile = page.pathFromUrl(selectedFile)
    }
}

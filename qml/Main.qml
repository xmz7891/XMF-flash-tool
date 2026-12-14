import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic
import XMF

// Instrument-style single-window shell:
// caption bar -> command menu bar -> icon rail + flashing console stack -> status bar.
Window {
    id: win
    width: 1180
    height: 760
    minimumWidth: 1040
    minimumHeight: 680
    visible: true
    visibility: Window.Windowed
    color: Theme.windowBg
    title: "XMF Flash Tool"
    flags: Qt.Window | Qt.FramelessWindowHint

    readonly property bool maximized: visibility === Window.Maximized
    property bool forceClose: false
    property bool updateDismissed: false
    property bool updateErrorDismissed: false
    property string pendingEmbeddedTool: ""
    property int navIndex: 0
    property string currentPage: "console"
    property bool noticeAccepted: false

    function updateUiScale() {
        Theme.uiScale = Math.max(0.84, Math.min(1.0,
            Math.min(width / 1180, height / 760)))
    }
    onWidthChanged: updateUiScale()
    onHeightChanged: updateUiScale()

    Component.onCompleted: {
        updateUiScale()
        if (Qt.application.arguments.indexOf("--screenshot") >= 0
                || Qt.application.arguments.indexOf("--demo") >= 0)
            noticeAccepted = true
        if (Theme.animations) {
            opacity = 0
            introFade.start()
        }
        const screenW = screen.width
        const screenH = screen.height
        const defaultW = Math.min(1180, Math.max(minimumWidth, screenW - 80))
        const defaultH = Math.min(760, Math.max(minimumHeight, screenH - 100))
        const savedW = Number(App.settings.get("ui/windowWidth", defaultW))
        const savedH = Number(App.settings.get("ui/windowHeight", defaultH))
        // Older builds could persist a screen-sized window; treat that as
        // "maximized" and start in a normal centered window instead.
        const looksFullscreen = savedW >= screenW - 20 || savedH >= screenH - 20
        width = Math.max(minimumWidth, Math.min(looksFullscreen ? defaultW : savedW, screenW - 40))
        height = Math.max(minimumHeight, Math.min(looksFullscreen ? defaultH : savedH, screenH - 60))
        const x = Number(App.settings.get("ui/windowX", -1))
        const y = Number(App.settings.get("ui/windowY", -1))
        if (!looksFullscreen && x >= 0 && y >= 0) {
            win.x = Math.max(0, Math.min(x, Math.max(0, screen.width - width)))
            win.y = Math.max(0, Math.min(y, Math.max(0, screen.height - height)))
        } else {
            win.x = Math.max(0, (screen.width - width) / 2)
            win.y = Math.max(0, (screen.height - height) / 2)
        }
        win.showNormal()
    }

    onClosing: function(close) {
        if (!noticeAccepted) {
            close.accepted = false
            return
        }
        if (!maximized) {
            App.settings.set("ui/windowWidth", width)
            App.settings.set("ui/windowHeight", height)
            App.settings.set("ui/windowX", x)
            App.settings.set("ui/windowY", y)
        }
        if (!forceClose && App.activeTasks.length > 0) {
            close.accepted = false
            exitConfirm.visible = true
        }
    }

    // ------------------------------------------------------------ navigation
    function pushPage(comp, props, key) {
        if (comp === null)
            return
        win.currentPage = key
        stack.push(pageHostComp, { "pageComp": comp, "pageProps": props || ({}) })
    }

    function pageComponent(key) {
        switch (key) {
        case "tools": return toolsComp
        case "android": return androidComp
        case "modes": return modesComp
        case "firmware": return firmwareComp
        case "batch": return batchComp
        case "logs": return logsComp
        case "official": return officialComp
        case "settings": return settingsComp
        case "cmd-console": return consolePageComp
        }
        return null
    }

    function openPageByKey(key) {
        if (stack.depth > 1) {
            if (win.currentPage === key)
                return
            win.currentPage = key
            stack.replace(pageHostComp, { "pageComp": pageComponent(key), "pageProps": ({}) })
            return
        }
        switch (key) {
        case "tools": pushPage(toolsComp, {}, key); break
        case "android": pushPage(androidComp, {}, key); break
        case "modes": pushPage(modesComp, {}, key); break
        case "firmware": pushPage(firmwareComp, {}, key); break
        case "batch": pushPage(batchComp, {}, key); break
        case "logs": pushPage(logsComp, {}, key); break
        case "official": pushPage(officialComp, {}, key); break
        case "settings": pushPage(settingsComp, {}, key); break
        case "cmd-console": pushPage(consolePageComp, {}, key); break
        }
    }

    function navigate(index) {
        navIndex = index
        if (index <= 1) {
            popToConsole()
            if (index === 1)
                Qt.callLater(console.readPartitions)
            return
        }
        const keys = ["console", "console", "tools", "android", "firmware",
                      "batch", "logs", "official", "settings", "cmd-console"]
        if (index < keys.length)
            openPageByKey(keys[index])
    }

    function popToConsole() {
        if (stack.depth > 1)
            stack.pop(null)
        win.currentPage = "console"
    }

    function openModePage(modeId) {
        switch (modeId) {
        case "miflash": pushPage(miflashComp, {}, "miflash"); break
        case "mtkclient": pushPage(mtkclientComp, {}, "mtkclient"); break
        case "spflash": pushPage(spflashComp, {}, "spflash"); break
        case "spdflash": pushPage(spdflashComp, {}, "spdflash"); break
        case "rkdevtool": pushPage(rkdevtoolComp, {}, "rkdevtool"); break
        case "phoenixsuit": pushPage(phoenixsuitComp, {}, "phoenixsuit"); break
        case "fastboot": pushPage(fastbootModeComp, { "platform": "qcom" }, "fastboot"); break
        case "recovery": pushPage(recoveryModeComp, { "platform": "qcom" }, "recovery"); break
        case "qcom-edl": pushPage(qcomEdlComp, {}, "qcom-edl"); break
        case "pro": pushPage(proComp, {}, "pro"); break
        case "amlogic-burn": pushPage(amlogicComp, {}, "amlogic"); break
        }
    }

    function openToolSheet(toolId) {
        popToConsole()
        Qt.callLater(function() { console.openTool(String(toolId)) })
    }

    function openFlashMode(modeId) {
        const id = String(modeId)
        if (id.indexOf("fastboot:") === 0) {
            pushPage(fastbootModeComp, { "platform": id.substring("fastboot:".length) }, "fastboot")
            return
        }
        if (id.indexOf("recovery:") === 0) {
            pushPage(recoveryModeComp, { "platform": id.substring("recovery:".length) }, "recovery")
            return
        }
        openModePage(id)
    }

    function openEmbeddedTool(toolId) {
        // Official tools now always open as a normal top-level window. Never
        // create a native child HWND: it would paint above QML and block the
        // mandatory notice / dialogs.
        if (!noticeAccepted) {
            pendingEmbeddedTool = toolId
            return
        }
        if (!App.officialTools.launch(toolId))
            App.notify("error", "无法启动官方工具：" + toolId)
        else
            App.notify("info", "已在新窗口打开官方工具")
    }

    function autoReadDevicePartitions() {
        popToConsole()
        Qt.callLater(console.readPartitions)
    }

    function pageLabel(key) {
        switch (key) {
        case "tools": return "工具库"
        case "android": return "安卓工具"
        case "modes": return "内置模式"
        case "firmware": return "固件资源"
        case "batch": return "批量任务"
        case "logs": return "日志"
        case "official": return "官方工具"
        case "settings": return "设置"
        case "cmd-console": return "命令控制台"
        case "miflash": return "MiFlash 工作台"
        case "mtkclient": return "MTK Client 工作台"
        case "spflash": return "SP Flash 工作台"
        case "spdflash": return "SPD Flash 工作台"
        case "rkdevtool": return "RKDevTool 工作台"
        case "phoenixsuit": return "PhoenixSuit 工作台"
        case "fastboot": return "Fastboot 工作台"
        case "recovery": return "Recovery 工作台"
        case "qcom-edl": return "Qualcomm 9008 工作台"
        case "pro": return "专业工作台"
        case "amlogic": return "Amlogic USB Burning 工作台"
        case "embedded": return "官方工具"
        }
        return key
    }

    function toggleMaximize() {
        if (visibility === Window.Maximized)
            showNormal()
        else
            showMaximized()
    }

    // -------------------------------------------------------------- shell
    Rectangle {
        id: shell
        anchors.fill: parent
        radius: maximized ? 0 : 6
        color: Theme.windowBg
        border.width: 1
        border.color: Theme.windowBorder
        clip: true

        Column {
            anchors.fill: parent

            Item {
                id: titleBar
                width: parent.width
                height: 34

                Rectangle {
                    anchors.fill: parent
                    color: Theme.sectionBg
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: win.startSystemMove()
                    onDoubleClicked: win.toggleMaximize()
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 20; height: 20
                        radius: 4
                        clip: true
                        color: "transparent"
                        Image {
                            anchors.fill: parent
                            source: "qrc:/images/xmf_icon.png"
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                        }
                    }
                    Text {
                        text: "XMF Flash Tool"
                        color: Theme.sectionText
                        font.pixelSize: Theme.fs(12)
                        font.weight: Font.DemiBold
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: "v" + App.version
                        color: Theme.sectionMuted
                        font.pixelSize: Theme.fs(10)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Rectangle {
                        visible: App.admin
                        width: 44; height: 15
                        radius: 2
                        color: Theme.alpha(Theme.warning, 0.16)
                        Text {
                            anchors.centerIn: parent
                            text: App.translate("管理员", App.language)
                            color: Theme.warning
                            font.pixelSize: Theme.fs(9)
                        }
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 0

                    WindowButton { kind: 0; implicitHeight: 30; implicitWidth: 42; onClicked: win.showMinimized() }
                    WindowButton { kind: 1; implicitHeight: 30; implicitWidth: 42; onClicked: win.toggleMaximize() }
                    WindowButton { kind: 2; implicitHeight: 30; implicitWidth: 42; onClicked: win.close() }
                }
            }

            Item {
                id: menuBar
                width: parent.width
                height: 38

                Rectangle {
                    anchors.fill: parent
                    color: Theme.sectionBg
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: "#1F1E1A"
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    AppButton { text: App.translate("功能 ▾", App.language); kind: 2; small: true; onDark: true; onClicked: funcMenu.popup() }
                    AppButton { text: App.translate("通用功能 ▾", App.language); kind: 2; small: true; onDark: true; onClicked: commonMenu.popup() }
                    AppButton { text: App.translate("高级功能 ▾", App.language); kind: 2; small: true; onDark: true; onClicked: advancedMenu.popup() }
                    AppButton { text: App.translate("其他功能 ▾", App.language); kind: 2; small: true; onDark: true; onClicked: otherMenu.popup() }
                    AppButton { text: App.translate("辅助功能 ▾", App.language); kind: 2; small: true; onDark: true; onClicked: helpMenu.popup() }
                }

                AppMenu {
                    id: funcMenu
                    AppMenuItem { text: App.translate("刷机台", App.language); onTriggered: win.popToConsole() }
                    AppMenuSeparator { }
                    AppMenuItem { text: App.translate("工具库", App.language); onTriggered: win.openPageByKey("tools") }
                    AppMenuItem { text: App.translate("安卓工具（Root / ADB / 玩机）", App.language); onTriggered: win.openPageByKey("android") }
                    AppMenuItem { text: App.translate("固件资源", App.language); onTriggered: win.openPageByKey("firmware") }
                    AppMenuItem { text: App.translate("批量任务", App.language); onTriggered: win.openPageByKey("batch") }
                    AppMenuItem { text: App.translate("日志", App.language); onTriggered: win.openPageByKey("logs") }
                    AppMenuItem { text: App.translate("官方工具", App.language); onTriggered: win.openPageByKey("official") }
                    AppMenuItem { text: App.translate("命令控制台", App.language); onTriggered: win.openPageByKey("cmd-console") }
                    AppMenuItem { text: App.translate("设置", App.language); onTriggered: win.openPageByKey("settings") }
                }
                AppMenu {
                    id: commonMenu
                    AppMenuItem { text: App.translate("读取分区表", App.language); onTriggered: { win.popToConsole(); Qt.callLater(console.readPartitions) } }
                    AppMenuItem { text: App.translate("读取设备信息", App.language); onTriggered: { win.popToConsole(); console.openTool("adb.info") } }
                    AppMenuItem { text: App.translate("Fastboot 电池状态", App.language); onTriggered: { win.popToConsole(); console.openTool("fastboot.battery") } }
                    AppMenuSeparator { }
                    AppMenuItem { text: App.translate("刷写前检查", App.language); onTriggered: { win.popToConsole(); console.openTool("fastboot.flash.check") } }
                    AppMenuItem { text: App.translate("导出分区表 CSV", App.language); onTriggered: { win.popToConsole(); console.openTool("fastboot.partitions.export") } }
                    AppMenuItem { text: App.translate("环境自检", App.language); onTriggered: App.runTool("system.selfTest", ({})) }
                }
                AppMenu {
                    id: advancedMenu
                    AppMenuItem { text: App.translate("Fastboot 工作台", App.language); onTriggered: win.openFlashMode("fastboot:qcom") }
                    AppMenuItem { text: App.translate("Recovery 卡刷", App.language); onTriggered: win.openFlashMode("recovery:qcom") }
                    AppMenuItem { text: "Qualcomm 9008 (EDL)"; onTriggered: win.openFlashMode("qcom-edl") }
                    AppMenuSeparator { }
                    AppMenuItem { text: "MTK Client（BROM / DA）"; onTriggered: win.openModePage("mtkclient") }
                    AppMenuItem { text: "SP Flash（scatter 旧流程）"; onTriggered: win.openModePage("spflash") }
                    AppMenuItem { text: "Unisoc U2S / FDL"; onTriggered: win.openModePage("spdflash") }
                    AppMenuItem { text: "Rockchip MaskROM / Loader"; onTriggered: win.openModePage("rkdevtool") }
                    AppMenuItem { text: "Allwinner FEL"; onTriggered: win.openModePage("phoenixsuit") }
                }
                AppMenu {
                    id: otherMenu
                    AppMenuItem { text: App.translate("ADB 命令控制台", App.language); onTriggered: win.openPageByKey("cmd-console") }
                    AppMenuItem { text: App.translate("多设备并行命令", App.language); onTriggered: { win.popToConsole(); console.openTool("adb.multiShell") } }
                    AppMenuItem { text: App.translate("Root 痕迹检测", App.language); onTriggered: { win.popToConsole(); console.openTool("root.hide") } }
                    AppMenuItem { text: App.translate("APatch 内核检查", App.language); onTriggered: { win.popToConsole(); console.openTool("root.apatch.patch") } }
                    AppMenuItem { text: App.translate("小米固件检索", App.language); onTriggered: { win.popToConsole(); console.openTool("firmware.xiaomi.search") } }
                }
                AppMenu {
                    id: modeMenu
                    AppMenuItem { text: App.translate("自动识别当前设备", App.language); onTriggered: { App.refreshDeviceMode(); App.notify("info", "已重新检测设备模式") } }
                    AppMenuSeparator { }
                    AppMenuItem { text: App.translate("Fastboot 刷写", App.language); onTriggered: win.openFlashMode("fastboot:qcom") }
                    AppMenuItem { text: App.translate("Recovery 卡刷", App.language); onTriggered: win.openFlashMode("recovery:qcom") }
                    AppMenuItem { text: App.translate("Qualcomm 9008 刷写", App.language); onTriggered: win.openFlashMode("qcom-edl") }
                    AppMenuItem { text: "MTK Client（BROM / DA）"; onTriggered: win.openModePage("mtkclient") }
                    AppMenuItem { text: "MTK BROM / SP Flash（旧）"; onTriggered: win.openFlashMode("spflash") }
                    AppMenuItem { text: "Unisoc U2S / FDL"; onTriggered: win.openFlashMode("spdflash") }
                    AppMenuItem { text: "Rockchip MaskROM"; onTriggered: win.openFlashMode("rkdevtool") }
                    AppMenuItem { text: "Allwinner FEL"; onTriggered: win.openFlashMode("phoenixsuit") }
                    AppMenuItem { text: "Amlogic USB Burning"; onTriggered: win.openFlashMode("amlogic-burn") }
                    AppMenuSeparator { }
                    AppMenuItem { text: App.translate("专业工作台（欧加 / ROM / EDL）", App.language); onTriggered: win.openFlashMode("pro") }
                }

                AppMenu {
                    id: helpMenu
                    AppMenuItem { text: App.translate("打开数据目录", App.language); onTriggered: App.openPath(App.dataPath) }
                    AppMenuItem { text: App.translate("日志目录", App.language); onTriggered: App.openPath(App.dataPath) }
                    AppMenuItem { text: App.translate("一键投屏（scrcpy）", App.language); onTriggered: App.officialTools.launch("scrcpy") }
                    AppMenuItem { text: App.translate("ROM 查询 / 固件资源", App.language); onTriggered: win.openPageByKey("firmware") }
                    AppMenuItem { text: App.translate("资源下载", App.language); onTriggered: win.openPageByKey("firmware") }
                    AppMenuItem { text: App.translate("使用指南", App.language); onTriggered: App.openDocs("USER_GUIDE.md") }
                    AppMenuItem { text: App.translate("检查更新", App.language); onTriggered: App.openUrl("https://github.com/xmz7891/XMF-flash-tool/releases/latest") }
                    AppMenuItem { text: App.translate("扫描引导包", App.language); onTriggered: App.packets.refresh() }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        text: App.translate("端口 ", App.language) + App.flashPorts.length
                        color: Theme.sectionMuted
                        font.pixelSize: Theme.fs(10)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    AppButton {
                        text: App.translate("刷新", App.language)
                        icon: "refresh-cw"
                        kind: 1
                        small: true
                        onDark: true
                        onClicked: { App.scanPorts(); App.refreshDevices() }
                    }
                    Rectangle { width: 1; height: 18; color: "#4A463C" }
                    Item {
                        width: modeIndicator.implicitWidth + 18
                        height: 22
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            id: modeIndicator
                            anchors.centerIn: parent
                            text: App.translate(App.deviceDetecting ? "正在检测设备" : (App.deviceMode.label || "未检测到设备"), App.language) + " ▾"
                            color: App.deviceMode.mode === "none" ? Theme.sectionMuted : Theme.sectionText
                            font.pixelSize: Theme.fs(11)
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: modeMenu.popup()
                        }
                    }
                    Rectangle { width: 1; height: 18; color: "#4A463C" }
                    Text {
                        text: App.translate("存储 自动", App.language)
                        color: Theme.sectionMuted
                        font.pixelSize: Theme.fs(10)
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Row {
                width: parent.width
                height: parent.height - 34 - 38 - 26

                Rectangle {
                    width: 54
                    height: parent.height
                    color: Theme.sidebar
                    border.width: 0

                    Column {
                        anchors.top: parent.top
                        anchors.topMargin: 6
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 2

                        readonly property var items: [
                            { key: "console", icon: "zap", label: App.translate("刷机台", App.language) },
                            { key: "tools", icon: "disc-3", label: App.translate("工具库", App.language) },
                            { key: "android", icon: "smartphone", label: App.translate("安卓", App.language) },
                            { key: "firmware", icon: "download-cloud", label: App.translate("固件", App.language) },
                            { key: "batch", icon: "list-checks", label: App.translate("批量", App.language) },
                            { key: "logs", icon: "file-text", label: App.translate("日志", App.language) },
                            { key: "official", icon: "box", label: App.translate("官方", App.language) },
                            { key: "settings", icon: "settings", label: App.translate("设置", App.language) }
                        ]

                        Repeater {
                            model: parent.items
                            delegate: Item {
                                width: 46; height: 48
                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.r6
                                    color: win.currentPage === modelData.key ? Theme.selection
                                           : (railMouse.containsMouse ? Theme.panelHover : "transparent")
                                    Rectangle {
                                        visible: win.currentPage === modelData.key
                                        width: 2
                                        height: 24
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Theme.accent
                                    }
                                }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 2
                                    IconImage {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        name: modelData.icon
                                        size: 18
                                        tint: win.currentPage === modelData.key ? Theme.accent : Theme.textMuted
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: App.translate(modelData.label, App.language)
                                        color: win.currentPage === modelData.key ? Theme.text : Theme.textMuted
                                        font.pixelSize: Theme.fs(9)
                                    }
                                }
                                MouseArea {
                                    id: railMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.key === "console")
                                            win.popToConsole()
                                        else
                                            win.openPageByKey(modelData.key)
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width - 54
                    height: parent.height

                    Column {
                        anchors.fill: parent
                        spacing: 0

                        Rectangle {
                            id: overlayBar
                            width: parent.width
                            height: win.currentPage === "embedded" ? 0 : 30
                            visible: height > 0
                            color: Theme.panelAlt

                            Row {
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                AppButton {
                                    visible: stack.depth > 1
                                    text: App.translate("返回刷机台", App.language)
                                    icon: "arrow-left"
                                    kind: 2
                                    small: true
                                    onClicked: win.popToConsole()
                                }
                                Rectangle {
                                    visible: stack.depth === 1
                                    width: 16; height: 16
                                    radius: 3
                                    color: Theme.sectionBg
                                    IconImage { anchors.centerIn: parent; name: "zap"; size: 10; tint: Theme.accent }
                                }
                                Text {
                                    id: crumbText
                                    text: stack.depth === 1 ? App.translate("刷机台", App.language) : (App.translate("刷机台", App.language) + " / " + App.translate(win.pageLabel(win.currentPage), App.language))
                                    onTextChanged: crumbFade.restart()
                                    color: stack.depth === 1 ? Theme.text : Theme.textMuted
                                    font.pixelSize: Theme.fs(11)
                                    font.weight: stack.depth === 1 ? Font.DemiBold : Font.Normal
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    visible: stack.depth === 1
                                    text: App.translate("分区 ", App.language) + console.rows.length + " · 已选 " + console.selectedRows.length
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fs(10)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            SequentialAnimation {
                                id: crumbFade
                                NumberAnimation { target: crumbText; property: "opacity"; from: 0.25; to: 1; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10
                                Text {
                                    text: App.translate(App.deviceMode.label || "未连接设备", App.language)
                                    color: Theme.textMuted
                                    font.pixelSize: Theme.fs(10)
                                }
                                Rectangle { width: 1; height: 12; color: Theme.divider }
                                Text {
                                    text: App.activeTasks.length > 0 ? App.translate("任务 ", App.language) + App.activeTasks.length : App.translate("就绪", App.language)
                                    color: App.activeTasks.length > 0 ? Theme.accent : Theme.textMuted
                                    font.pixelSize: Theme.fs(10)
                                }
                            }

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: Theme.divider
                            }
                        }

                        StackView {
                            id: stack
                            x: 8
                            width: parent.width - 16
                            height: parent.height - overlayBar.height
                            // One page-motion language: 220ms, 18px slide +
                            // subtle fade. Push/pop/replace use the same
                            // easing and distance so navigation feels coherent.
                            pushEnter: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; from: 18; to: 0; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                    NumberAnimation { property: "opacity"; from: 0.65; to: 1; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                }
                            }
                            pushExit: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; from: 0; to: -12; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                    NumberAnimation { property: "opacity"; from: 1; to: 0.6; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                }
                            }
                            popEnter: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; from: -18; to: 0; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                    NumberAnimation { property: "opacity"; from: 0.65; to: 1; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                }
                            }
                            popExit: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; from: 0; to: 12; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                    NumberAnimation { property: "opacity"; from: 1; to: 0.6; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                }
                            }
                            replaceEnter: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; from: 18; to: 0; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                    NumberAnimation { property: "opacity"; from: 0.65; to: 1; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                }
                            }
                            replaceExit: Transition {
                                ParallelAnimation {
                                    NumberAnimation { property: "x"; from: 0; to: -12; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                    NumberAnimation { property: "opacity"; from: 1; to: 0.6; duration: Theme.animations ? 220 : 0; easing.type: Easing.OutCubic }
                                }
                            }
                            initialItem: FlashConsolePage {
                                id: console
                                onOpenMode: function(modeId) { win.openModePage(modeId) }
                                onOpenPage: function(key) { win.openPageByKey(key) }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: statusBar
                width: parent.width
                height: 26
                color: Theme.panelAlt

                Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Theme.divider }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    Text {
                        text: App.translate("设备: ", App.language) + (App.deviceInfo.serial || App.deviceInfo.model || "—")
                        color: Theme.textSub
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        text: "BL: " + (App.deviceInfo.bootloader || "—")
                        color: Theme.textSub
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        text: App.translate("槽位: ", App.language) + (App.deviceInfo.slot || "—")
                        color: Theme.textSub
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        visible: App.usbSpeedText.length > 0
                        text: App.usbSpeedText
                        color: Theme.accent
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        text: App.translate("端口: ", App.language) + App.flashPorts.length
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        text: App.translate("引导包: ", App.language) + App.packets.packets.length
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(10)
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12
                    Text {
                        text: App.activeTasks.length > 0 ? App.translate("任务 ", App.language) + App.activeTasks.length : App.translate("就绪", App.language)
                        color: App.activeTasks.length > 0 ? Theme.accent : Theme.textMuted
                        font.pixelSize: Theme.fs(10)
                    }
                    Text {
                        text: "XMF v" + App.version
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(10)
                    }
                }
            }
        }

        // resize handles above every bar, including the caption
        MouseArea {
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            height: 10; z: 9000; enabled: !win.maximized
            cursorShape: Qt.SizeVerCursor
            onPressed: win.startSystemResize(Qt.TopEdge)
        }
        MouseArea {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            height: 10; z: 9000; enabled: !win.maximized
            cursorShape: Qt.SizeVerCursor
            onPressed: win.startSystemResize(Qt.BottomEdge)
        }
        MouseArea {
            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: 10; z: 9000; enabled: !win.maximized
            cursorShape: Qt.SizeHorCursor
            onPressed: win.startSystemResize(Qt.LeftEdge)
        }
        MouseArea {
            anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: 10; z: 9000; enabled: !win.maximized
            cursorShape: Qt.SizeHorCursor
            onPressed: win.startSystemResize(Qt.RightEdge)
        }
        MouseArea {
            anchors.left: parent.left; anchors.top: parent.top
            width: 14; height: 14; z: 9001; enabled: !win.maximized
            cursorShape: Qt.SizeFDiagCursor
            onPressed: win.startSystemResize(Qt.TopEdge | Qt.LeftEdge)
        }
        MouseArea {
            anchors.right: parent.right; anchors.top: parent.top
            width: 14; height: 14; z: 9001; enabled: !win.maximized
            cursorShape: Qt.SizeBDiagCursor
            onPressed: win.startSystemResize(Qt.TopEdge | Qt.RightEdge)
        }
        MouseArea {
            anchors.left: parent.left; anchors.bottom: parent.bottom
            width: 14; height: 14; z: 9001; enabled: !win.maximized
            cursorShape: Qt.SizeBDiagCursor
            onPressed: win.startSystemResize(Qt.BottomEdge | Qt.LeftEdge)
        }
        MouseArea {
            anchors.right: parent.right; anchors.bottom: parent.bottom
            width: 14; height: 14; z: 9001; enabled: !win.maximized
            cursorShape: Qt.SizeFDiagCursor
            onPressed: win.startSystemResize(Qt.BottomEdge | Qt.RightEdge)
        }
    }

    ToastHost { id: toast; anchors.fill: parent }
    TaskDock { anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 16; z: 4000 }

    Item {
        id: exitConfirm
        anchors.fill: parent
        visible: false
        z: 3000

        Rectangle {
            anchors.fill: parent
            color: Theme.darkMode ? "#99000000" : "#66000000"
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 400
            height: 160
            radius: Theme.r6
            color: Theme.panel
            border.width: 1
            border.color: Theme.borderStrong

            Column {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12
                Text {
                    text: App.translate("还有 ", App.language) + App.activeTasks.length + " 个任务正在运行"
                    color: Theme.text
                    font.pixelSize: Theme.fs(14)
                    font.weight: Font.DemiBold
                }
                Text {
                    text: App.translate("刷写过程中退出可能导致设备异常，确定要退出吗？", App.language)
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(11)
                    wrapMode: Text.Wrap
                    width: parent.width
                }
                Row {
                    spacing: 8
                    AppButton { text: App.translate("继续等待", App.language); kind: 1; small: true; onClicked: exitConfirm.visible = false }
                    AppButton {
                        text: App.translate("取消任务并退出", App.language)
                        kind: 3
                        small: true
                        onClicked: {
                            App.cancelAllTasks()
                            win.forceClose = true
                            exitConfirm.visible = false
                            win.close()
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: disclaimerOverlay
        anchors.fill: parent
        visible: !App.disclaimerAccepted
        color: "#B3000000"
        z: 10000

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: function(mouse) { mouse.accepted = true }
        }

        GlassSurface {
            width: Math.min(640, parent.width - 80)
            height: Math.min(560, parent.height - 80)
            anchors.centerIn: parent
            title: App.translate("免责声明 · 首次使用请阅读", App.language)

            Flickable {
                anchors.fill: parent
                anchors.margins: 16
                anchors.bottomMargin: 64
                clip: true
                contentHeight: disclaimerText.height
                TextArea {
                    id: disclaimerText
                    width: parent.width
                    readOnly: true
                    wrapMode: TextArea.Wrap
                    color: Theme.text
                    font.pixelSize: Theme.fs(12)
                    background: null
                    textFormat: TextEdit.PlainText
                    text: App.translate("XMF Flash Tool 仅供学习研究与个人设备维护使用。\\n\\n", App.language)
                          + "1. 刷机、解锁、擦除分区等操作存在数据丢失、设备损坏、保修失效的风险，操作前请自行备份重要数据。\n\n"
                          + "2. 请确认固件与设备型号完全匹配。因使用错误固件、错误参数、供电中断或操作失误导致的任何后果，由使用者自行承担。\n\n"
                          + "3. 本工具不绕过厂商签名、账号验证或防回滚机制；解锁、账号相关操作只提供官方可行路径。\n\n"
                          + "4. 使用本工具即表示你已理解并接受上述风险。作者不对因使用本工具造成的直接或间接损失承担责任。\n\n"
                          + "5. 请遵守当地法律法规以及设备厂商的用户协议。"
                }
            }

            Item {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 16
                height: 32

                CheckBox {
                    id: agreeCheck
                    text: App.translate("我已阅读并同意以上免责声明", App.language)
                    font.pixelSize: Theme.fs(11)
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                }
                Row {
                    spacing: 8
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    AppButton { text: App.translate("退出", App.language); kind: 2; small: true; onClicked: Qt.quit() }
                    AppButton {
                        text: App.translate("同意并继续", App.language)
                        kind: 0
                        small: true
                        enabled: agreeCheck.checked
                        onClicked: App.acceptDisclaimer()
                    }
                }
            }
        }
    }

    Connections {
        target: App
        function onNotifyRequested(type, message) { toast.show(type, message) }
    }

    Binding { target: Theme; property: "animations"; value: App.settings.animations }
    Binding { target: Theme; property: "darkMode"; value: App.darkTheme }

    NumberAnimation {
        id: introFade
        target: win
        property: "opacity"
        from: 0
        to: 1
        duration: 240
        easing.type: Easing.OutCubic
    }

    Timer {
        interval: 6000
        running: true
        repeat: true
        onTriggered: App.refreshDevices()
    }

    // keyboard navigation for the icon rail
    Shortcut { sequence: "Ctrl+1"; onActivated: win.popToConsole() }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.openPageByKey("tools") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.openPageByKey("android") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.openPageByKey("firmware") }
    Shortcut { sequence: "Ctrl+5"; onActivated: win.openPageByKey("batch") }
    Shortcut { sequence: "Ctrl+6"; onActivated: win.openPageByKey("batch") }
    Shortcut { sequence: "Ctrl+7"; onActivated: win.openPageByKey("logs") }
    Shortcut { sequence: "Ctrl+8"; onActivated: win.openPageByKey("official") }
    Shortcut { sequence: "Ctrl+9"; onActivated: win.openPageByKey("settings") }

    // --------------------------------------------------------- components
    Component { id: pageHostComp; PageHost {} }
    Component { id: toolsComp; ToolsPage { categoryFilter: "" } }
    Component { id: androidComp; AndroidToolsPage {} }
    Component { id: modesComp; ModesPage { onOpenMode: function(modeId) { win.openModePage(modeId) } } }
    Component { id: packetsComp; PacketsPage {} }
    Component { id: firmwareComp; FirmwarePage {} }
    Component { id: batchComp; BatchPage {} }
    Component { id: logsComp; LogsPage {} }
    Component { id: officialComp; OfficialToolsPage { onOpenEmbedded: function(toolId) { win.openEmbeddedTool(toolId) } } }
    Component { id: settingsComp; SettingsPage {} }
    Component { id: consolePageComp; ConsolePage {} }
    Component { id: miflashComp; MiflashModePage { onBackRequested: win.popToConsole() } }
    Component { id: mtkclientComp; MtkClientModePage { onBackRequested: win.popToConsole() } }
    Component { id: spflashComp; SpFlashModePage { onBackRequested: win.popToConsole() } }
    Component { id: spdflashComp; SpdFlashModePage { onBackRequested: win.popToConsole() } }
    Component { id: rkdevtoolComp; RkDevToolModePage { onBackRequested: win.popToConsole() } }
    Component { id: phoenixsuitComp; PhoenixSuitModePage { onBackRequested: win.popToConsole() } }
    Component { id: fastbootModeComp; FastbootModePage { onBackRequested: win.popToConsole() } }
    Component { id: recoveryModeComp; RecoveryModePage { onBackRequested: win.popToConsole() } }
    Component { id: qcomEdlComp; QualcommEdlModePage {
        onBackRequested: win.popToConsole()
        onOpenPage: function(key) { win.openPageByKey(key) }
    } }
    Component { id: amlogicComp; AmlogicBurnModePage { onBackRequested: win.popToConsole() } }
    Component { id: proComp; ProWorkbenchPage { onBackRequested: win.popToConsole() } }
    Component { id: embeddedComp; EmbeddedToolPage { onBackRequested: win.popToConsole() } }

    Rectangle {
        id: toolchainOverlay
        anchors.fill: parent
        visible: !App.toolchainReady
        color: "#F2000000"
        z: 30000
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, 560)
            spacing: 12
            Text {
                width: parent.width
                text: App.translate("工具链校验失败，程序拒绝加载", App.language)
                color: Theme.danger
                font.pixelSize: Theme.fs(20)
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                text: App.toolchainError
                color: Theme.textSub
                font.pixelSize: Theme.fs(11)
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    Rectangle {
        id: freeNoticeOverlay
        anchors.fill: parent
        visible: App.disclaimerAccepted && !win.noticeAccepted
        color: "#F2000000"
        z: 20000

        MouseArea { anchors.fill: parent; onClicked: {} }

        Rectangle {
            width: Math.min(780, parent.width - 48)
            height: Math.min(540, parent.height - 48)
            anchors.centerIn: parent
            radius: 14
            color: Theme.panel
            border.width: 1
            border.color: Theme.accent

            Column {
                anchors.fill: parent
                anchors.margins: 26
                spacing: 12

                Text {
                    text: App.translate("永久免费声明", App.language)
                    color: Theme.text
                    font.pixelSize: Theme.fs(22)
                    font.bold: true
                }
                Rectangle { width: parent.width; height: 2; color: Theme.accent }
                Text {
                    width: parent.width
                    text: App.freeNoticeText
                    color: Theme.textSub
                    font.pixelSize: Theme.fs(12)
                    lineHeight: 1.45
                    wrapMode: Text.WordWrap
                }
                Item { width: 1; height: 2 }
                Text {
                    width: parent.width
                    text: App.translate("此弹窗每次启动都会显示，必须确认后才能继续使用。", App.language)
                    color: Theme.warning
                    font.pixelSize: Theme.fs(11)
                }
                Row {
                    width: parent.width
                    height: 34
                    Item { width: parent.width - 190; height: 1 }
                    AppButton {
                        text: App.translate("我已知晓，继续使用", App.language)
                        kind: 0
                        small: true
                        onClicked: {
                            win.noticeAccepted = true
                            win.updateDismissed = false
                            win.updateErrorDismissed = false
                            App.checkForUpdates()
                            if (win.pendingEmbeddedTool !== "") {
                                const pending = win.pendingEmbeddedTool
                                win.pendingEmbeddedTool = ""
                                Qt.callLater(function() { win.openEmbeddedTool(pending) })
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        id: updateDialog
        anchors.fill: parent
        visible: win.noticeAccepted && App.updateAvailable && !win.updateDismissed
        color: "#99000000"
        z: 20001

        MouseArea { anchors.fill: parent; onClicked: {} }

        Rectangle {
            width: Math.min(460, parent.width - 48)
            height: 220
            anchors.centerIn: parent
            radius: 12
            color: Theme.panel
            border.width: 1
            border.color: Theme.borderStrong

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 10

                Text {
                    text: App.translate("发现新版本", App.language)
                    color: Theme.text
                    font.pixelSize: Theme.fs(17)
                    font.bold: true
                }
                Text {
                    width: parent.width
                    text: App.translate("当前版本 ", App.language) + App.version + "，最新版本 " + App.latestVersion + "。"
                    color: Theme.textSub
                    font.pixelSize: Theme.fs(12)
                    wrapMode: Text.WordWrap
                }
                Text {
                    width: parent.width
                    text: App.translate("建议前往 GitHub Release 下载最新安装包。", App.language)
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(11)
                    wrapMode: Text.WordWrap
                }
                Item { width: 1; height: 4 }
                Row {
                    width: parent.width
                    spacing: 8
                    Item { width: parent.width - 260; height: 1 }
                    AppButton {
                        text: App.translate("稍后", App.language)
                        kind: 2
                        small: true
                        onClicked: win.updateDismissed = true
                    }
                    AppButton {
                        text: App.translate("前往 GitHub Release 下载", App.language)
                        kind: 0
                        small: true
                        onClicked: Qt.openUrlExternally(App.updateUrl)
                    }
                }
            }
        }
    }

    Rectangle {
        id: updateErrorDialog
        anchors.fill: parent
        visible: win.noticeAccepted && App.updateCheckFailed && !win.updateErrorDismissed
        color: "#99000000"
        z: 20002

        MouseArea { anchors.fill: parent; onClicked: {} }

        Rectangle {
            width: Math.min(460, parent.width - 48)
            height: 210
            anchors.centerIn: parent
            radius: 12
            color: Theme.panel
            border.width: 1
            border.color: Theme.borderStrong

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 10

                Text {
                    text: App.translate("无法查询最新版本", App.language)
                    color: Theme.text
                    font.pixelSize: Theme.fs(17)
                    font.bold: true
                }
                Text {
                    width: parent.width
                    text: App.translate("请点击下方按钮前往 GitHub 查询最新版本。", App.language)
                    color: Theme.textSub
                    font.pixelSize: Theme.fs(12)
                    wrapMode: Text.WordWrap
                }
                Item { width: 1; height: 6 }
                Row {
                    width: parent.width
                    spacing: 8
                    Item { width: parent.width - 280; height: 1 }
                    AppButton {
                        text: App.translate("稍后", App.language)
                        kind: 2
                        small: true
                        onClicked: win.updateErrorDismissed = true
                    }
                    AppButton {
                        text: App.translate("前往 GitHub 查询最新版本", App.language)
                        kind: 0
                        small: true
                        onClicked: Qt.openUrlExternally("https://github.com/xmz7891/XMF-flash-tool/releases/latest")
                    }
                }
            }
        }
    }

}

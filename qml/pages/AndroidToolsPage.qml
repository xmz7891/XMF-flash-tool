import QtQuick
import QtQuick.Controls.Basic
import XMF

// Android tools: compact group tabs + dense flat list. Grouping, search and
// ToolSheet launch stay the same as the old shelf.
Item {
    id: page

    property string group: "all"
    property string search: ""

    readonly property var groups: [
        { id: "all", name: "全部", icon: "list" },
        { id: "root", name: "Root / 模块", icon: "key-round" },
        { id: "adb", name: "ADB", icon: "terminal" },
        { id: "fastboot", name: "Fastboot", icon: "zap" },
        { id: "apps", name: "应用管理", icon: "package" },
        { id: "scrcpy", name: "投屏", icon: "monitor-smartphone" },
        { id: "twrp", name: "TWRP", icon: "table" },
        { id: "backup", name: "备份", icon: "save" }
    ]

    function idOf(t) { return String(t.id || "") }
    function isAndroid(t) {
        const c = String(t.category || "")
        const id = idOf(t)
        return c === "root" || c === "adb" || c === "bootloader" || c === "unlock"
                || c === "bypass" || id.indexOf("twrp.") === 0
                || id.indexOf("scrcpy.") === 0
    }
    function matches(t, g) {
        if (g === "all") return isAndroid(t)
        const id = idOf(t)
        const c = String(t.category || "")
        if (g === "root") return c === "root" || id.indexOf("root.") === 0 || id.indexOf("apatch.") === 0
        if (g === "adb") return c === "adb" && id.indexOf("twrp.") !== 0
                && id.indexOf("scrcpy.") !== 0 && id.indexOf("adb.app.") !== 0
                && id.indexOf("adb.apk.") !== 0 && id.indexOf("adb.install") !== 0
                && id.indexOf("adb.media.") !== 0 && id.indexOf("adb.contacts.") !== 0
        if (g === "fastboot") return c === "bootloader" || id.indexOf("fastboot.") === 0
        if (g === "apps") return id.indexOf("adb.app.") === 0 || id.indexOf("adb.apk.") === 0
                || id.indexOf("adb.install") === 0
        if (g === "scrcpy") return id.indexOf("scrcpy") === 0
        if (g === "twrp") return id.indexOf("twrp.") === 0
        if (g === "backup") return id.indexOf("adb.media.") === 0
                || id.indexOf("adb.contacts.") === 0 || id.indexOf("root.boot.") === 0
        return false
    }
    function countOf(g) {
        let n = 0
        for (let i = 0; i < App.tools.length; ++i)
            if (matches(App.tools[i], g)) ++n
        return n
    }
    function groupOf(t) {
        for (let i = 1; i < groups.length; ++i)
            if (matches(t, groups[i].id)) return groups[i].id
        return "all"
    }
    function groupName(id) {
        for (let i = 0; i < groups.length; ++i)
            if (groups[i].id === id) return groups[i].name
        return id
    }

    readonly property var filtered: {
        const out = []
        const q = search.trim().toLowerCase()
        const all = App.tools
        for (let i = 0; i < all.length; ++i) {
            const t = all[i]
            if (!matches(t, group)) continue
            if (q !== "") {
                const hay = (t.name + " " + t.desc + " " + t.keywords + " " + t.id).toLowerCase()
                if (hay.indexOf(q) < 0) continue
            }
            out.push(t)
        }
        return out
    }

    Column {
        anchors.fill: parent
        anchors.topMargin: 4
        spacing: 8

        PageHeader {
            width: parent.width
            title: App.translate("安卓工具", App.language)
            subtitle: App.translate("Root · ADB · Fastboot · 应用 · 投屏 · TWRP · 备份", App.language)
            icon: "smartphone"

            SearchField {
                width: 220
                placeholder: "搜索工具 / 模块 / 关键词"
                onTextChanged: page.search = text
                onDownPressed: list.forceActiveFocus()
            }
            Text {
                width: 78
                text: App.language.startsWith("en")
                      ? page.filtered.length + " tools"
                      : page.filtered.length + " 个工具"
                color: Theme.textMuted
                font.pixelSize: Theme.fs(10)
                font.family: "Consolas"
                horizontalAlignment: Text.AlignRight
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // group tabs: compact underline tabs, not cards
        Flow {
            width: parent.width
            spacing: 2

            Repeater {
                model: page.groups
                delegate: Rectangle {
                    width: Math.max(106, tabRow.implicitWidth + 22)
                    height: 30
                    radius: 2
                    color: page.group === modelData.id ? Theme.panel
                           : (tabMouse.containsMouse ? Theme.panelHover : "transparent")
                    border.width: page.group === modelData.id ? 1 : 0
                    border.color: Theme.border

                    Rectangle {
                        visible: page.group === modelData.id
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 2
                        color: Theme.accent
                    }

                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 6
                        IconImage {
                            name: modelData.icon
                            size: 13
                            tint: page.group === modelData.id ? Theme.accent : Theme.textMuted
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: App.translate(modelData.name, App.language)
                            color: page.group === modelData.id ? Theme.text : Theme.textSub
                            font.pixelSize: Theme.fs(11)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: page.countOf(modelData.id)
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(9)
                            font.family: "Consolas"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.group = modelData.id
                    }
                }
            }
        }

        // dense list panel
        Rectangle {
            width: parent.width
            height: parent.height - 118
            color: Theme.panel
            border.width: 1
            border.color: Theme.border
            radius: Theme.r8
            clip: true

            Rectangle {
                id: listHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 28
                color: Theme.panelAlt

                Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: App.translate("名称 / 说明", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                Text { x: parent.width - 250; width: 96; anchors.verticalCenter: parent.verticalCenter; text: App.translate("分组", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                Text { x: parent.width - 140; width: 70; anchors.verticalCenter: parent.verticalCenter; text: App.translate("状态", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.divider }
            }

            ListView {
                id: list
                anchors.top: listHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                clip: true
                focus: true
                activeFocusOnTab: true
                keyNavigationEnabled: true
                model: page.filtered
                currentIndex: 0
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                onCountChanged: {
                    if (currentIndex >= count)
                        currentIndex = Math.max(0, count - 1)
                }
                Keys.onReturnPressed: {
                    if (currentIndex >= 0 && currentIndex < page.filtered.length)
                        sheet.open(page.filtered[currentIndex])
                    event.accepted = true
                }
                Keys.onEnterPressed: {
                    if (currentIndex >= 0 && currentIndex < page.filtered.length)
                        sheet.open(page.filtered[currentIndex])
                    event.accepted = true
                }

                delegate: Rectangle {
                    width: ListView.view.width
                    height: 46
                    color: list.activeFocus && list.currentIndex === index ? Theme.selection
                           : (rowMouse.containsMouse ? Theme.panelHover : "transparent")
                    border.width: list.activeFocus && list.currentIndex === index ? 1 : 0
                    border.color: Theme.accent

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Theme.divider
                        opacity: 1
                    }

                    IconImage {
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        name: modelData.icon || "tool"
                        size: 14
                        tint: rowMouse.containsMouse ? Theme.accent : Theme.textMuted
                    }

                    Column {
                        x: 38
                        width: parent.width - 38 - 250
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: App.translate(modelData.name, App.language) || modelData.id
                            color: Theme.text
                            font.pixelSize: Theme.fs(12)
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: modelData.desc || modelData.id
                            color: Theme.textMuted
                            font.pixelSize: Theme.fs(10)
                            elide: Text.ElideRight
                        }
                    }

                    Text {
                        x: parent.width - 250
                        width: 96
                        anchors.verticalCenter: parent.verticalCenter
                        text: App.translate(page.groupName(page.groupOf(modelData)), App.language)
                        color: Theme.textSub
                        font.pixelSize: Theme.fs(10)
                        elide: Text.ElideRight
                    }

                    Text {
                        x: parent.width - 140
                        width: 70
                        anchors.verticalCenter: parent.verticalCenter
                        text: App.translate(modelData.runnable === false ? "未接入" : "可运行", App.language)
                        color: modelData.runnable === false ? Theme.textMuted : Theme.success
                        font.pixelSize: Theme.fs(10)
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "›"
                        color: rowMouse.containsMouse ? Theme.accent : Theme.textMuted
                        font.pixelSize: Theme.fs(17)
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            list.currentIndex = index
                            list.forceActiveFocus()
                            sheet.open(modelData)
                        }
                    }
                }
            }

            EmptyState {
                anchors.fill: parent
                visible: page.filtered.length === 0
                icon: "search"
                title: App.translate("没有匹配的安卓工具", App.language)
                text: App.translate("换个关键词，或切换到「全部」分组。", App.language)
            }
        }
    }

    Component.onCompleted: list.forceActiveFocus()
    ToolSheet { id: sheet; anchors.fill: parent }
}

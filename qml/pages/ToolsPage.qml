import QtQuick
import QtQuick.Controls.Basic
import XMF

// Tool library: category rail left, dense flat list right. No card grid.
// Preserves the existing search/category/filter state and ToolSheet launch.
Item {
    id: page

    property string categoryFilter: ""
    property string category: categoryFilter
    property string search: ""
    property bool onlyRunnable: false

    readonly property var categoryList: [{ id: "", name: "全部", icon: "list", color: Theme.accent }].concat(App.categories)

    function countFor(id) {
        let n = 0
        for (let i = 0; i < App.tools.length; ++i) {
            const t = App.tools[i]
            if (id !== "" && t.category !== id) continue
            if (onlyRunnable && t.runnable === false) continue
            ++n
        }
        return n
    }

    function categoryName(id) {
        for (let i = 0; i < categoryList.length; ++i)
            if (categoryList[i].id === id) return categoryList[i].name
        return id
    }
    function categoryColor(id) {
        for (let i = 0; i < categoryList.length; ++i)
            if (categoryList[i].id === id) return categoryList[i].color
        return Theme.accent
    }

    readonly property var filtered: {
        const out = []
        const q = search.trim().toLowerCase()
        const all = App.tools
        for (let i = 0; i < all.length; ++i) {
            const t = all[i]
            if (category !== "" && t.category !== category) continue
            if (onlyRunnable && t.runnable === false) continue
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
            title: category === "" ? "工具库" : categoryName(category)
            subtitle: App.language.startsWith("en")
                      ? filtered.length + " tools · " + App.tools.length + " total"
                      : filtered.length + " 个工具 · 共 " + App.tools.length + " 个"
            icon: "disc-3"

            SearchField {
                width: 230
                placeholder: "搜索名称、说明、格式"
                onTextChanged: page.search = text
                onDownPressed: list.forceActiveFocus()
            }
            AppButton {
                text: page.onlyRunnable ? "仅可运行 ✓" : "仅可运行"
                kind: page.onlyRunnable ? 0 : 1
                small: true
                onClicked: page.onlyRunnable = !page.onlyRunnable
            }
        }

        Row {
            width: parent.width
            height: parent.height - 58
            spacing: 12

            // category rail: flat rows, one accent marker, no icon tiles
            Rectangle {
                width: 188
                height: parent.height
                color: Theme.panel
                border.width: 1
                border.color: Theme.border
                radius: Theme.r8

                Column {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 2

                    Text {
                        width: parent.width
                        height: 24
                        text: App.translate("分类", App.language)
                        color: Theme.textMuted
                        font.pixelSize: Theme.fs(10)
                        font.weight: Font.DemiBold
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: 8
                    }

                    ListView {
                        width: parent.width
                        height: parent.height - 26
                        clip: true
                        spacing: 1
                        model: page.categoryList
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                        delegate: Rectangle {
                            width: ListView.view.width
                            height: 30
                            radius: 2
                            color: page.category === modelData.id ? Theme.selection
                                   : (railMouse.containsMouse ? Theme.panelHover : "transparent")

                            Rectangle {
                                visible: page.category === modelData.id
                                width: 2
                                height: parent.height - 8
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                color: page.categoryColor(modelData.id)
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: countText.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: App.translate(modelData.name, App.language)
                                color: page.category === modelData.id ? Theme.text : Theme.textSub
                                font.pixelSize: Theme.fs(11)
                                elide: Text.ElideRight
                            }
                            Text {
                                id: countText
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: page.countFor(modelData.id)
                                color: page.category === modelData.id ? page.categoryColor(modelData.id) : Theme.textMuted
                                font.pixelSize: Theme.fs(10)
                                font.family: "Consolas"
                            }
                            MouseArea {
                                id: railMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.category = modelData.id
                            }
                        }
                    }
                }
            }

            // dense list: one flat panel, table-like rows
            Rectangle {
                width: parent.width - 200
                height: parent.height
                color: Theme.panel
                border.width: 1
                border.color: Theme.border
                radius: Theme.r8
                clip: true

                // column header
                Rectangle {
                    id: listHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 28
                    color: Theme.panelAlt

                    Text { x: 14; anchors.verticalCenter: parent.verticalCenter; text: App.translate("名称 / 说明", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
                    Text { x: parent.width - 250; width: 96; anchors.verticalCenter: parent.verticalCenter; text: App.translate("分类", App.language); color: Theme.textMuted; font.pixelSize: Theme.fs(10) }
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
                            opacity: 0.55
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
                            text: App.translate(page.categoryName(modelData.category), App.language)
                            color: Theme.textSub
                            font.pixelSize: Theme.fs(10)
                            elide: Text.ElideRight
                        }

                        Text {
                            x: parent.width - 140
                            width: 70
                            anchors.verticalCenter: parent.verticalCenter
                            text: App.translate(modelData.runnable === false ? "未接入" : "可运行", App.language)
                            color: modelData.runnable === false ? Theme.textMuted : (modelData.maturity === 2 ? Theme.warning : Theme.success)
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
                    title: App.translate("没有匹配的工具", App.language)
                    text: App.translate("调整分类或关键词；也可以在首页查看常用流程。", App.language)
                }
            }
        }
    }

    Component.onCompleted: list.forceActiveFocus()
    ToolSheet { id: sheet; anchors.fill: parent }
}

import QtQuick
import QtQuick.Controls.Basic
import Qt.labs.folderlistmodel
import XMF

// Themed replacement for QtQuick.Dialogs.FileDialog. Native Windows file
// pickers cannot follow the dark shell, so XMF uses this lightweight browser.
Item {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    visible: false
    z: 6000
    focus: true

    property string title: App.translate("选择文件", App.language)
    property var nameFilters: ["所有文件 (*.*)"]
    property url selectedFile
    property url selectedFolder
    property url currentFolder: "file:///C:/"
    property bool folderMode: false
    property string fileName: ""

    signal accepted()
    signal rejected()

    // Dialogs are declared inside pages/StackView items. Overlay.overlay may be
    // null at creation time, so parent to it in onCompleted, then bind the size
    // to the new parent. All children anchor to `parent`; anchoring a child
    // directly to Overlay.overlay is invalid and left the dialog zero-sized.
    Component.onCompleted: {
        if (Overlay.overlay) {
            parent = Overlay.overlay
            width = Qt.binding(function() { return parent ? parent.width : 0 })
            height = Qt.binding(function() { return parent ? parent.height : 0 })
        }
    }

    readonly property var patterns: {
        const out = []
        for (let i = 0; i < nameFilters.length; ++i) {
            const m = String(nameFilters[i]).match(/\(([^)]*)\)/)
            if (!m) continue
            const parts = m[1].split(/\s+/)
            for (let p = 0; p < parts.length; ++p)
                if (parts[p].indexOf('*') >= 0) out.push(parts[p])
        }
        return out.length > 0 ? out : ["*"]
    }

    function open() {
        visible = true
        if (String(currentFolder).length === 0)
            currentFolder = "file:///C:/"
        fileName = ""
        Qt.callLater(function() { root.forceActiveFocus() })
    }
    function close() {
        visible = false
        fileName = ""
    }

    Keys.onEscapePressed: {
        root.rejected()
        root.close()
    }

    function pathText() {
        return decodeURIComponent(String(currentFolder).replace(/^file:\/\/\//, "")).replace(/\//g, "\\")
    }

    function choose() {
        if (folderMode) {
            selectedFolder = currentFolder
            accepted()
            close()
            return
        }
        if (fileName.length === 0) return
        selectedFile = String(currentFolder).replace(/\/?$/, "/") + encodeURIComponent(fileName)
        selectedFolder = currentFolder
        accepted()
        close()
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.darkMode ? "#AA000000" : "#77000000"
        MouseArea { anchors.fill: parent; onClicked: { root.rejected(); root.close() } }
    }

    GlassSurface {
        width: Math.min(900, parent.width - 60)
        height: Math.min(600, parent.height - 50)
        anchors.centerIn: parent
        title: root.title

        Item {
            anchors.top: parent.top
            anchors.right: parent.right
            width: 34; height: 34
            IconImage { anchors.centerIn: parent; name: "x"; size: 13; tint: Theme.textSub }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.rejected(); root.close() } }
        }

        Column {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Row {
                width: parent.width
                height: 30
                spacing: 6

                AppButton {
                    text: "↑"
                    kind: 1
                    small: true
                    onClicked: {
                        const s = String(root.currentFolder).replace(/\/$/, "")
                        const i = s.lastIndexOf("/")
                        if (i > 8) root.currentFolder = s.substring(0, i)
                    }
                }
                TextField {
                    width: parent.width - 40
                    height: 30
                    text: root.pathText()
                    readOnly: true
                    color: Theme.text
                    font.pixelSize: Theme.fs(10)
                    background: Rectangle { radius: Theme.r8; color: Theme.panelAlt; border.width: 1; border.color: Theme.border }
                    leftPadding: 8
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            ListView {
                id: list
                width: parent.width
                height: parent.height - 112
                clip: true
                model: FolderListModel {
                    id: folderModel
                    folder: root.currentFolder
                    showDirs: true
                    showFiles: !root.folderMode
                    showDotAndDotDot: false
                    nameFilters: root.folderMode ? ["*"] : root.patterns
                    sortField: FolderListModel.Name
                }
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    width: ListView.view.width
                    height: 32
                    radius: Theme.r6
                    color: fileMouse.containsMouse || (list.currentIndex === index) ? Theme.panelHover : "transparent"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        spacing: 8
                        IconImage {
                            name: model.fileIsDir ? "folder-open" : "file-text"
                            size: 14
                            tint: model.fileIsDir ? Theme.accent : Theme.textSub
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            width: parent.width - 40
                            text: model.fileName
                            color: Theme.text
                            font.pixelSize: Theme.fs(11)
                            elide: Text.ElideRight
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: fileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: list.currentIndex = index
                        onDoubleClicked: {
                            if (model.fileIsDir) {
                                root.currentFolder = model.fileURL
                            } else if (!root.folderMode) {
                                root.fileName = model.fileName
                                root.choose()
                            }
                        }
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.divider }

            Row {
                width: parent.width
                height: 32
                spacing: 8
                Text {
                    width: parent.width - 230
                    text: root.folderMode ? "文件夹：" + root.pathText()
                                         : (root.fileName.length > 0 ? "已选：" + root.fileName : "双击文件，或先单击再选择")
                    color: Theme.textMuted
                    font.pixelSize: Theme.fs(10)
                    elide: Text.ElideMiddle
                    anchors.verticalCenter: parent.verticalCenter
                }
                AppButton {
                    text: App.translate("取消", App.language)
                    kind: 2
                    small: true
                    onClicked: { root.rejected(); root.close() }
                }
                AppButton {
                    text: root.folderMode ? "选择此文件夹" : "选择"
                    kind: 0
                    small: true
                    enabled: root.folderMode || root.fileName.length > 0
                    onClicked: root.choose()
                }
            }
        }
    }
}

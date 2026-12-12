import QtQuick
import QtQuick.Controls
import XMF

// Folder flavour of AppFileDialog, with the same API as QtQuick.Dialogs.FolderDialog.
Item {
    id: root
    anchors.fill: Overlay.overlay
    visible: false
    z: 6000

    property string title: App.translate("选择文件夹", App.language)
    property url selectedFolder
    property url currentFolder: "file:///C:/"

    signal accepted()
    signal rejected()

    Component.onCompleted: {
        if (Overlay.overlay)
            parent = Overlay.overlay
    }

    function open() { inner.open() }
    function close() { inner.close() }

    AppFileDialog {
        id: inner
        anchors.fill: Overlay.overlay
        folderMode: true
        title: root.title
        currentFolder: root.currentFolder
        onCurrentFolderChanged: root.currentFolder = currentFolder
        onAccepted: {
            root.selectedFolder = inner.selectedFolder
            root.accepted()
        }
        onRejected: root.rejected()
    }
}

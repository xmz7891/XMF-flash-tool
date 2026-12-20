import QtQuick
import QtQuick.Controls
import XMF

// Folder flavour of AppFileDialog, with the same API as QtQuick.Dialogs.FolderDialog.
Item {
    id: root
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    visible: false
    z: 6000

    property string title: App.translate("选择文件夹", App.language)
    property url selectedFolder
    property url currentFolder: "file:///C:/"

    signal accepted()
    signal rejected()

    function open() { inner.open() }
    function close() { inner.close() }

    AppFileDialog {
        id: inner
        anchors.fill: parent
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

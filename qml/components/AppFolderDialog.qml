import QtQuick
import XMF

// Native Windows "Select Folder" dialog, invoked from C++ (IFileOpenDialog).
Item {
    id: root
    visible: false

    property string title: App.translate("选择文件夹", App.language)
    property string selectedFolder: ""

    signal accepted()
    signal rejected()

    function open() {
        const path = App.chooseFolder(title)
        if (path !== undefined && path !== null && String(path).length > 0) {
            selectedFolder = String(path)
            accepted()
        } else {
            rejected()
        }
    }
    function close() {}
}

import QtQuick
import XMF

// Native Windows "Open File" dialog, invoked from C++ (IFileOpenDialog).
// This does not depend on QtQuick.Dialogs and is parented to the active XMF
// window, so every 浏览 button opens Explorer reliably.
Item {
    id: root
    visible: false

    property string title: App.translate("选择文件", App.language)
    property var nameFilters: ["所有文件 (*.*)"]
    property string selectedFile: ""

    signal accepted()
    signal rejected()

    function open() {
        const path = App.chooseFile(title, nameFilters)
        if (path !== undefined && path !== null && String(path).length > 0) {
            selectedFile = String(path)
            accepted()
        } else {
            rejected()
        }
    }
    function close() {}
}

import QtQuick
import QtQuick.Dialogs

// Native Windows file picker. The custom in-app browser was replaced because
// users expect the familiar Explorer dialog (and it avoids relying on
// Overlay.overlay, which is null while a page is being constructed).
FileDialog {
    id: root
    title: App.translate("选择文件", App.language)
    nameFilters: ["所有文件 (*.*)"]
    fileMode: FileDialog.OpenFile
}

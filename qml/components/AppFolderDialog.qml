import QtQuick
import QtQuick.Dialogs

// Native Windows folder picker; same API as the old custom AppFolderDialog.
FolderDialog {
    id: root
    title: App.translate("选择文件夹", App.language)
}

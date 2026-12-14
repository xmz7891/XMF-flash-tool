import QtQuick
import XMF

// Page header: one-line tool title, muted subtitle, actions right, thin divider.
Item {
    id: root
    property string title: ""
    property string subtitle: ""
    property string icon: ""
    default property alias actions: slot.data

    implicitHeight: 58
    height: 58

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Theme.divider
    }

    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        IconImage {
            visible: root.icon !== ""
            name: root.icon
            size: 16
            tint: Theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(120, root.width - (root.icon !== "" ? 24 : 0) - slot.width - 24)
            spacing: 1
            Text {
                width: parent.width
                text: App.translate(root.title, App.language)
                color: Theme.text
                font.pixelSize: Theme.fs(19)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: root.subtitle !== ""
                text: App.translate(root.subtitle, App.language)
                color: Theme.textMuted
                font.pixelSize: Theme.fs(11)
                elide: Text.ElideRight
            }
        }
    }

    Row {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: 0
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
    }
}

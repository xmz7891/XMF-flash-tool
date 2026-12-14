import QtQuick
import XMF

// Flat tool panel: 1px border, 4px panel radius, quiet section header with a
// 2px amber marker. No glass, gradient or floating shadow.
Rectangle {
    id: root
    radius: Theme.r8
    color: Theme.panel
    border.width: 1
    border.color: Theme.border

    property bool interactive: false
    property bool hovered: false
    property string title: ""
    property string hint: ""
    property bool darkHeader: false
    property color accentColor: Theme.accent
    property real highlight: 0.0
    property int titleHeight: 28
    default property alias contentData: body.data

    Behavior on color {
        ColorAnimation { duration: Theme.durFast }
    }

    // header strip
    Rectangle {
        id: titleStrip
        visible: titleText.text !== ""
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.titleHeight
        color: root.darkHeader ? Theme.sectionBg : Theme.panelAlt
        radius: root.radius

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.radius
            color: parent.color
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.divider
        }

        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 12
            color: root.accentColor
        }

        Text {
            id: hintText
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(parent.width * 0.42, implicitWidth)
            text: App.translate(root.hint, App.language)
            color: Theme.textMuted
            font.pixelSize: Theme.fs(10)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignRight
            visible: root.hint !== ""
        }

        Text {
            id: titleText
            text: App.translate(root.title, App.language)
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(40, parent.width - anchors.leftMargin - 14
                            - (hintText.visible ? hintText.width + 10 : 0))
            color: Theme.text
            font.pixelSize: Theme.fs(11)
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    Item {
        id: body
        anchors.top: titleStrip.visible ? titleStrip.bottom : parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        clip: true
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: root.interactive
        enabled: root.interactive
        onEntered: root.hovered = true
        onExited: root.hovered = false
    }
}

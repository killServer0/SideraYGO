import QtQuick
import "Theme.js" as Theme

Item {
    id: header
    readonly property alias logo: wordmark
    required property bool replayEnabled
    property bool editEnabled: true
    required property bool searchEnabled
    signal editRequested()
    signal searchRequested()
    signal replayRequested()
    signal settingsRequested()
    signal toolsRequested()

    Image {
        id: wordmark
        objectName: "homeLogo"
        source: "art/sidera-wordmark.png"
        width: 184; height: 52
        anchors.left: parent.left; anchors.leftMargin: -8
        anchors.verticalCenter: parent.verticalCenter
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }
    component ShortcutButton: UiButton {
        id: button
        required property int glyph
        width: glyph === 3 ? 112 : glyph === 6 ? 78 : glyph === 5 ? 92 : 106; height: 40
        leftPadding: 0; rightPadding: 0
        background: Rectangle {
            radius: Theme.actionRadius
            color: button.down ? Theme.buttonDown : button.hovered ? Theme.buttonHover : "transparent"
            border.color: button.visualFocus ? Theme.own : "transparent"
            Behavior on color { ColorAnimation { duration: 100 } }
            Rectangle {
                visible: button.glyph !== 4
                width: 1; height: 16; anchors.verticalCenter: parent.verticalCenter
                color: "#42acc8ed"
            }
        }
        contentItem: Item {
            opacity: button.enabled ? 1 : 0.5
            Row {
                anchors.centerIn: parent; spacing: 7
                HomeIcon {
                    glyph: button.glyph; width: 18; ink: Theme.accent(header.Window.window)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: button.text; color: Theme.text
                    font.family: button.font.family; font.pixelSize: 14; font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
    Rectangle {
        anchors.right: parent.right
        width: nav.width + 16; height: parent.height; radius: 5
        color: "#60101f3b"; border.color: "transparent"
        Row {
            id: nav
            anchors.centerIn: parent
            ShortcutButton { objectName: "homeEdit"; glyph: 4; text: "卡组编辑"; enabled: header.editEnabled; onClicked: header.editRequested() }
            ShortcutButton { objectName: "homeSearch"; glyph: 7; text: "卡片查询"; enabled: header.searchEnabled; onClicked: header.searchRequested() }
            ShortcutButton { objectName: "homeReplay"; glyph: 5; text: "录像库"; enabled: header.replayEnabled; onClicked: header.replayRequested() }
            ShortcutButton { objectName: "homeTools"; glyph: 3; text: "概率工具"; onClicked: header.toolsRequested() }
            ShortcutButton { objectName: "homeSettings"; glyph: 6; text: "设置"; onClicked: header.settingsRequested() }
        }
    }
}
